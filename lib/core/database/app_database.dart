import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../services/app_logger.dart';
import 'daos/batches_dao.dart';
import 'daos/books_dao.dart';
import 'daos/chapter_batch_junction_dao.dart';
import 'daos/chapters_dao.dart';
import 'daos/glossary_dao.dart';
import 'daos/metadata_dao.dart';
import 'tables/batches_table.dart';
import 'tables/book_metadata_table.dart';
import 'tables/books_table.dart';
import 'tables/chapter_batch_junction_table.dart';
import 'tables/chapters_table.dart';
import 'tables/glossary_table.dart';

part 'app_database.g.dart';
part 'app_database_migrations.dart';
part 'app_database_seed.dart';
part 'app_database_maintenance.dart';

@DriftDatabase(
  tables: [
    GlossaryEntries,
    BookMetadata,
    Books,
    Chapters,
    Batches,
    ChapterBatchJunction,
  ],
  daos: [
    GlossaryDao,
    MetadataDao,
    BooksDao,
    ChaptersDao,
    BatchesDao,
    ChapterBatchJunctionDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  static AppDatabase? _instance;

  factory AppDatabase() {
    _instance ??= AppDatabase._internal();
    return _instance!;
  }

  AppDatabase._internal() : super(_openConnection());

  AppDatabase.connect(super.connection) : super.connect();

  @override
  int get schemaVersion => 14;

  @override
  MigrationStrategy get migration => buildAppDatabaseMigration(this);

  Future<void> clearAllData() => clearAllDataImpl(this);

  static Future<AppDatabase> resetDatabase() => resetDatabaseImpl();

  static Future<void> deleteDatabaseFile() => deleteDatabaseFileImpl();
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'app_database.sqlite'));

    if (const bool.fromEnvironment('dart.vm.product')) {
      return NativeDatabase.createInBackground(file);
    }
    return NativeDatabase(file);
  });
}
