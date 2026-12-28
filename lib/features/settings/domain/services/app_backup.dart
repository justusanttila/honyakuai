import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../../core/database/app_database.dart';
import '../../../library_chat/domain/library_chat_files.dart';
import 'settings_service.dart';

/// A whole-app backup: one .zip holding the database, the app's own files
/// (imported books, web novel downloads, saved searches), every setting
/// and the API keys.
///
/// It exists so the app's data can move to another install, including one
/// under a different application id (which on Android cannot read the old
/// app's private folders), and so a phone can be set up again.
///
/// Layout of the zip:
/// - `manifest.json`: [BackupManifest], with settings and keys.
/// - `support/...`: the app support folder (the database, a consistent
///   snapshot of it, and other app files; logs and caches left out).
/// - `documents/HonyakuAI/...`: the app's folder in its documents folder.
class AppBackup {
  AppBackup._();

  static const format = 'honyakuai-backup';
  static const version = 1;
  static const databaseFileName = 'app_database.sqlite';

  /// Folders inside the support folder that are not backed up: the log and
  /// caches the app makes again.
  static const _skippedSupportDirs = {'logs', 'reader_images'};

  /// The app's own folder in the documents folder.
  static const documentsFolder = 'HonyakuAI';

  /// Writes a backup of [db], [supportDir], `HonyakuAI` in [documentsDir],
  /// [settings] and [secrets] to [zipPath], without what is this device's
  /// own ([isDeviceSetting], [isApiKey]).
  static Future<BackupManifest> write({
    required String zipPath,
    required AppDatabase db,
    required Directory supportDir,
    required Directory documentsDir,
    required Map<String, Object> settings,
    required Map<String, String> secrets,
    String? appId,
    DateTime? now,
  }) async {
    final temp = await Directory.systemTemp.createTemp('honyakuai_backup');
    try {
      // VACUUM INTO gives a consistent copy while the app keeps the
      // database open (and folds in the write-ahead log).
      final snapshot = File(p.join(temp.path, databaseFileName));
      await db.customStatement('VACUUM INTO ?', [snapshot.path]);

      final manifest = BackupManifest(
        createdAt: (now ?? DateTime.now()).toUtc(),
        platform: Platform.operatingSystem,
        appId: appId,
        supportDir: supportDir.path,
        documentsDir: documentsDir.path,
        settings: {
          for (final MapEntry(:key, :value) in settings.entries)
            if (!isDeviceSetting(key)) key: value,
        },
        secrets: {
          for (final MapEntry(:key, :value) in secrets.entries)
            if (isApiKey(key)) key: value,
        },
      );

      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      try {
        final manifestBytes = utf8.encode(
          const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
        );
        encoder.addArchiveFile(
          ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
        );
        await encoder.addFile(snapshot, 'support/$databaseFileName');

        for (final file in _filesIn(supportDir)) {
          final rel = p.relative(file.path, from: supportDir.path);
          final parts = p.split(rel);
          if (_skippedSupportDirs.contains(parts.first)) continue;
          if (parts.length == 1 && _isDatabaseFile(parts.first)) continue;
          if (parts.last == beforeParagraphsFileName) continue;
          await encoder.addFile(file, 'support/${p.posix.joinAll(parts)}');
        }

        final ownDocs = Directory(p.join(documentsDir.path, documentsFolder));
        for (final file in _filesIn(ownDocs)) {
          final parts = p.split(p.relative(file.path, from: ownDocs.path));
          await encoder.addFile(
            file,
            'documents/$documentsFolder/${p.posix.joinAll(parts)}',
          );
        }
      } finally {
        await encoder.close();
      }
      return manifest;
    } finally {
      await temp.delete(recursive: true);
    }
  }

