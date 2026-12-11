import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/account/domain/account_storage.dart';
import '../database/app_database.dart';

import '../database/daos/glossary_dao.dart';

/// The open [AccountStorage], or null where the app runs on the one
/// database (tests).
final accountStorageProvider = Provider<AccountStorage?>((ref) => null);

/// Provides the Drift database instance
final databaseProvider = Provider<AppDatabase>((ref) {
  // AppDatabase is a singleton; lifecycle is managed explicitly by
  // AppDatabase.resetDatabase/deleteDatabaseFile maintenance helpers.
  // Closing on provider disposal can leave a closed singleton reused.
  // It is another one once another account's library opens.
  final storage = ref.watch(accountStorageProvider);
  if (storage != null) {
    void switched() => ref.invalidateSelf();
    storage.addListener(switched);
    ref.onDispose(() => storage.removeListener(switched));
  }
  return AppDatabase();
});

/// Provides the GlossaryDao for glossary operations
final glossaryDaoProvider = Provider<GlossaryDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.glossaryDao;
});
