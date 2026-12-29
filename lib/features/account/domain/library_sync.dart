import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_services.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/crypto/key_vault.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../../../core/sync/sync_tables.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../../books/domain/book_download.dart';
import '../../paragraphs/data/batch_upgrade.dart';
import 'book_row_log.dart';
import 'cloud_config.dart';
import 'library_names.dart';
import 'old_book_log.dart';
import 'picture_sync.dart';

/// The preference holding the account this device's library syncs with.
const accountBoundKey = 'accountSync.accountId';

/// Keeps `books.cover_sha256` the hash of the book's cover picture, so a
/// device that hasn't downloaded the book (whose pictures come with it)
/// still finds the cover's bytes. Run on every open, after `install`.
const _coverTriggers = [
  'DROP TRIGGER IF EXISTS honyakuai_cover_hash_book',
  'DROP TRIGGER IF EXISTS honyakuai_cover_hash_picture',
  'CREATE TRIGGER honyakuai_cover_hash_book AFTER UPDATE OF cover_picture '
      'ON books BEGIN UPDATE books SET cover_sha256 = (SELECT i.sha256 FROM '
      'book_images i WHERE i.book_id = NEW.id AND i.path = NEW.cover_picture) '
      'WHERE id = NEW.id AND NEW.cover_picture IS NOT NULL AND '
      'cover_sha256 IS NOT (SELECT i.sha256 FROM book_images i '
      'WHERE i.book_id = NEW.id AND i.path = NEW.cover_picture); END',
  'CREATE TRIGGER honyakuai_cover_hash_picture AFTER INSERT ON book_images '
      'BEGIN UPDATE books SET cover_sha256 = NEW.sha256 '
      'WHERE id = NEW.book_id AND cover_picture = NEW.path '
      'AND cover_sha256 IS NOT NEW.sha256; END',
  // Books whose cover was set before the triggers.
  'UPDATE books SET cover_sha256 = (SELECT i.sha256 FROM book_images i '
      'WHERE i.book_id = books.id AND i.path = books.cover_picture) '
      'WHERE cover_sha256 IS NULL AND cover_picture IS NOT NULL '
      "AND cover_picture <> ''",
];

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

  /// The account's cloud space is full ([LibrarySync.storage] says which
  /// part): changes wait on this device until there is room.
  full,

  /// This device's library already syncs with another account.
  otherAccount,

  /// The account has no sync subscription: the library stays on this
  /// device until it has one ([LibrarySync.subscription]).
  unpaid,

  /// This build is older than the oldest one the cloud still lets sync, as
  /// a release older builds can't sync with safely turns them off. What is
  /// written here waits on this device until the app is updated.
  outdated,
}

/// Runs HonyakuAI's sync rounds: the series and glossaries, every book's
/// rows and its pictures, sealed with the account's keys, through the
/// account's change log on the anttila.dev cloud (as ChapterAI's
/// `StorySync` does for stories).
///
/// A round runs when someone signs in, when this device is unlocked, every
/// [every], when the app comes back to the front ([resumed]), and soon
/// after anything is written here. The database only
/// starts recording changes once someone signs in, so a device that never
/// syncs keeps no outbox.
class LibrarySync extends ChangeNotifier {
  LibrarySync({
    required this.db,
    required this.auth,
    required this.sealedDirectory,
    required this.store,
    required this.files,
    required this.space,
    required this.keys,
    required this.pictures,
    required this.deviceId,
    required this.boundAccount,
    required this.bindAccount,
    required this.versions,
    required this.build,
    required this.billing,
    this.storeCheckout,
    this.onAccountDeleted,
    this.readingAt,
    this.every = const Duration(minutes: 2),
    this.checkEvery = const Duration(seconds: 15),
    this.clock = DateTime.now,
  });

  final AppDatabase db;
  final CloudAuth auth;

  /// The sealing wrappers: titles, rows and files go through them.
  final CloudDirectory sealedDirectory;
  final CloudDocumentStore store;
  final CloudFileStore files;

  /// The account's space, every app's together, and archive requests.
  final CloudStorageSpace space;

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

  /// Called once the account is deleted ([deleteAccount]): its books
  /// become the ones kept signed out (`AccountStorage`).
  final Future<void> Function(String accountId)? onAccountDeleted;