  /// Reads the manifest of the backup at [zipPath], or throws a
  /// [BackupException] when the file is not a HonyakuAI backup.
  static BackupManifest readManifest(String zipPath) {
    final input = InputFileStream(zipPath);
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeBuffer(input);
      } on Object {
        throw const BackupException('This file is not a zip file.');
      }
      final entry = archive.findFile('manifest.json');
      if (entry == null) {
        throw const BackupException('This zip is not a HonyakuAI backup.');
      }
      return BackupManifest.fromJson(
        jsonDecode(utf8.decode(entry.content as List<int>)),
      );
    } finally {
      input.closeSync();
    }
  }

  /// Puts the files of the backup at [zipPath] in place: the database and
  /// other files into [supportDir], the app's documents folder into
  /// [documentsDir]. The database must be closed. Files the backup does not
  /// hold are left as they are.
  ///
  /// Everything is unpacked beside its place first, so a damaged backup or
  /// a full disk leaves the library there is as it was. Throws a
  /// [BackupException] then, and for a backup whose database this build is
  /// too old for.
  static Future<BackupManifest> restoreFiles({
    required String zipPath,
    required Directory supportDir,
    required Directory documentsDir,
  }) async {
    final manifest = readManifest(zipPath);
    final input = InputFileStream(zipPath);
    final database = p.join(supportDir.path, databaseFileName);
    // Where each file is unpacked, by its place.
    final unpacked = <String, File>{};
    try {
      final archive = ZipDecoder().decodeBuffer(input);
      if (archive.findFile('support/$databaseFileName') == null) {
        throw const BackupException('The backup holds no database.');
      }
      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final target = _targetFor(entry.name, supportDir, documentsDir);
        if (target == null) continue;
        final file = unpacked[target] = File('$target$_unpackedSuffix');
        await file.parent.create(recursive: true);
        await _unpack(entry, file);
      }
      if (await _schemaVersionOf(unpacked[database]!) >
          AppDatabase.currentSchemaVersion) {
        throw const BackupException(_madeByNewer);
      }

      // Chats the backup doesn't hold stay, but they are about the library
      // that is replaced.
      await closeShelfCards(supportDir);

      // The old write-ahead log would be replayed over the restored file.
      for (final name in ['$databaseFileName-wal', '$databaseFileName-shm']) {
        final file = File(p.join(supportDir.path, name));
        if (await file.exists()) await file.delete();
      }
      await unpacked.remove(database)!.rename(database);
      for (final target in unpacked.keys.toList()) {
        await unpacked.remove(target)!.rename(target);
      }
    } finally {
      input.closeSync();
      for (final file in unpacked.values) {
        if (await file.exists()) await file.delete();
      }
    }
    return manifest;
  }

  static const _unpackedSuffix = '.restoring';

  /// Writes [entry]'s content to [file], and checks that it is whole.
  static Future<void> _unpack(ArchiveFile entry, File file) async {
    try {
      final out = OutputFileStream(file.path);
      try {
        entry.writeContent(out);
      } finally {
        await out.close();
      }
    } on FileSystemException {
      rethrow;
    } on Object {
      throw const BackupException(_damaged);
    }
    if (await file.length() != entry.size) {
      throw const BackupException(_damaged);
    }
    final expected = entry.crc32;
    if (expected == null) return;
    var crc = 0;
    await for (final bytes in file.openRead()) {
      crc = getCrc32(bytes, crc);
    }
    if (crc != expected) throw const BackupException(_damaged);
  }

  static const _damaged = 'The backup is damaged and was not restored.';
  static const _madeByNewer =
      'This backup was made by a newer HonyakuAI. Update the app first.';

  /// The version of the tables in the SQLite file [database], which its
  /// header holds (`PRAGMA user_version`).
  static Future<int> _schemaVersionOf(File database) async {
    final header = await database.openRead(0, 64).expand((b) => b).toList();
    if (header.length < 64) return 0;
    return header.skip(60).fold<int>(0, (n, byte) => n << 8 | byte);
  }

  /// Whether the setting [key] belongs to this installation rather than to
  /// the library: who is signed in, and which of the account's devices
  /// this is. Two devices that share those can't sync with each other, so
  /// a backup doesn't hold them, and restoring one keeps this device's.
  static bool isDeviceSetting(String key) =>
      key.startsWith('sb-') || key.startsWith('accountSync.');

  /// Whether the secure storage value [name] is an API key, which is all a
  /// backup holds of it: the account's own keys stay on the device.
  static bool isApiKey(String name) =>
      name == SettingsService.apiKeyName ||
      name.startsWith('${SettingsService.apiKeyName}.');

  /// Where a zip entry goes, or null for the manifest and for anything
  /// that would land outside the app's folders.
  static String? _targetFor(
    String name,
    Directory supportDir,
    Directory documentsDir,
  ) {
    final parts = p.posix.split(name);
    if (parts.length < 2) return null;
    if (parts.any((part) => part == '..' || part == '.' || part.isEmpty)) {
      return null;
    }
    if (parts.first == 'support') {
      return p.joinAll([supportDir.path, ...parts.skip(1)]);
    }
    if (parts.first == 'documents' &&
        parts.length >= 3 &&
        parts[1] == documentsFolder) {
      return p.joinAll([documentsDir.path, ...parts.skip(1)]);
    }
    return null;
  }

  /// Points paths stored in the restored database at this install's
  /// folders: a book imported into the old app's documents folder now
  /// lives in this app's.
  static Future<void> movePaths(AppDatabase db, List<PathMove> moves) async {
    for (final move in moves) {
      if (move.from == move.to) continue;
      for (final column in ['epub_path', 'yaml_path']) {
        await db.customUpdate(
          'UPDATE books SET $column = ?2 || substr($column, ?3) '
          'WHERE substr($column, 1, ?4) = ?1',
          variables: [
            Variable.withString(move.from),
            Variable.withString(move.to),
            Variable.withInt(move.from.length + 1),
            Variable.withInt(move.from.length),
          ],
        );
      }
    }
  }

  /// [settings] with each text value that starts with a moved folder
  /// pointed at the new one.
  static Map<String, Object> moveSettingPaths(
    Map<String, Object> settings,
    List<PathMove> moves,
  ) => {
    for (final entry in settings.entries)
      entry.key: entry.value is String
          ? PathMove.apply(entry.value as String, moves)
          : entry.value,
  };

  /// A file name for a backup made at [now].
  static String fileName(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'honyakuai-backup-${now.year}-${two(now.month)}-${two(now.day)}';
  }

  static bool _isDatabaseFile(String name) =>
      name == databaseFileName ||
      name == '$databaseFileName-wal' ||
      name == '$databaseFileName-shm' ||
      name == '$databaseFileName-journal';

  static Iterable<File> _filesIn(Directory dir) {
    if (!dir.existsSync()) return const [];
    return dir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }
}

