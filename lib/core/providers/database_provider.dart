import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../database/daos/glossary_dao.dart';
import '../database/daos/chapter_dao.dart';
import '../database/daos/metadata_dao.dart';

/// Provides the Drift database instance
final databaseProvider = Provider.autoDispose<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(() => database.close());
  return database;
});

/// Provides the GlossaryDao for glossary operations
final glossaryDaoProvider = Provider<GlossaryDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.glossaryDao;
});

/// Provides the ChapterDao for chapter operations
final chapterDaoProvider = Provider<ChapterDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.chapterDao;
});

/// Provides the MetadataDao for book metadata operations
final metadataDaoProvider = Provider<MetadataDao>((ref) {
  final database = ref.watch(databaseProvider);
  return database.metadataDao;
});
