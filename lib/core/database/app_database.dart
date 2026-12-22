import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../services/app_logger.dart';
import 'daos/ai_sessions_dao.dart';
import 'daos/batches_dao.dart';
import 'daos/books_dao.dart';
import 'daos/chapter_batch_junction_dao.dart';
import 'daos/chapters_dao.dart';
import 'daos/glossary_dao.dart';
import 'daos/projects_dao.dart';
import 'daos/shelves_dao.dart';
import 'tables/ai_sessions_table.dart';
import 'tables/batches_table.dart';
import 'tables/book_images_table.dart';
import 'tables/books_table.dart';
import 'tables/chapter_batch_junction_table.dart';
import 'tables/chapters_table.dart';
import 'tables/glossary_table.dart';
import 'tables/projects_table.dart';
import 'tables/shelves_table.dart';

part 'app_database.g.dart';
part 'app_database_migrations.dart';
part 'app_database_seed.dart';
part 'app_database_maintenance.dart';

@DriftDatabase(
  tables: [
    GlossaryEntries,
    Books,
    Chapters,
    Batches,
    ChapterBatchJunction,
    AiSessions,
    Projects,
    BookImages,
    Shelves,
    ShelfSeries,
  ],
  daos: [
    GlossaryDao,
    BooksDao,
    ChaptersDao,
    BatchesDao,
    ChapterBatchJunctionDao,
    AiSessionsDao,
    ProjectsDao,
    ShelvesDao,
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
  int get schemaVersion => 26;

  @override
  MigrationStrategy get migration => buildAppDatabaseMigration(this);

  /// Closes the file without waiting for screens that are covered by
  /// another. Riverpod pauses what a covered screen watches, and Drift's own
  /// close waits until every paused stream has heard of it: signing in from
  /// the settings waited for the screen under them, so the account's
  /// database never opened. Those streams end when they are resumed or let
  /// go.
  @override
  Future<void> close() async {
    unawaited(super.close());
    await executor.close();
  }

  Future<void> clearAllData() => clearAllDataImpl(this);

  static Future<AppDatabase> resetDatabase() => resetDatabaseImpl();

  static Future<void> deleteDatabaseFile() => deleteDatabaseFileImpl();

  /// Closes the shared instance, so its file can be replaced (a backup
  /// being restored). The next [AppDatabase()] opens the file again.
  static Future<void> closeShared() => _closeExistingInstanceImpl();

  /// Opens the database in [databaseFolder] as the shared instance, in
  /// place of the one open before, and upgrades it before anything reads
  /// it.
  static Future<AppDatabase> openShared() async {
    await _closeExistingInstanceImpl();
    final db = AppDatabase._internal();
    _instance = db;
    await db.customSelect('SELECT 1').get();
    return db;
  }

  /// Puts an empty database in memory in place of the shared one and
  /// closes that, while one account's database closes and the next opens,
  /// so nothing reads a closed database meanwhile.
  static Future<void> useStandIn() async {
    final closing = _instance;
    _instance = AppDatabase.connect(
      DatabaseConnection(NativeDatabase.memory()),
    );
    await closing?.close();
  }
}

/// The folder of the database open now, one per account
/// (`AccountStorage`); null before one opens, when the support folder holds
/// the database as it did before accounts had their own.
Directory? currentDatabaseFolder;

/// The folder that holds the database file, and the books' pictures kept
/// beside it.
Future<Directory> databaseFolder() async =>
    currentDatabaseFolder ?? await getApplicationSupportDirectory();

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await databaseFolder();
    final file = File(p.join(dbFolder.path, 'app_database.sqlite'));

    if (const bool.fromEnvironment('dart.vm.product')) {
      return NativeDatabase.createInBackground(file);
    }
    return NativeDatabase(file);
  });
}