  /// The chapter the reader is at in a book, by its index, or null when it
  /// wasn't read: what comes of the book begins there.
  final Future<int?> Function(String bookId)? readingAt;

  /// The oldest build of the app that may still sync, asked before a round
  /// at most every [buildCheckEvery].
  final CloudAppVersions versions;

  /// This build's number, the one after the "+" in its version; null when
  /// it has none, which no minimum stops.
  final int? build;

  /// The account's sync subscription. Sync is paid for on the account, so
  /// each round asks whether it may run.
  final CloudBilling billing;

  /// Buying the plan in Google Play or the App Store, in a build from
  /// there; null where it is bought on anttila.dev.
  final StoreCheckout? storeCheckout;

  final Duration every;

  /// How often to look for changes written here since the last round.
  final Duration checkEvery;
  final DateTime Function() clock;

  LibrarySyncStatus get status => _status;
  LibrarySyncStatus _status = LibrarySyncStatus.signedOut;

  /// Whether a round is at work, from its first question to the cloud on:
  /// [LibrarySyncStatus.syncing] only comes once the account, its plan and
  /// its keys are checked, which a slow connection draws out. False where
  /// the last round found that this device can't sync, as the next ones
  /// only check whether it still can't.
  bool get working =>
      _working &&
      switch (_status) {
        LibrarySyncStatus.locked ||
        LibrarySyncStatus.otherAccount ||
        LibrarySyncStatus.unpaid ||
        LibrarySyncStatus.outdated => false,
        _ => true,
      };
  bool _working = false;

  /// What went wrong in the last round, when it [LibrarySyncStatus.failed].
  String? get error => _error;
  String? _error;

  DateTime? get lastSynced => _lastSynced;
  DateTime? _lastSynced;

  /// How full the account's cloud space was at the last look, or null
  /// before one. Looked up every few rounds, and when the cloud said full.
  CloudStorageUse? get storage => _storage;

  /// The account's sync subscription as the last round found it; null
  /// before a round asked.
  SyncSubscription? get subscription => _subscription;
  SyncSubscription? _subscription;

  /// Asks the seller for the subscription again (just paid, say) and runs
  /// a round with what it says.
  Future<void> refreshSubscription() async {
    try {
      await billing.refreshSubscription();
    } on CloudException {
      // The round says what is wrong, offline or otherwise.
    }
    await syncNow();
  }

  /// What each plan costs a year in the store, as the store writes it; read
  /// once, and again after a failure.
  Future<Map<SyncPlan, String>> storePrices() {
    final checkout = storeCheckout;
    if (checkout == null) return _noPrices;
    return _storePrices ??= checkout.prices().catchError((Object error) {
      _storePrices = null;
      AppLogger().w('Could not read the store\'s prices: $error');
      return const <SyncPlan, String>{};
    });
  }

  Future<Map<SyncPlan, String>>? _storePrices;
  static final _noPrices = Future.value(const <SyncPlan, String>{});

  /// Once the server keeps a plan bought in the store, a round reads the
  /// subscription again and syncs.
  void _storeChanged() {
    if (storeCheckout?.status == StoreCheckoutStatus.saved && !_disposed) {
      requestSync();
    }
  }

  CloudStorageUse? _storage;
  DateTime? _storageReadAt;

  /// Deletes the signed-in anttila.dev account for good, in every app that
  /// uses it. The server ends its plans first, so it is never charged
  /// again. The library stays on this device; its keys for the account are
  /// forgotten here, and it is signed out.
  Future<void> deleteAccount() async {
    final account = auth.account;
    if (account == null) throw const CloudAccessDenied('Not signed in');
    await auth.deleteAccount();
    await keys.forgetAccount(account);
    _subscription = null;
    await onAccountDeleted?.call(account.id);
    requestSync();
  }

  /// After each round that brought other devices' changes, the scopes they
  /// went into: book ids, and [libraryScope] for the series and glossaries.
  /// [picturesArrived] says pictures came. The screens showing them read
  /// the database again.
  Stream<Set<String>> get pulled => _pulled.stream;
  final _pulled = StreamController<Set<String>>.broadcast();
  final _pulledScopes = <String>{};

