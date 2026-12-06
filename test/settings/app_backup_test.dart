import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/settings/domain/services/app_backup.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory oldSupport;
  late Directory oldDocs;
  late Directory newSupport;
  late Directory newDocs;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('backup_test');
    oldSupport = await Directory(
      p.join(root.path, 'old', 'files'),
    ).create(recursive: true);
    oldDocs = await Directory(
      p.join(root.path, 'old', 'app_flutter'),
    ).create(recursive: true);
    newSupport = await Directory(
      p.join(root.path, 'new', 'files'),
    ).create(recursive: true);
    newDocs = await Directory(
      p.join(root.path, 'new', 'app_flutter'),
    ).create(recursive: true);
  });
  tearDown(() => root.delete(recursive: true));

  Future<File> put(Directory dir, String rel, String text) async {
    final file = File(p.joinAll([dir.path, ...rel.split('/')]));
    await file.parent.create(recursive: true);
    return file.writeAsString(text);
  }

  test('a backup restores into other folders with paths moved', () async {
    final bookPath = p.join(oldDocs.path, 'HonyakuAI', 'syosetu', 'n1.html');
    final outside = p.join(root.path, 'elsewhere', 'book.epub');
    await put(oldDocs, 'HonyakuAI/syosetu/n1.html', '<html>novel</html>');
    await put(oldDocs, 'HonyakuAI/novel_searches/a.json', '{}');
    await put(oldDocs, 'Other app/file.txt', 'not ours');
    await put(oldSupport, 'logs/honyakuai.log', 'log');
    await put(oldSupport, 'reader_images/x.png', 'cache');
    await put(oldSupport, 'notes/kept.txt', 'kept');
    // A stale database file in the support folder is never copied as is:
    // the snapshot of the open database stands in for it.
    await put(oldSupport, 'app_database.sqlite', 'stale');

    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final now = DateTime(2026, 11, 16);
    for (final (id, path) in [('b1', bookPath), ('b2', outside)]) {
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: id,
              title: 'Book $id',
              language: 'ja',
              epubPath: Value(path),
              createdAt: now,
              lastAccessedAt: now,
            ),
          );
    }

    final zip = p.join(root.path, 'backup.zip');
    await AppBackup.write(
      zipPath: zip,
      db: db,
      supportDir: oldSupport,
      documentsDir: oldDocs,
      settings: {
        'epub_path': bookPath,
        'theme': 'dark',
        'count': 3,
        'ratio': 0.5,
        'flag': true,
        'list': ['a', 'b'],
      },
      secrets: {'api_key': 'sk-test'},
    );
    await db.close();

    final names = ZipDecoder()
        .decodeBytes(await File(zip).readAsBytes())
        .files
        .map((f) => f.name)
        .toSet();
    expect(names, {
      'manifest.json',
      'support/app_database.sqlite',
      'support/notes/kept.txt',
      'documents/HonyakuAI/syosetu/n1.html',
      'documents/HonyakuAI/novel_searches/a.json',
    });

    // Stale files of the new install's database are replaced.
    await put(newSupport, 'app_database.sqlite-wal', 'old wal');
    final manifest = await AppBackup.restoreFiles(
      zipPath: zip,
      supportDir: newSupport,
      documentsDir: newDocs,
    );
    expect(manifest.secrets, {'api_key': 'sk-test'});
    expect(
      File(p.join(newSupport.path, 'app_database.sqlite-wal')).existsSync(),
      isFalse,
    );
    expect(
      File(
        p.join(newDocs.path, 'HonyakuAI', 'syosetu', 'n1.html'),
      ).readAsStringSync(),
      '<html>novel</html>',
    );
    expect(
      File(p.join(newSupport.path, 'notes', 'kept.txt')).existsSync(),
      isTrue,
    );

    final moves = PathMove.between(
      manifest,
      supportDir: newSupport,
      documentsDir: newDocs,
    );
    final restored = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(File(p.join(newSupport.path, 'app_database.sqlite'))),
      ),
    );
    await AppBackup.movePaths(restored, moves);
    final books = {
      for (final b in await restored.select(restored.books).get())
        b.id: b.epubPath,
    };
    await restored.close();
    final newBookPath = p.join(newDocs.path, 'HonyakuAI', 'syosetu', 'n1.html');
    expect(books, {'b1': newBookPath, 'b2': outside});

    expect(AppBackup.moveSettingPaths(manifest.settings, moves), {
      'epub_path': newBookPath,
      'theme': 'dark',
      'count': 3,
      'ratio': 0.5,
      'flag': true,
      'list': ['a', 'b'],
    });
  });

  test('a zip that is not a backup is refused', () async {
    final zip = p.join(root.path, 'other.zip');
    final bytes = utf8.encode('hello');
    final archive = Archive()
      ..addFile(ArchiveFile('readme.txt', bytes.length, bytes));
    await File(zip).writeAsBytes(ZipEncoder().encode(archive)!);
    expect(() => AppBackup.readManifest(zip), throwsA(isA<BackupException>()));

    final notZip = p.join(root.path, 'not.zip');
    await File(notZip).writeAsString('plain text');
    expect(
      () => AppBackup.readManifest(notZip),
      throwsA(isA<BackupException>()),
    );
  });

  test('entries outside the app folders are not extracted', () async {
    final zip = p.join(root.path, 'evil.zip');
    final manifest = utf8.encode(
      jsonEncode(
        BackupManifest(
          createdAt: DateTime.utc(2026),
          platform: 'linux',
          supportDir: '/a',
          documentsDir: '/b',
          settings: const {},
          secrets: const {},
        ).toJson(),
      ),
    );
    final db = utf8.encode('db');
    final evil = utf8.encode('evil');
    final archive = Archive()
      ..addFile(ArchiveFile('manifest.json', manifest.length, manifest))
      ..addFile(ArchiveFile('support/app_database.sqlite', db.length, db))
      ..addFile(ArchiveFile('support/../escape.txt', evil.length, evil))
      ..addFile(ArchiveFile('documents/Other/x.txt', evil.length, evil));
    await File(zip).writeAsBytes(ZipEncoder().encode(archive)!);

    await AppBackup.restoreFiles(
      zipPath: zip,
      supportDir: newSupport,
      documentsDir: newDocs,
    );
    expect(File(p.join(root.path, 'new', 'escape.txt')).existsSync(), isFalse);
    expect(File(p.join(newDocs.path, 'Other', 'x.txt')).existsSync(), isFalse);
    expect(
      File(p.join(newSupport.path, 'app_database.sqlite')).readAsStringSync(),
      'db',
    );
  });
}
