import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../database/daos/glossary_dao.dart';
import '../database/daos/metadata_dao.dart';

/// Provides the Drift database instance
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();

  // Ensure connections are released when the provider is invalidated.
  ref.onDispose(() {
    // Fire-and-forget close is sufficient to release file locks.
    db.close();
  });

  return db;
});

/// Provides the GlossaryDao for glossary operations
final glossaryDaoProvider = Provider<GlossaryDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.glossaryDao;
});

/// Provides the MetadataDao for book metadata operations
final metadataDaoProvider = Provider<MetadataDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.metadataDao;
});