  /// The scope name [pulled] uses for "pictures came".
  static const picturesArrived = '#pictures';

  /// The scope name [pulled] uses for "the reading place of book X came",
  /// followed by the book's id.
  static const placeArrived = '#place:';

  CloudAccount? get account => auth.account;

  RowSync? _sync;
  BookRowLog? _log;
  LibraryNames? _names;
  String? _syncAccount;
  Timer? _round;
  Timer? _check;
  Timer? _retry;
  int _offlineRounds = 0;
  DateTime? _roundAt;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  bool _stopped = false;

  void start() {
    keys.onUnlocked = requestSync;
    storeCheckout
      ?..addListener(_storeChanged)
      ..start();
    _round = Timer.periodic(every, (_) => requestSync());
    _check = Timer.periodic(checkEvery, (_) => _syncIfChanged());
    requestSync();
  }

  /// How old the last round has to be for [resumed] to start another, so
  /// going back and forth between windows doesn't sync each time.
  static const resumeAfter = Duration(seconds: 30);

  /// The app came back to the front. Its timers stood still while the phone
  /// had it frozen, so what other devices did meanwhile is fetched now
  /// rather than up to [every] later.
  void resumed() {
    final at = _roundAt;
    if (at == null ||
        _status == LibrarySyncStatus.offline ||
        clock().difference(at).abs() >= resumeAfter) {
      requestSync();
    }
  }

  /// How soon a round that found the cloud out of reach is tried again: a
  /// phone just woken has its connection back in a moment. After these the
  /// round every [every] is enough.
  static const offlineRetries = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  void _retryOffline() {
    if (_status != LibrarySyncStatus.offline) {
      _offlineRounds = 0;
      return;
    }
    // Only while sync runs by itself ([start]).
    if (_round == null || _disposed || _stopped) return;
    if (_offlineRounds < offlineRetries.length) {
      _retry = Timer(offlineRetries[_offlineRounds++], requestSync);
    }
  }

  /// Runs a round now, or right after the one running.
  void requestSync() {
    if (_disposed || _stopped) return;
    if (_running != null) {
      _again = true;
      return;
    }
    _retry?.cancel();
    _running = _loop().whenComplete(() {
      _running = null;
      _retryOffline();
    });
  }

  /// Runs a round and waits for it, for "Sync now" and tests.
  Future<void> syncNow() {
    requestSync();
    return idle;
  }

  /// Once no round is running, at once when none is.
  @visibleForTesting
  Future<void> get idle async {
    while (_running != null) {
      await _running;
    }
  }

