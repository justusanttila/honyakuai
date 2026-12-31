part of 'app_database.dart';

Future<void> clearAllDataImpl(AppDatabase db) async {
  try {
    AppLogger().i('Clearing all data from database');

    await db.batch((batch) {
      batch.deleteAll(db.glossaryEntries);
      batch.deleteAll(db.books);
      batch.deleteAll(db.chapters);
      batch.deleteAll(db.paragraphs);
      batch.deleteAll(db.paragraphNotes);
      batch.deleteAll(db.bookmarks);
      batch.deleteAll(db.summaryLines);
      batch.deleteAll(db.translationEdits);
      batch.deleteAll(db.aiSessions);
      batch.deleteAll(db.wordReadingEntries);
      batch.deleteAll(db.commonReadings);
      batch.deleteAll(db.voiceReadings);
      batch.deleteAll(db.favoriteVoices);
      batch.deleteAll(db.copiedVoices);
      batch.deleteAll(db.projects);
    });

    AppLogger().i('All data cleared from database');
  } catch (e) {
    AppLogger().e('Failed to clear database data: $e');
    rethrow;
  }
}

Future<AppDatabase> resetDatabaseImpl() async {
  AppLogger().i('Resetting database: closing, deleting, recreating');

  await _closeExistingInstanceImpl();
  await _deleteDatabaseFilesImpl();

  final newDb = AppDatabase._internal();
  AppDatabase._instance = newDb;
  await newDb.customSelect('SELECT 1').get();

  AppLogger().i('Database reset complete with fresh instance');
  return newDb;
}

Future<void> deleteDatabaseFileImpl() async {
  await _closeExistingInstanceImpl();
  await _deleteDatabaseFilesImpl();
}

Future<void> _closeExistingInstanceImpl() async {
  if (AppDatabase._instance == null) return;

  try {
    AppLogger().i('Closing existing database connection');
    await AppDatabase._instance!.close();
    AppLogger().i('Database connection closed');
  } catch (e) {
    AppLogger().w('Error while closing database connection: $e');
  } finally {
    AppDatabase._instance = null;
  }
}

Future<void> _deleteDatabaseFilesImpl() async {
  try {
    AppLogger().i('Attempting to delete database file...');

    // The database lives in the support folder (see _openConnection).
    final dbFolder = await databaseFolder();
    final file = File(p.join(dbFolder.path, 'app_database.sqlite'));

    if (await file.exists()) {
      AppLogger().i('Deleting database file: ${file.path}');
      await file.delete();
      AppLogger().i('Database file deleted successfully');
    } else {
      AppLogger().i('Database file does not exist');
    }

    final walFile = File(p.join(dbFolder.path, 'app_database.sqlite-wal'));
    final shmFile = File(p.join(dbFolder.path, 'app_database.sqlite-shm'));
    if (await walFile.exists()) {
      await walFile.delete();
      AppLogger().i('WAL file deleted');
    }
    if (await shmFile.exists()) {
      await shmFile.delete();
      AppLogger().i('SHM file deleted');
    }

    AppLogger().i('Database file deletion completed');
  } catch (e) {
    if (!e.toString().contains('MissingPluginException') &&
        !e.toString().contains('Binding has not yet been initialized')) {
      AppLogger().e('Failed to delete database file: $e');
      rethrow;
    }
  }
}
