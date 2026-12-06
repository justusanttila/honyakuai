import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/crypto/key_vault.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import 'book_row_log.dart';
import 'library_names.dart';
import 'picture_sync.dart';

/// The preference holding the account this device's library syncs with.
const accountBoundKey = 'accountSync.accountId';

/// Where sync stands, as Settings shows it.
enum LibrarySyncStatus {
  /// Nobody is signed in: books stay on this device.
  signedOut,

  /// Signed in, but this device doesn't have the account's key yet: another
  /// device approves it, or the recovery code unlocks it.
  locked,

  /// A round is running.
  syncing,

  /// The last round went through.
  synced,

  /// The cloud couldn't be reached; the next round tries again.
  offline,

  /// The last round failed for another reason ([LibrarySync.error]).
  failed,

  /// This device's library already syncs with another account.
  otherAccount,
}

/// Runs HonyakuAI's sync rounds: the series and glossaries, every book's
/// rows and its pictures, sealed with the account's keys, through the
/// account's change log on the anttila.dev cloud (as ChapterAI's
/// `StorySync` does for stories).
///
/// A round runs when someone signs in, when this device is unlocked, every
/// [every], and soon after anything is written here. The database only
/// starts recording changes once someone signs in, so a device that never
/// syncs keeps no outbox.
class LibrarySync extends ChangeNotifier {
  LibrarySync({
    required this.db,
    required this.auth,
    required this.sealedDirectory,
    required this.store,
    required this.files,
    required this.keys,
    required this.pictures,
    required this.deviceId,
    required this.boundAccount,
    required this.bindAccount,
    this.every = const Duration(minutes: 2),
    this.checkEvery = const Duration(seconds: 15),
    this.clock = DateTime.now,
  });

  final AppDatabase db;
  final CloudAuth auth;

  /// The sealing wrappers: titles, batches and files go through them.
  final CloudDirectory sealedDirectory;
  final CloudDocumentStore store;
  final CloudFileStore files;

  /// The account's keys, which also make the names of books and pictures.
  final AccountKeys keys;

  /// Where the pictures' bytes are on this device.
  final BookImageStore pictures;
  final String deviceId;

  /// The account this device's library syncs with, once it did: its log
  /// positions are that account's, so another account can't take over
  /// without starting over.
  final Future<String?> Function() boundAccount;
  final Future<void> Function(String accountId) bindAccount;

  final Duration every;

  /// How often to look for changes written here since the last round.
  final Duration checkEvery;
  final DateTime Function() clock;

  LibrarySyncStatus get status => _status;
  LibrarySyncStatus _status = LibrarySyncStatus.signedOut;

  /// What went wrong in the last round, when it [LibrarySyncStatus.failed].
  String? get error => _error;
  String? _error;

  DateTime? get lastSynced => _lastSynced;
  DateTime? _lastSynced;

  /// After each round that brought other devices' changes, the scopes they
  /// went into: book ids, and [libraryScope] for the series and glossaries.
  /// [picturesArrived] says pictures came. The screens showing them read
  /// the database again.
  Stream<Set<String>> get pulled => _pulled.stream;
  final _pulled = StreamController<Set<String>>.broadcast();
  final _pulledScopes = <String>{};

  /// The scope name [pulled] uses for "pictures came".
  static const picturesArrived = '#pictures';

  CloudAccount? get account => auth.account;

  RowSync? _sync;
  BookRowLog? _log;
  LibraryNames? _names;
  String? _syncAccount;
  Timer? _round;
  Timer? _check;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  void start() {
    keys.onUnlocked = requestSync;
    _round = Timer.periodic(every, (_) => requestSync());
    _check = Timer.periodic(checkEvery, (_) => _syncIfChanged());
    requestSync();
  }

  /// Runs a round now, or right after the one running.
  void requestSync() {
    if (_disposed) return;
    if (_running != null) {
      _again = true;
      return;
    }
    _running = _loop().whenComplete(() => _running = null);
  }

  /// Runs a round and waits for it, for "Sync now" and tests.
  Future<void> syncNow() async {
    requestSync();
    while (_running != null) {
      await _running;
    }
  }

  Future<void> _loop() async {
    do {
      _again = false;
      try {
        await _roundOnce();
      } on Object catch (error, stackTrace) {
        // Anything the round doesn't name (a database error, a bug) would
        // otherwise escape the timer that started it and leave the status
        // at "syncing" for good. The next round tries again.
        AppLogger().e(
          'Sync round failed',
          error: error,
          stackTrace: stackTrace,
        );
        _set(
          LibrarySyncStatus.failed,
          error: 'Sync stopped on an unexpected error: $error',
        );
      }
    } while (_again && !_disposed);
  }