  Future<void> _loop() async {
    do {
      _again = false;
      _roundAt = clock();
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
    } while (_again && !_disposed && !_stopped);
    if (_working) {
      _working = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Ends the round running after the step it is at and starts no other,
  /// before the database closes (another account's opens, say). The rest of
  /// a long download goes on when this library opens again.
  Future<void> stop() async {
    _stopped = true;
    _sync?.stop();
    _round?.cancel();
    _check?.cancel();
    _retry?.cancel();
    while (_running != null) {
      await _running;
    }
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
    _working = true;
    if (!_disposed) notifyListeners();
    if (await _outdated()) {
      _set(LibrarySyncStatus.outdated);
      return;
    }
    try {
      _subscription = await billing.syncSubscription(CloudConfig.app);
    } on CloudUnavailable {
      _set(LibrarySyncStatus.offline);
      return;
    } on CloudException catch (e) {
      _set(LibrarySyncStatus.failed, error: e.message);
      return;
    }
    if (!_subscription!.allowed) {
      _set(LibrarySyncStatus.unpaid);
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
      final scripts = await sealedDirectory.scripts();
      final live = {
        for (final script in scripts)
          if (script.projectId == account.id && script.deletedAt == null)
            script.id,
      };
      await _moveBooks(sync, live);
      final scopes = await _scopes(account.id, scripts);
      // The books someone waits for come first, each ready once it is in.
      // One asked for from here on is the next round's.
      final wanted = await _downloading();
      await sync.sync([libraryScope]);
      for (final bookId in wanted) {
        if (scopes.contains(bookId)) await sync.sync([bookId]);
        await _finishDownload(bookId);
      }
      final others = [
        for (final scope in scopes)
          if (scope != libraryScope && !wanted.contains(scope)) scope,
      ];
      if (others.isNotEmpty) await sync.sync(others);
      await db.projectsDao.adoptLeftBooks();
      await _deleteGoneBooks(live);
      final pictureSync = PictureSync(
        db: db,
        files: files,
        log: _log!,
        names: _names!,
        store: pictures,
        live: live,
      );
      final arrived = await pictureSync.run();
      if (arrived > 0) _pulledScopes.add(picturesArrived);
      await _deleteOldLogs(pictureSync, live);
      _lastSynced = clock();
      await readStorage();
      _set(LibrarySyncStatus.synced);
    } on RowSyncStopped {
      // The library is closing.
    } on CloudUnavailable {
      _set(LibrarySyncStatus.offline);
    } on CloudUnpaid {
      // It ended since the round asked.
      _subscription = await billing
          .syncSubscription(CloudConfig.app)
          .catchError((_) => _subscription!);
      _set(LibrarySyncStatus.unpaid);
    } on CloudFull catch (e) {
      await readStorage(force: true);
      _set(LibrarySyncStatus.full, error: e.message);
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
      _tellPulled();
    }
  }

  void _tellPulled() {
    if (_pulledScopes.isNotEmpty && !_disposed) {
      _pulled.add({..._pulledScopes});
    }
    _pulledScopes.clear();
  }

  /// The chapter being waited for in a book, by its index: the reader
  /// stands at the page in its place.
  final _waitedFor = <String, int>{};

  /// Brings chapter [chapterIndex] of [bookId], which is downloading, before
  /// the others, until [stopWaiting].
  void waitFor(String bookId, int chapterIndex) =>
      _waitedFor[bookId] = chapterIndex;

  void stopWaiting(String bookId, int chapterIndex) {
    if (_waitedFor[bookId] == chapterIndex) _waitedFor.remove(bookId);
  }

  /// Whether the cloud no longer lets this build sync, asked at most every
  /// [buildCheckEvery]; a failure keeps what was said last.
  Future<bool> _outdated() async {
    final build = this.build;
    if (build == null) return false;
    final at = clock();
    final checked = _buildCheckedAt;
    if (checked != null && at.difference(checked) < buildCheckEvery) {
      return _tooOld;
    }
    try {
      _tooOld = build < await versions.minimumBuild();
      _buildCheckedAt = at;
    } on CloudException {
      // Asked again next round.
    }
    return _tooOld;
  }

  bool _tooOld = false;
  DateTime? _buildCheckedAt;

  /// How often a round asks again for the oldest build that may sync. It
  /// changes rarely, and only by hand.
  static const buildCheckEvery = Duration(minutes: 15);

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
      // A book's text goes in chapter by chapter, from the one being read:
      // the app reads the same database, and would wait for a whole novel.
      steps: RowSteps(
        partOf: chapterOfRow,
        placeIn: (scope) async => scope == libraryScope
            ? null
            : _waitedFor[scope] ?? await readingAt?.call(scope),
      ),
      onApplied: (db, changes) async {
        if (await _scopeOf(changes) case final scope?) {
          _pulledScopes.add(scope);
          await _dropDoubles([
            for (final change in changes)
              if (change.table == 'paragraphs') change.uid,
          ]);
          // The reading place another device left can be taken once its
          // chapter is listed, before the text comes.
          if (changes.any((change) => change.table == 'chapters') &&
              !_disposed) {
            _pulled.add({'$placeArrived$scope'});
          }
        }
        for (final change in changes) {
          if (change.table != 'books') continue;
          if (change.kind == AppliedKind.inserted) {
            // A book another device has: listed here, its content stays
            // in the cloud until it is opened.
            await db.customStatement(
              'UPDATE books SET download_state = ? WHERE id = ? AND NOT '
              'EXISTS (SELECT 1 FROM chapters WHERE book_id = books.id)',
              [BookDownload.cloud, change.uid],
            );
          }
          if (change.kind != AppliedKind.deleted) {
            _pulledScopes.add('$placeArrived${change.uid}');
          }
        }
      },
    );
    await sync.install();
    for (final statement in _coverTriggers) {
      await db.customStatement(statement);
    }
    _syncAccount = accountId;
    _names = names;
    _log = log;
    return _sync = sync;
  }