/// A folder of the backed-up install and where it is in this one.
class PathMove {
  const PathMove(this.from, this.to);

  final String from;
  final String to;

  /// [path] with the first matching move applied.
  static String apply(String path, List<PathMove> moves) {
    for (final move in moves) {
      if (move.from != move.to && path.startsWith(move.from)) {
        return move.to + path.substring(move.from.length);
      }
    }
    return path;
  }

  /// The moves from the folders in [manifest] to [supportDir] and
  /// [documentsDir]. Longer folders come first, so a folder inside another
  /// is matched before its parent.
  static List<PathMove> between(
    BackupManifest manifest, {
    required Directory supportDir,
    required Directory documentsDir,
  }) => [
    PathMove(manifest.supportDir, supportDir.path),
    PathMove(manifest.documentsDir, documentsDir.path),
  ]..sort((a, b) => b.from.length.compareTo(a.from.length));
}

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// What a backup says about itself, plus the settings and keys it carries.
class BackupManifest {
  const BackupManifest({
    required this.createdAt,
    required this.platform,
    required this.supportDir,
    required this.documentsDir,
    required this.settings,
    required this.secrets,
    this.appId,
  });

  final DateTime createdAt;
  final String platform;
  final String? appId;
  final String supportDir;
  final String documentsDir;

  /// Settings by key: strings, ints, doubles, bools and string lists.
  final Map<String, Object> settings;

  /// Values from secure storage (the API keys).
  final Map<String, String> secrets;

  Map<String, Object?> toJson() => {
    'format': AppBackup.format,
    'version': AppBackup.version,
    'createdAt': createdAt.toIso8601String(),
    'platform': platform,
    'appId': appId,
    'supportDir': supportDir,
    'documentsDir': documentsDir,
    'settings': {
      for (final e in settings.entries) e.key: _encodeSetting(e.value),
    },
    'secrets': secrets,
  };

  /// Backups made before the account's keys and sign-in were left out
  /// still hold them; they are passed over.
  factory BackupManifest.fromJson(Object? json) {
    if (json is! Map<String, Object?> || json['format'] != AppBackup.format) {
      throw const BackupException('This zip is not a HonyakuAI backup.');
    }
    final version = json['version'];
    if (version is! int || version > AppBackup.version) {
      throw const BackupException(AppBackup._madeByNewer);
    }
    final settings = <String, Object>{};
    final rawSettings = json['settings'];
    if (rawSettings is Map<String, Object?>) {
      for (final e in rawSettings.entries) {
        final value = _decodeSetting(e.value);
        if (value != null && !AppBackup.isDeviceSetting(e.key)) {
          settings[e.key] = value;
        }
      }
    }
    final secrets = <String, String>{};
    final rawSecrets = json['secrets'];
    if (rawSecrets is Map<String, Object?>) {
      for (final e in rawSecrets.entries) {
        if (e.value is String && AppBackup.isApiKey(e.key)) {
          secrets[e.key] = e.value as String;
        }
      }
    }
    return BackupManifest(
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      platform: json['platform'] as String? ?? '',
      appId: json['appId'] as String?,
      supportDir: json['supportDir'] as String? ?? '',
      documentsDir: json['documentsDir'] as String? ?? '',
      settings: settings,
      secrets: secrets,
    );
  }

  static Map<String, Object> _encodeSetting(Object value) => switch (value) {
    String() => {'t': 's', 'v': value},
    bool() => {'t': 'b', 'v': value},
    int() => {'t': 'i', 'v': value},
    double() => {'t': 'd', 'v': value},
    List() => {'t': 'l', 'v': value.map((e) => '$e').toList()},
    _ => {'t': 's', 'v': '$value'},
  };

  static Object? _decodeSetting(Object? raw) {
    if (raw is! Map<String, Object?>) return null;
    final v = raw['v'];
    return switch (raw['t']) {
      's' when v is String => v,
      'b' when v is bool => v,
      'i' when v is num => v.toInt(),
      'd' when v is num => v.toDouble(),
      'l' when v is List => v.map((e) => '$e').toList(),
      _ => null,
    };
  }
}