  /// Starts a round soon after something is written here, while sync is
  /// going through; otherwise the round every [every] notices when it can.
  Future<void> _syncIfChanged() async {
    if (_sync == null || _running != null) return;
    if (_status != LibrarySyncStatus.synced) return;
    try {
      final pending = await db
          .customSelect('SELECT EXISTS (SELECT 1 FROM sync_outbox) AS any')
          .getSingle();
      if (pending.read<bool>('any')) requestSync();
    } on Object catch (error) {
      AppLogger().w('Could not look for changes to sync: $error');
    }
  }

  Future<void> _roundOnce() async {
    final account = auth.account;
    if (account == null) {
      _set(LibrarySyncStatus.signedOut);
      return;
    }
    final bound = await boundAccount();
    if (bound != null && bound != account.id) {
      _set(LibrarySyncStatus.otherAccount);
      return;
    }
    try {
      await keys.refresh();
    } on CloudUnavailable {
      _set(LibrarySyncStatus.offline);
      return;
    }
    if (keys.state != AccountKeyState.unlocked) {
      _set(
        keys.keychainFailed
            ? LibrarySyncStatus.failed
            : LibrarySyncStatus.locked,
        error: keys.keychainFailed
            ? 'The keychain refused the account key.'
            : null,
      );
      return;
    }
    _set(LibrarySyncStatus.syncing);
    try {
      final sync = await _rowSync(account.id);
      if (bound == null) await bindAccount(account.id);
      await _log!.claimLibrary();
      await sync.sync(await _scopes(account.id));
      final arrived = await PictureSync(
        db: db,
        files: files,
        log: _log!,
        names: _names!,
        store: pictures,
      ).run();
      if (arrived > 0) _pulledScopes.add(picturesArrived);
      _lastSynced = clock();
      _set(LibrarySyncStatus.synced);
    } on CloudUnavailable {
      _set(LibrarySyncStatus.offline);
    } on KeychainUnavailable catch (e) {
      _set(LibrarySyncStatus.failed, error: e.reason);
    } on CloudException catch (e) {
      _set(LibrarySyncStatus.failed, error: e.message);
    } on RowBatchFormatException {
      _set(
        LibrarySyncStatus.failed,
        error: 'Another device wrote with a newer HonyakuAI. Update to sync.',
      );
    } finally {
      // A round that failed partway still applied the scopes before.
      if (_pulledScopes.isNotEmpty && !_disposed) {
        _pulled.add({..._pulledScopes});
      }
      _pulledScopes.clear();
    }
  }

  Future<RowSync> _rowSync(String accountId) async {
    if (_sync != null && _syncAccount == accountId) return _sync!;
    final names = LibraryNames(keys, accountId);
    final log = BookRowLog(
      directory: sealedDirectory,
      store: store,
      names: names,
      deviceId: deviceId,
    );
    final sync = RowSync(
      db,
      honyakuSyncTables(),
      device: deviceId,
      log: log,
      onApplied: (db, changes) async {
        if (await _scopeOf(changes.first) case final scope?) {
          _pulledScopes.add(scope);
        }
      },
    );
    await sync.install();
    _syncAccount = accountId;
    _names = names;
    _log = log;
    return _sync = sync;
  }

  /// The scope a pulled change went into. One application is one scope's
  /// batches, so its first change names them all.
  Future<String?> _scopeOf(AppliedChange change) async {
    final row = await db
        .customSelect(
          'SELECT scope FROM sync_rows WHERE tbl = ? AND uid = ?',
          variables: [
            Variable.withString(change.table),
            Variable.withString(change.uid),
          ],
        )
        .getSingleOrNull();
    return row?.read<String>('scope') ??
        (change.table == 'books' ? change.uid : null);
  }

  /// The scopes with batches this device hasn't pulled: the library, and
  /// the books in the account's library whose log moved on. A book only
  /// on this device needs no pull; its rows go up anyway.
  Future<List<String>> _scopes(String accountId) async {
    final positions = {
      for (final row
          in await db
              .customSelect('SELECT scope, position FROM sync_scopes')
              .get())
        row.read<String>('scope'): row.read<int>('position'),
    };
    final names = _names!;
    final scopes = <String>[libraryScope];
    for (final script in await sealedDirectory.scripts()) {
      if (script.projectId != accountId || script.deletedAt != null) continue;
      final scope = script.id == accountId ? libraryScope : script.title;
      if (scope == libraryScope) continue;
      // A title that isn't the book the script is named for was not
      // written by this app.
      if (await names.scriptOf(scope) != script.id) continue;
      if (script.lastPosition > (positions[scope] ?? 0)) scopes.add(scope);
    }
    return scopes;
  }

  void _set(LibrarySyncStatus status, {String? error}) {
    _status = status;
    _error = error;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _round?.cancel();
    _check?.cancel();
    if (keys.onUnlocked == requestSync) keys.onUnlocked = null;
    _pulled.close();
    super.dispose();
  }
}