  /// Drops the lines of a web novel that wait for their translation here
  /// where another device's has come for the same place, among [arrived]: both
  /// devices took a line the author added, each as a row of its own.
  Future<void> _dropDoubles(List<String> arrived) async {
    if (arrived.isEmpty) return;
    await db.customUpdate(
      '''
    DELETE FROM paragraphs WHERE translation = '' AND joined = 0
      AND chapter_id IN (SELECT chapter_id FROM paragraphs
        WHERE uid IN (SELECT value FROM json_each(?)))
      AND NOT EXISTS (SELECT 1 FROM sync_rows r
        WHERE r.tbl = 'paragraphs' AND r.uid = paragraphs.uid)
      AND EXISTS (SELECT 1 FROM paragraphs o
        JOIN sync_rows r ON r.tbl = 'paragraphs' AND r.uid = o.uid
        WHERE o.chapter_id = paragraphs.chapter_id
        AND o.position = paragraphs.position AND o.id <> paragraphs.id)
    ''',
      variables: [Variable.withString(jsonEncode(arrived))],
      updates: {db.paragraphs},
      updateKind: UpdateKind.delete,
    );
  }

  /// Settles the books that synced in batches before their text became
  /// paragraphs, whose logs start anew.
  ///
  /// A book the upgrade converted here joins its new log if another device
  /// was first, and otherwise goes up with this round. A book only the
  /// cloud has is converted from its old log when it is downloaded here,
  /// unless a device moved it before.
  Future<void> _moveBooks(RowSync sync, Set<String> live) async {
    final names = _names!;
    final joining = <String>[];
    for (final bookId in await _moved(movedHere)) {
      if (live.contains(await names.scriptOf(bookId))) {
        joining.add(bookId);
      } else {
        await _setMoved(bookId, movedUp);
      }
    }
    if (joining.isNotEmpty) {
      await sync.joinLate(joining, settle: _dropBeyondEnd);
      for (final bookId in joining) {
        await _setMoved(bookId, null);
      }
    }
    for (final bookId in await _downloading()) {
      if (live.contains(await names.scriptOf(bookId))) continue;
      final old = await names.oldScriptOf(bookId);
      if (!live.contains(old) ||
          await db.paragraphsDao.bookHasChapters(bookId)) {
        continue;
      }
      final log = OldBookLog(bookId, await _log!.read(old, 0));
      if (await log.writeTo(db)) await _setMoved(bookId, movedUp);
    }
  }

  /// Lines after the end of their chapter, as the device that moved book
  /// [bookId] counts them: this one had split the original otherwise.
  Future<void> _dropBeyondEnd(String bookId) => db.customUpdate(
    'DELETE FROM paragraphs WHERE chapter_id IN '
    '(SELECT id FROM chapters WHERE book_id = ?) AND position >= '
    '(SELECT paragraph_count FROM chapters WHERE id = chapter_id)',
    variables: [Variable.withString(bookId)],
    updates: {db.paragraphs},
    updateKind: UpdateKind.delete,
  );

  /// Deletes the old logs of the books this device moved, once their text
  /// and pictures are with the new ones.
  Future<void> _deleteOldLogs(PictureSync pictures, Set<String> live) async {
    for (final bookId in await _moved(movedUp)) {
      final waiting = await db
          .customSelect(
            'SELECT 1 FROM sync_pending WHERE scope = ? LIMIT 1',
            variables: [Variable.withString(bookId)],
          )
          .get();
      if (waiting.isNotEmpty || !await pictures.allSent(bookId)) continue;
      final old = await _names!.oldScriptOf(bookId);
      if (live.contains(old)) await _deleteScript(old, bookId);
      await _setMoved(bookId, null);
    }
  }

  Future<List<String>> _moved(String state) async => [
    for (final row
        in await db
            .customSelect(
              'SELECT key FROM sync_meta WHERE key LIKE ? AND value = ?',
              variables: [
                Variable.withString('$movedPrefix%'),
                Variable.withString(state),
              ],
            )
            .get())
      row.read<String>('key').substring(movedPrefix.length),
  ];

