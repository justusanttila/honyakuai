import 'dart:io';

import 'package:account_databases/account_databases.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:encrypted_sync/testing/fake_cloud.dart';
import 'package:encrypted_sync/testing/fake_keys.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:honyakuai/features/account/account_switching.dart';
import 'package:honyakuai/features/account/domain/account_storage.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'library_device.dart';

/// Reset database data while signed in deletes the account's library from
/// this device only: the books stay in the account, and the next sign-in
/// starts empty for sync to fill.
void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late Directory dir;
  late AccountStorage storage;
  late FakeServer server;
  late LibraryDevice device;
  late ProviderContainer container;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('honyaku_delete_');
    SharedPreferences.setMockInitialValues({});
    storage = await AccountStorage.start(
      preferences: await SharedPreferences.getInstance(),
      signedIn: () async => (id: 'alice', email: 'alice@example.com'),
      support: dir,
    );
    await AppDatabase()
        .into(AppDatabase().books)
        .insert(
          BooksCompanion.insert(
            id: 'night',
            title: 'Night',
            language: 'ja',
            createdAt: DateTime.utc(2026),
            lastAccessedAt: DateTime.utc(2026),
          ),
        );
    server = FakeServer();
    device = LibraryDevice('phone', server, FakeKeyServer(), dir);
    await device.signIn();
    container = ProviderContainer(
      overrides: [
        accountStorageProvider.overrideWithValue(storage),
        librarySyncProvider.overrideWith((ref) async => device.sync),
      ],
    );
    await container.read(librarySyncProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await device.dispose();
    storage.dispose();
    await AppDatabase.closeShared();
    currentDatabaseFolder = null;
    await dir.delete(recursive: true);
  });

  Future<List<String>> books() async => [
    for (final row
        in await AppDatabase().customSelect('SELECT id FROM books').get())
      row.read<String>('id'),
  ];

  test('signs out and deletes the account\'s library here only', () async {
    expect(await syncBeforeDeleting(container), isTrue);
    await deleteAccountFromDevice(container);

    expect(device.auth.account, isNull);
    expect(storage.slot, DatabaseSlot.unsigned);
    final folder = storage.databases.folderOf(DatabaseSlot.account('alice'));
    expect(
      File(p.join(folder.path, AccountStorage.databaseFile)).existsSync(),
      isFalse,
    );

    await storage.signedIn('alice');
    expect(await books(), isEmpty);
  });

  test('says when the last round did not go through', () async {
    server.offline = true;
    expect(await syncBeforeDeleting(container), isFalse);
    expect(storage.slot, DatabaseSlot.account('alice'));
    expect(await books(), ['night']);
  });
}
