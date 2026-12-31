import 'dart:async';
import 'dart:io';

import 'package:account_databases/account_databases.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/projects_dao.dart';
import '../../../core/sync/lost_series.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../services/app_logger.dart';
import '../../library_chat/domain/library_chat_files.dart';
import 'library_sync.dart';

/// Each anttila.dev account that signs in on this device gets a library of
/// its own, and the books added signed out have one too, so whoever is
/// signed in sees only their books and signing out shows the signed-out
/// ones. [AccountDatabases] decides which is open and asks the user the
/// questions about them ([question]); this opens and merges HonyakuAI's
/// databases for it.
///
/// Each library keeps the books' pictures and the library chats beside its
/// database. The settings, API keys, downloaded web novels and the device's
/// identity stay the same for every account.
class AccountStorage extends ChangeNotifier {
  AccountStorage._(this.databases, this._hooks) {
    _changes = databases.changes.listen((_) => notifyListeners());
    _hooks
      ..storage = this
      ..onSwitched = notifyListeners;
  }

  final AccountDatabases databases;
  final _LibraryHooks _hooks;
  late final StreamSubscription<void> _changes;

  static const databaseFile = 'app_database.sqlite';

  /// The database, the copy from before its last large upgrade, and the
  /// folders kept beside them.
  static const layout = DatabaseLayout(
    files: [databaseFile, beforeParagraphsFileName],
    folders: ['book_images', 'reader_images', libraryChatsFolder],
  );

  /// Loads the libraries under [root] (`databases` in the support folder)
  /// and opens the one of the account [signedIn] gives, or the signed-out
  /// one.
  ///
  /// On the first start of this build, the library from before goes to the
  /// account this device synced with, or else becomes the signed-out books.
  /// Library chats from before, in [documents], go to the library that
  /// opens.
  static Future<AccountStorage> start({
    required SharedPreferences preferences,
    required Future<({String id, String? email})?> Function() signedIn,
    Directory? support,
    Directory? documents,
  }) async {
    final folder = support ?? await getApplicationSupportDirectory();
    final hooks = _LibraryHooks();
    final databases = await AccountDatabases.load(
      root: Directory(p.join(folder.path, 'databases')),
      layout: layout,
      hooks: hooks,
    );
    if (databases.isFresh) {
      // The library from before may still be open from the start's upgrades.
      await AppDatabase.closeShared();
      final bound = preferences.getString(accountBoundKey);
      await databases.adoptLegacy(
        folder,
        into: bound == null
            ? DatabaseSlot.unsigned
            : DatabaseSlot.account(bound),
      );
    }
    final account = await signedIn();
    await databases.start(account?.id, label: account?.email);
    final open = databases.current;
    if (documents != null && open != null) {
      try {
        await adoptSharedChats(documents, databases.folderOf(open));
      } on FileSystemException catch (e) {
        // The rest move at the next start.
        AppLogger().w('Could not move the library chats', error: e);
      }
    }
    return AccountStorage._(databases, hooks);
  }

  /// Whose library is open; null while switching.
  DatabaseSlot? get slot => _hooks.slot;

  /// The account the open library syncs with, for [LibrarySync]: the
  /// signed-out library, and the stand-in while switching, sync with none,
  /// so they read as another account's.
  String get boundAccount => slot?.accountId ?? '-';

  /// Called before the open library closes, to stop what writes to it (a
  /// sync round, a translation run).
  Future<void> Function()? onClosing;

  /// Called once another library is open, to show it.
  void Function()? onOpened;

  AccountDatabaseQuestion? get question => databases.question;
  bool get unsignedOpenToMerge => databases.unsignedOpenToMerge;
  String? labelOf(String accountId) => databases.labelOf(accountId);

  Future<void> signedIn(String accountId, {String? label}) =>
      databases.signedIn(accountId, label: label);
  Future<void> signedOut() => databases.signedOut();
  Future<void> mergeUnsigned() => databases.mergeUnsigned();
  Future<void> keepUnsignedSeparate() => databases.keepUnsignedSeparate();
  Future<void> allowMerging() => databases.allowMerging();
  Future<void> accountDeletedHere(String accountId) =>
      databases.accountDeletedHere(accountId);
  Future<void> moveDeletedToUnsigned(String accountId) =>
      databases.moveDeletedToUnsigned(accountId);
  Future<void> deleteFromDevice(String accountId) =>
      databases.deleteFromDevice(accountId);

  /// Asks the cloud whether the other accounts with books here still exist;
  /// one deleted elsewhere asks [AccountDeletedQuestion].
  Future<void> checkDeleted(CloudDeletedAccounts cloud) =>
      databases.checkDeletedAccounts(cloud.accountDeleted);

  @override
  void dispose() {
    _changes.cancel();
    unawaited(databases.dispose());
    super.dispose();
  }
}

class _LibraryHooks implements AccountDatabaseHooks {
  AccountStorage? storage;
  void Function()? onSwitched;
  DatabaseSlot? slot;
  bool _switching = false;