  Future<void> _setMoved(String bookId, String? state) => state == null
      ? db.customStatement('DELETE FROM sync_meta WHERE key = ?', [
          movedKey(bookId),
        ])
      : db.customStatement(
          'INSERT OR REPLACE INTO sync_meta (key, value) VALUES (?, ?)',
          [movedKey(bookId), state],
        );

  /// The scope a pulled change went into. One application is one scope's
  /// batches, so its first change names them all. A deleted row's is with
  /// its tombstone.
  Future<String?> _scopeOf(List<AppliedChange> changes) async {
    final change = changes.first;
    final row = await db
        .customSelect(
          'SELECT scope FROM sync_rows WHERE tbl = ?1 AND uid = ?2 '
          'UNION ALL '
          'SELECT scope FROM sync_tombstones WHERE tbl = ?1 AND uid = ?2 '
          'LIMIT 1',
          variables: [
            Variable.withString(change.table),
            Variable.withString(change.uid),
          ],
        )
        .getSingleOrNull();
    return row?.read<String>('scope');
  }

  /// The scopes with batches this device hasn't pulled: the library, and
  /// the books this device keeps (or is downloading) whose log moved on. A
  /// book only on this device needs no pull; its rows go up anyway. A
  /// book only in the cloud waits until it is opened ([download]).
  Future<List<String>> _scopes(
    String accountId,
    List<CloudScript> scripts,
  ) async {
    final positions = {
      for (final row
          in await db
              .customSelect('SELECT scope, position FROM sync_scopes')
              .get())
        row.read<String>('scope'): row.read<int>('position'),
    };
    final names = _names!;
    // The books kept here; any other book (only in the cloud, or not
    // listed here yet) is downloaded when it is opened.
    final here = {
      for (final row
          in await db
              .customSelect(
                'SELECT id FROM books WHERE download_state IS NULL '
                'OR download_state = ? ORDER BY last_accessed_at DESC',
                variables: [Variable.withString(BookDownload.downloading)],
              )
              .get())
        row.read<String>('id'),
    };
    final scopes = <String>[libraryScope];
    for (final script in scripts) {
      if (script.projectId != accountId || script.deletedAt != null) continue;
      final scope = script.id == accountId ? libraryScope : script.title;
      if (scope == libraryScope || !here.contains(scope)) continue;
      // A title that isn't the book the script is named for was not
      // written by this app.
      if (await names.scriptOf(scope) != script.id) continue;
      if (script.lastPosition > (positions[scope] ?? 0)) scopes.add(scope);
    }
    // The book opened last comes first.
    final order = {for (final (i, id) in here.indexed) id: i};
    return scopes..sort((a, b) => (order[a] ?? -1).compareTo(order[b] ?? -1));
  }

  /// Downloads book [bookId] at once: its chapters, paragraphs and pictures
  /// come with the next round, which this starts, from the reader's place on,
  /// and can be read as they come. Returns when it ran;
  /// [isDownloaded] tells whether the book came.
  Future<void> download(String bookId) async {
    await db.customStatement(
      'UPDATE books SET download_state = ? WHERE id = ? AND '
      'download_state = ?',
      [BookDownload.downloading, bookId, BookDownload.cloud],
    );
    db.notifyUpdates({const TableUpdate('books')});
    await syncNow();
  }

  /// Whether book [bookId]'s content is on this device.
  Future<bool> isDownloaded(String bookId) async {
    final row = await db
        .customSelect(
          'SELECT download_state AS s FROM books WHERE id = ?',
          variables: [Variable.withString(bookId)],
        )
        .getSingleOrNull();
    return row != null && row.readNullable<String>('s') == null;
  }

