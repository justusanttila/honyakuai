import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:encrypted_sync/account/account_keys.dart';
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/crypto/encrypted_cloud.dart';
import 'package:encrypted_sync/crypto/keyring.dart';
import 'package:encrypted_sync/testing/fake_cloud.dart';
import 'package:encrypted_sync/testing/fake_keys.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

/// One of alice's devices running HonyakuAI: its own database and picture
/// folder, the shared fake cloud.
class LibraryDevice {
  LibraryDevice(
    this.name,
    FakeServer server,
    FakeKeyServer keyServer,
    this.root, {
    int? build = 10,
    DateTime Function()? clock,
    FakeBilling? billing,
    StoreCheckout Function(FakeBilling billing, FakeAuth auth)? storeCheckout,
    QueryExecutor? database,
    Future<int?> Function(AppDatabase db, String bookId)? readingAt,
  }) : billing = billing ?? FakeBilling(),
       db = AppDatabase.connect(
         DatabaseConnection(database ?? NativeDatabase.memory()),
       ),
       auth = FakeAuth(),
       cloud = KeyedCloud(server, 'alice@example.com', keyServer) {
    pictures = BookImageStore(
      db,
      directory: () async => Directory('${root.path}/$name/pictures'),
    );
    keys = AccountKeys(
      auth: auth,
      directory: cloud,
      keyringFor: (accountId) => Keyring(
        keys: FakeKeyStore(keyServer, accountId),
        vault: vault,
        accountId: accountId,
        deviceId: 'device-$name',
        app: 'honyakuai',
      ),
      projectOf: (_) async => auth.account?.id,
      platform: DevicePlatform.windows,
      approvalPoll: null,
    );
    sync = LibrarySync(
      db: db,
      auth: auth,
      sealedDirectory: EncryptedDirectory(cloud, keys),
      store: EncryptedDocumentStore(cloud, keys),
      files: EncryptedFileStore(cloud, keys),
      space: cloud,
      keys: keys,
      pictures: pictures,
      deviceId: 'device-$name',
      boundAccount: () async => bound,
      bindAccount: (id) async => bound = id,
      onAccountDeleted: (id) async => deletedHere.add(id),
      readingAt: readingAt == null ? null : (id) => readingAt(db, id),
      versions: cloud,
      build: build,
      clock: clock ?? DateTime.now,
      billing: this.billing,
      storeCheckout: storeCheckout?.call(this.billing, auth),
    );
  }

  final String name;
  final Directory root;

  /// The account's subscription, shared by its devices.
  final FakeBilling billing;
  final AppDatabase db;
  final FakeAuth auth;
  final KeyedCloud cloud;
  final vault = FakeKeyVault();
  late final BookImageStore pictures;
  late final AccountKeys keys;
  late final LibrarySync sync;
  String? bound;

  /// The accounts deleted from this device, whose books went to the
  /// signed-out ones.
  final deletedHere = <String>[];

  Future<void> signIn() =>
      auth.signIn(email: 'alice@example.com', password: 'password');

  /// Imports the tiny EPUB (one picture) into a series of its own.
  Future<Book> importBook(File file) async {
    final project = await db.projectsDao.createProject('Saga');
    final book = await ProjectLibrary(
      db,
    ).addOrOpen(projectId: project, path: file.path);
    await BookStructure(
      repository: TranslationRepository(db: db),
      images: pictures,
    ).storeFromFile(bookId: book.id, path: file.path);
    return book;
  }

  Future<List<String>> titles() async => [
    for (final row
        in await db
            .customSelect('SELECT title FROM books ORDER BY title')
            .get())
      row.read<String>('title'),
  ];

  Future<String?> downloadState(String bookId) async =>
      (await db
              .customSelect(
                'SELECT download_state AS s FROM books WHERE id = ?',
                variables: [Variable.withString(bookId)],
              )
              .getSingle())
          .readNullable<String>('s');

  /// Signs in and unlocks with the [code] another device showed.
  Future<void> join(String code) async {
    await signIn();
    await sync.syncNow();
    await keys.recover(code);
    await sync.syncNow();
  }

  Future<int> count(String sql) async =>
      (await db.customSelect(sql).getSingle()).data.values.single! as int;

  Future<bool> recording() async =>
      await count(
        "SELECT count(*) FROM sqlite_master WHERE name = 'sync_outbox'",
      ) ==
      1;

  Future<void> dispose() async {
    sync.dispose();
    keys.dispose();
    await db.close();
  }
}