  @override
  Future<void> open(DatabaseSlot slot, Directory folder) async {
    currentDatabaseFolder = folder;
    await AppDatabase.openShared();
    this.slot = slot;
    onSwitched?.call();
    if (_switching) {
      _switching = false;
      storage?.onOpened?.call();
    }
  }

  @override
  Future<void> close() async {
    await storage?.onClosing?.call();
    _switching = true;
    slot = null;
    await AppDatabase.useStandIn();
    onSwitched?.call();
  }

  @override
  Future<bool> isEmpty(Directory folder) async {
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(File(p.join(folder.path, AccountStorage.databaseFile))),
      ),
    );
    try {
      final row = await db
          .customSelect(
            'SELECT '
            '(SELECT COUNT(*) FROM books) AS books, '
            '(SELECT COUNT(*) FROM projects WHERE name != ?) AS series, '
            '(SELECT COUNT(*) FROM shelves) AS shelves, '
            '(SELECT COUNT(*) FROM copied_voices) AS voices, '
            '(SELECT COUNT(*) FROM common_readings) '
            '+ (SELECT COUNT(*) FROM voice_readings) AS readings, '
            '(SELECT COUNT(*) FROM glossary_entries WHERE is_system = 0) '
            'AS terms',
            variables: [Variable.withString(ProjectsDao.firstProjectName)],
          )
          .getSingle();
      // The honorifics and the empty first series a new library starts
      // with are not the user's: an untouched library asks nothing.
      return row.data.values.every((count) => count == 0);
    } finally {
      await db.close();
    }
  }

  @override
  Future<void> merge(DatabaseMerge merge) async {
    final keys = await mergeLibrary(
      AppDatabase(),
      File(p.join(merge.fromFolder.path, AccountStorage.databaseFile)),
    );
    await mergeChats(merge.fromFolder, merge.intoFolder, keys);
  }
}

/// The alias the other library is attached under while it merges.
const _alias = 'merged_db';

/// Copies the books, series, glossaries and shelves of the closed library
/// in [from] into [db]: the books added signed out into the account signing
/// in, or a deleted account's into the signed-out library. A book both have
/// (the same id, which names the book on every device) stays as [db] has
/// it, in the series it has there; the other library's series for it,
/// which would come in empty, isn't kept.
///
/// The synced tables go as if another device had sent them, so an account
/// syncs what came in. A book that came in keeps where its file is, whether
/// its pictures are stored, and whether it is downloaded; the model
/// conversations of a run stay behind.
///
/// Returns the keys the other library's series and shelves have in [db].
Future<LibraryKeys> mergeLibrary(AppDatabase db, File from) async {
  // Brings the other library up to this build's tables first: it may not
  // have opened since an update.
  final other = AppDatabase.connect(DatabaseConnection(NativeDatabase(from)));
  try {
    await other.customSelect('SELECT 1').get();
  } finally {
    await other.close();
  }

  final had = {
    for (final row in await db.customSelect('SELECT id FROM books').get())
      row.read<String>('id'),
  };
  final hadSeries = {
    for (final project in await db.projectsDao.getProjects()) project.id,
  };
  await db.customStatement('ATTACH DATABASE ? AS $_alias', [from.path]);
  try {
    final copied = await copyRowsFrom(db, honyakuSyncTables(), alias: _alias);
    Map<int, int> keysOf(String table) => {
      for (final MapEntry(:key, :value)
          in (copied.keys[table] ?? const <Object, Object>{}).entries)
        key as int: value as int,
    };
    final series = keysOf('projects');
    await db.transaction(() async {
      final placed = await db
          .customSelect(
            'SELECT theirs.project_id AS theirs, ours.project_id AS ours '
            'FROM $_alias.books theirs JOIN main.books ours '
            'ON ours.id = theirs.id WHERE theirs.project_id IS NOT NULL '
            'AND ours.project_id IS NOT NULL',
          )
          .get();
      for (final row in placed) {
        final theirs = row.read<int>('theirs');
        final came = series[theirs];
        if (came == null || hadSeries.contains(came)) continue;
        final into = row.read<int>('ours');
        if (await foldEmptySeries(db, from: came, into: into)) {
          series[theirs] = into;
        }
      }
      final local = await db
          .customSelect(
            'SELECT id, epub_path, yaml_path, images_stored_at, '
            'download_state FROM $_alias.books',
          )
          .get();
      for (final row in local) {
        final id = row.read<String>('id');
        if (had.contains(id)) continue;
        await db.customUpdate(
          'UPDATE books SET epub_path = ?, yaml_path = ?, '
          'images_stored_at = ?, download_state = ? WHERE id = ?',
          variables: [
            Variable(row.data['epub_path']),
            Variable(row.data['yaml_path']),
            Variable(row.data['images_stored_at']),
            Variable(row.data['download_state']),
            Variable.withString(id),
          ],
        );
      }
    });
    return (series: series, shelves: keysOf('shelves'));
  } finally {
    await db.customStatement('DETACH DATABASE $_alias');
  }
}
