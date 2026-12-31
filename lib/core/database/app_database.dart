import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;

import '../../features/paragraphs/data/batch_upgrade.dart';
import '../../services/app_logger.dart';
import 'daos/ai_sessions_dao.dart';
import 'daos/bookmarks_dao.dart';
import 'daos/books_dao.dart';
import 'daos/chapters_dao.dart';
import 'daos/glossary_dao.dart';
import 'daos/paragraphs_dao.dart';
import 'daos/projects_dao.dart';
import 'daos/shelves_dao.dart';
import 'daos/summaries_dao.dart';
import 'daos/copied_voices_dao.dart';
import 'daos/favorite_voices_dao.dart';
import 'daos/voice_readings_dao.dart';
import 'daos/word_readings_dao.dart';
import 'tables/ai_sessions_table.dart';
import 'tables/book_images_table.dart';
import 'tables/books_table.dart';
import 'tables/chapters_table.dart';
import 'tables/glossary_table.dart';
import 'tables/paragraphs_table.dart';
import 'tables/projects_table.dart';
import 'tables/shelves_table.dart';
import 'tables/common_readings_table.dart';
import 'tables/copied_voices_table.dart';
import 'tables/favorite_voices_table.dart';
import 'tables/voice_readings_table.dart';
import 'tables/word_readings_table.dart';

part 'app_database.g.dart';
part 'app_database_migrations.dart';
part 'app_database_seed.dart';
part 'app_database_maintenance.dart';

@DriftDatabase(
  tables: [
    GlossaryEntries,
    Books,
    Chapters,
    Paragraphs,
    ParagraphNotes,
    Bookmarks,
    SummaryLines,
    TranslationEdits,
    AiSessions,
    Projects,
    BookImages,
    Shelves,
    ShelfSeries,
    WordReadingEntries,
    CommonReadings,
    FavoriteVoices,
    CopiedVoices,
    VoiceReadings,
  ],
  daos: [
    GlossaryDao,
    BooksDao,
    ChaptersDao,
    ParagraphsDao,
    AiSessionsDao,
    ProjectsDao,
    ShelvesDao,
    BookmarksDao,
    SummariesDao,
    WordReadingsDao,
    FavoriteVoicesDao,
    CopiedVoicesDao,
    VoiceReadingsDao,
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

  /// The version of the tables this build knows.
  static const currentSchemaVersion = 38;

  @override
  int get schemaVersion => currentSchemaVersion;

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

    final setup = _keepCopyBeforeParagraphs(file.path);
    if (const bool.fromEnvironment('dart.vm.product')) {
      return NativeDatabase.createInBackground(file, setup: setup);
    }
    return NativeDatabase(file, setup: setup);
  });
}

/// The copy of the database kept from before its batches became paragraphs
/// (version 27), beside it: the upgrade deletes what it converts.
const beforeParagraphsFileName = 'app_database.before-paragraphs.sqlite';

/// How long that copy is kept.
const _copyKept = Duration(days: 30);

/// Copies the database at [path] before the upgrade to version 27, and
/// deletes the copy once it is old.
void Function(CommonDatabase db) _keepCopyBeforeParagraphs(String path) {
  final copy = p.join(p.dirname(path), beforeParagraphsFileName);
  return (db) {
    final version = db.userVersion;
    final file = File(copy);
    if (version >= 27 && file.existsSync()) {
      final age = DateTime.now().difference(file.lastModifiedSync());
      if (age > _copyKept) file.deleteSync();
    }
    if (version < 6 || version >= 27) return;
    if (file.existsSync()) file.deleteSync();
    db.execute('VACUUM INTO ?', [copy]);
  };
}