  /// Frees this device of book [bookId]'s content, keeping it in the cloud
  /// and in the library: what waits to go up goes first, then its
  /// chapters, paragraphs and pictures are deleted here only, and the cloud is
  /// asked to move its log to the archive, as no device may need it soon.
  /// Throws [CloudException] when the cloud can't be reached or the book
  /// isn't in it, and leaves the book as it was.
  Future<void> removeDownload(String bookId) async {
    final account = auth.account;
    if (account == null || keys.state != AccountKeyState.unlocked) {
      throw const CloudAccessDenied('Sign in to sync first.');
    }
    final sync = await _rowSync(account.id);
    // Everything of the book goes up first, so nothing is lost.
    await syncNow();
    if (_status != LibrarySyncStatus.synced) {
      throw CloudUnavailable(_error ?? 'The cloud could not be reached.');
    }
    final script = await _names!.scriptOf(bookId);
    await sync.forget(bookId);
    await db.transaction(() async {
      // The lines that never went up: the site has them.
      await db.paragraphsDao.deleteOrphans();
      await db.customStatement(
        'DELETE FROM translation_edits WHERE book_id = ?',
        [bookId],
      );
      await db.customStatement('DELETE FROM ai_sessions WHERE book_id = ?', [
        bookId,
      ]);
      await db.customStatement(
        'UPDATE books SET download_state = ? WHERE id = ?',
        [BookDownload.cloud, bookId],
      );
    });
    db.notifyUpdates({
      const TableUpdate('books'),
      const TableUpdate('chapters'),
      const TableUpdate('paragraphs'),
      const TableUpdate('paragraph_notes'),
      const TableUpdate('bookmarks'),
      const TableUpdate('summary_lines'),
    });
    await pictures.removeUnused();
    try {
      await space.requestArchive(script);
    } on CloudException catch (e) {
      // The nightly run archives it in time anyway.
      AppLogger().w('Could not ask for $bookId to be archived: $e');
    }
  }

  /// Book [bookId], whose download was asked for, is here now, as its whole
  /// log came in.
  Future<void> _finishDownload(String bookId) async {
    await db.customStatement(
      'UPDATE books SET download_state = NULL WHERE id = ? '
      'AND download_state = ?',
      [bookId, BookDownload.downloading],
    );
    db.notifyUpdates({const TableUpdate('books')});
    _pulledScopes
      ..add(bookId)
      // Its reading place can be taken now that its chapters are here.
      ..add('$placeArrived$bookId');
    _tellPulled();
  }

  /// The books whose download was asked for.
  Future<List<String>> _downloading() async => [
    for (final row
        in await db
            .customSelect(
              'SELECT id FROM books WHERE download_state = ?',
              variables: [Variable.withString(BookDownload.downloading)],
            )
            .get())
      row.read<String>('id'),
  ];

  /// Deletes in the cloud the books deleted from the library (on any
  /// device), so their logs and pictures stop taking room. The cloud
  /// removes them for good a week later. [live] are the account's scripts.
  Future<void> _deleteGoneBooks(Set<String> live) async {
    final gone = await db
        .customSelect("SELECT uid FROM sync_tombstones WHERE tbl = 'books'")
        .get();
    for (final row in gone) {
      final bookId = row.read<String>('uid');
      // Imported again since: the book is back.
      if (await db.booksDao.getBook(bookId) != null) continue;
      for (final script in [
        await _names!.scriptOf(bookId),
        await _names!.oldScriptOf(bookId),
      ]) {
        if (live.contains(script)) await _deleteScript(script, bookId);
      }
    }
  }

  Future<void> _deleteScript(String script, String bookId) async {
    try {
      await sealedDirectory.deleteScript(script);
    } on CloudUnavailable {
      rethrow;
    } on CloudException catch (e) {
      AppLogger().w('Could not delete a log of $bookId in the cloud: $e');
    }
  }

  /// Reads how full the account's space is, at most every few minutes
  /// unless [force]d (after the cloud said it is full, or the space was
  /// changed).
  Future<void> readStorage({bool force = false}) async {
    final at = _storageReadAt;
    if (!force && at != null && clock().difference(at).inMinutes < 10) return;
    try {
      _storage = await space.storageUse();
      _storageReadAt = clock();
      if (!_disposed) notifyListeners();
    } on CloudException catch (e) {
      AppLogger().w('Could not read the cloud space used: $e');
    }
  }

  void _set(LibrarySyncStatus status, {String? error}) {
    _status = status;
    _error = error;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    storeCheckout
      ?..removeListener(_storeChanged)
      ..dispose();
    _round?.cancel();
    _check?.cancel();
    _retry?.cancel();
    if (keys.onUnlocked == requestSync) keys.onUnlocked = null;
    _pulled.close();
    super.dispose();
  }
}
