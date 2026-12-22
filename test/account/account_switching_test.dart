import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/cloud/supabase_cloud.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:honyakuai/features/account/account_switching.dart';
import 'package:honyakuai/features/account/domain/account_storage.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The cloud as far as who is signed in; everything else is offline.
class _OfflineCloud implements SupabaseCloud {
  final _changes = StreamController<CloudAccount?>.broadcast();

  @override
  CloudAccount? account;

  @override
  Stream<CloudAccount?> get accountChanges => _changes.stream;

  void show(String? id) {
    account = id == null ? null : CloudAccount(id: id, email: '$id@x.dev');
    _changes.add(account);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const CloudUnavailable('offline');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late AccountStorage storage;
  late _OfflineCloud cloud;
  late ProviderContainer container;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('honyaku_switching_');
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Honyaku AI',
      packageName: 'dev.anttila.honyakuai',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    final preferences = await SharedPreferences.getInstance();
    cloud = _OfflineCloud();
    storage = await AccountStorage.start(
      preferences: preferences,
      signedIn: () async => null,
      support: dir,
    );
    container = ProviderContainer(
      overrides: [
        accountStorageProvider.overrideWithValue(storage),
        cloudProvider.overrideWith((ref) async => cloud),
      ],
    );
    addTearDown(() async {
      container.dispose();
      storage.dispose();
      await AppDatabase.closeShared();
      currentDatabaseFolder = null;
      await dir.delete(recursive: true);
    });
  });

  test('signing in, and in with another account, syncs that account\'s '
      'library without a restart', () async {
    container
      ..listen(accountSwitchingProvider, (_, _) {})
      ..listen(librarySyncProvider, (_, _) {});
    // Settings covers the library while someone signs in, which pauses
    // what the library shows.
    container.listen(allBooksProvider, (_, _) {}).pause();
    await container.read(librarySyncProvider.future);
    await container.read(accountSwitchingProvider.future);

    for (final id in ['a', 'b', null, 'a']) {
      cloud.show(id);
      await Future<void>.delayed(const Duration(milliseconds: 800));

      expect(storage.slot?.accountId, id);
      final sync = await container.read(librarySyncProvider.future);
      expect(await sync!.boundAccount(), id ?? '-');
      await sync.syncNow();
      expect(
        sync.status,
        id == null ? LibrarySyncStatus.signedOut : LibrarySyncStatus.offline,
        reason: 'signed in as $id',
      );
    }
  });

  test('sync is built again when only whose library is open changes, as '
      'when its database could be read a moment before', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final early = ProviderContainer(
      overrides: [
        accountStorageProvider.overrideWithValue(storage),
        cloudProvider.overrideWith((ref) async => cloud),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(() async {
      early.dispose();
      await db.close();
    });
    early.listen(librarySyncProvider, (_, _) {});
    await early.read(librarySyncProvider.future);

    await storage.signedIn('a');

    final sync = await early.read(librarySyncProvider.future);
    expect(await sync!.boundAccount(), 'a');
  });
}
