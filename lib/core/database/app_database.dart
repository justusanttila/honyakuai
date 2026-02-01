import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import '../../services/app_logger.dart';
import 'tables/glossary_table.dart';
import 'tables/chapter_summary_table.dart';
import 'tables/book_metadata_table.dart';
import 'tables/books_table.dart';
import 'tables/chapters_table.dart';
import 'tables/batches_table.dart';
import 'tables/chapter_batch_junction_table.dart';
import 'daos/glossary_dao.dart';
import 'daos/chapter_dao.dart';
import 'daos/metadata_dao.dart';
import 'daos/books_dao.dart';
import 'daos/chapters_dao.dart';
import 'daos/batches_dao.dart';
import 'daos/chapter_batch_junction_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    GlossaryEntries,
    ChapterSummaries,
    BookMetadata,
    Books,
    Chapters,
    Batches,
    ChapterBatchJunction,
  ],
  daos: [
    GlossaryDao,
    ChapterDao,
    MetadataDao,
    BooksDao,
    ChaptersDao,
    BatchesDao,
    ChapterBatchJunctionDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  // Singleton instance
  static AppDatabase? _instance;

  // Factory constructor for singleton
  factory AppDatabase() {
    _instance ??= AppDatabase._internal();
    return _instance!;
  }

  AppDatabase._internal() : super(_openConnection());

  // Test-friendly constructor that allows injecting a direct DatabaseConnection (e.g., in-memory DB)
  AppDatabase.connect(super.connection) : super.connect();

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
          await _seedSystemHonorifics();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          // Migration to version 6: New normalized schema
          if (from < 6 && to >= 6) {
            await _migrateToNormalizedSchema(m);
          }

          // Migration to version 7: Drop legacy translated_chapters table
          if (from < 7 && to >= 7) {
            await _dropLegacyTranslatedChaptersTable();
          }
        },
      );

  /// Drop the legacy translated_chapters table if it exists
  Future<void> _dropLegacyTranslatedChaptersTable() async {
    AppLogger().i('Checking for legacy translated_chapters table');

    try {
      final tableExists = await customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='translated_chapters'",
      ).get();

      if (tableExists.isNotEmpty) {
        AppLogger().i('Dropping legacy translated_chapters table');
        await customUpdate('DROP TABLE translated_chapters');
        AppLogger().i('Legacy table dropped successfully');
      } else {
        AppLogger().i('No legacy translated_chapters table found');
      }
    } catch (e) {
      AppLogger().e('Error dropping legacy table: $e');
      // Don't rethrow - this is not critical
    }
  }

  /// Seed system honorifics into the database
  Future<void> _seedSystemHonorifics() async {
    final systemEntries = _buildSystemHonorificEntries();
    await glossaryDao.batchInsertEntries(systemEntries);
  }

  /// Build system honorific entries
  List<GlossaryEntriesCompanion> _buildSystemHonorificEntries() {
    final honorifics = {
      'ちゃん': 'chan',
      'さん': 'san',
      'さま': 'sama',
      'くん': 'kun',
      'し': 'shi',
      '先生': 'sensei',
      'お兄さん': 'onii-san',
      'お姉さん': 'onee-san',
      '兄ちゃん': 'onii-chan',
      '姉ちゃん': 'onee-chan',
      'お母さん': 'okaasan',
      'お父さん': 'otousan',
      'お爺さん': 'ojii-san',
      'お婆さん': 'obaa-san',
      '様': 'sama',
      '殿': 'dono',
      'どの': 'dono',
      '氏': 'shi',
    };

    return honorifics.entries
        .map((e) => GlossaryEntriesCompanion.insert(
              term: e.key,
              preferredEn: e.value,
              reading: const Value(null),
              pos: const Value('particle'),
              notes: const Value('System honorific; always preserved'),
              priority: const Value(100),
              aliases: [],
              lastSeenChapter: const Value(null),
              isSystem: const Value(true),
              updatedAt: DateTime.now(),
            ))
        .toList();
  }

  /// Migrate from old schema (TranslatedChapters) to new normalized schema (Books, Chapters, Batches)
  Future<void> _migrateToNormalizedSchema(Migrator m) async {
    AppLogger().i('Starting migration to normalized schema (version 6)');

    try {
      // Create new tables
      await m.createTable(books);
      await m.createTable(chapters);
      await m.createTable(batches);
      await m.createTable(chapterBatchJunction);

      AppLogger().i('New tables created successfully');

      // Check if old table exists
      final tableExists = await customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='translated_chapters'",
      ).get();

      if (tableExists.isEmpty) {
        AppLogger().i('No old data to migrate');
        return;
      }

      // Read all data from old table
      final oldData =
          await customSelect('SELECT * FROM translated_chapters').get();
      AppLogger().i('Found ${oldData.length} rows in old table');

      if (oldData.isEmpty) {
        AppLogger().i('No data to migrate, dropping old table');
        await customUpdate('DROP TABLE translated_chapters');
        return;
      }

      // Group data by bookId
      final bookDataMap = <String, List<QueryRow>>{};
      for (final row in oldData) {
        final bookId = row.data['book_id'] as String;
        bookDataMap.putIfAbsent(bookId, () => []).add(row);
      }

      AppLogger().i('Migrating data for ${bookDataMap.length} books');

      // Process each book
      for (final entry in bookDataMap.entries) {
        final bookId = entry.key;
        final bookRows = entry.value;

        try {
          // Create book entry
          await into(books).insert(BooksCompanion.insert(
            id: bookId,
            title:
                bookId, // Use bookId as title since we don't have a separate title field
            language: 'ja', // Default to Japanese
            author: const Value(null),
            epubPath: const Value(null),
            yamlPath: const Value(null),
            createdAt: DateTime.now(),
            lastAccessedAt: DateTime.now(),
          ));

          // Track chapter index duplicates
          final seenIndices = <int>{};
          int duplicateCount = 0;

          // Process each chapter
          for (final row in bookRows) {
            final chapterIndex = row.data['chapter_index'] as int;

            // Warn about duplicates (data loss scenario from original bug)
            if (seenIndices.contains(chapterIndex)) {
              duplicateCount++;
              AppLogger().w(
                  'Duplicate chapter_index=$chapterIndex found for bookId=$bookId. '
                  'This indicates data was overwritten in the old schema.');
              continue; // Skip duplicate, keep the first occurrence
            }
            seenIndices.add(chapterIndex);

            // Insert chapter
            final chapterId =
                await into(chapters).insert(ChaptersCompanion.insert(
              bookId: bookId,
              chapterIndex: chapterIndex,
              title: row.data['chapter_title'] as String,
              translatedTitle: row.data['translated_title'] as String? ?? '',
              htmlPrefix: row.data['html_prefix'] as String? ?? '',
              htmlSuffix: row.data['html_suffix'] as String? ?? '',
              sourceHref: row.data['source_href'] as String? ?? '',
              originalFilename: Value(row.data['original_filename'] as String?),
              imageRefs: row.data['image_refs'] as String? ?? '[]',
            ));

            // Insert batch (1:1 mapping initially)
            final batchId = await into(batches).insert(BatchesCompanion.insert(
              bookId: bookId,
              batchIndex:
                  chapterIndex, // Use chapter index as batch index for 1:1 mapping
              batchType: 'content',
              originalText: row.data['original_content'] as String,
              translatedText: row.data['translated_content'] as String? ?? '',
              isTranslated: Value(row.data['is_translated'] as int == 1),
              translatedAt: Value((row.data['translated_at'] as String?) != null
                  ? DateTime.parse(row.data['translated_at'] as String)
                  : null),
              isExported: Value((row.data['is_exported'] as int?) == 1),
            ));

            // Link chapter to batch
            await into(chapterBatchJunction)
                .insert(ChapterBatchJunctionCompanion.insert(
              chapterId: chapterId,
              batchId: batchId,
              sequenceOrder: 0, // Single chapter per batch
              partNumber: const Value(null), // Not split
            ));
          }

          if (duplicateCount > 0) {
            AppLogger().w(
                'Skipped $duplicateCount duplicate chapters for bookId=$bookId due to old schema bug');
          }

          AppLogger()
              .i('Migrated ${seenIndices.length} chapters for bookId=$bookId');
        } catch (e) {
          AppLogger().e('Error migrating book $bookId: $e');
          // Continue with other books
        }
      }

      // Verify data integrity
      final newBooksCount =
          await customSelect('SELECT COUNT(*) as count FROM books').getSingle();
      final newChaptersCount =
          await customSelect('SELECT COUNT(*) as count FROM chapters')
              .getSingle();
      final newBatchesCount =
          await customSelect('SELECT COUNT(*) as count FROM batches')
              .getSingle();
      final newJunctionsCount = await customSelect(
              'SELECT COUNT(*) as count FROM chapter_batch_junction')
          .getSingle();

      AppLogger().i('Migration complete:');
      AppLogger().i('  Books: ${newBooksCount.data['count']}');
      AppLogger().i('  Chapters: ${newChaptersCount.data['count']}');
      AppLogger().i('  Batches: ${newBatchesCount.data['count']}');
      AppLogger().i('  Junctions: ${newJunctionsCount.data['count']}');

      AppLogger().i('Migration to version 6 complete (legacy table will be dropped in version 7)');
    } catch (e) {
      AppLogger().e('Fatal error during schema migration: $e');
      rethrow;
    }
  }

  /// Clear all data from the database without deleting the file.
  /// This is safer than deleting the file as it ensures proper cleanup.
  Future<void> clearAllData() async {
    try {
      AppLogger().i('Clearing all data from database');
      
      // Delete all data from all tables
      await batch((batch) {
        batch.deleteAll(glossaryEntries);
        batch.deleteAll(chapterSummaries);
        batch.deleteAll(bookMetadata);
        batch.deleteAll(books);
        batch.deleteAll(chapters);
        batch.deleteAll(batches);
        batch.deleteAll(chapterBatchJunction);
      });
      
      AppLogger().i('All data cleared from database');
    } catch (e) {
      AppLogger().e('Failed to clear database data: $e');
      rethrow;
    }
  }

  /// Delete the on-disk sqlite database file used by the app.
  ///
  /// Note: This may fail if the database file is currently locked by the running app.
  /// In that case, the user should restart the app to complete the reset.
  static Future<void> deleteDatabaseFile() async {
    try {
      AppLogger().i('Attempting to delete database file...');
      
      final dbFolder = await getApplicationDocumentsDirectory();
      final file = File(p.join(dbFolder.path, 'app_database.sqlite'));
      
      if (await file.exists()) {
        AppLogger().i('Deleting database file: ${file.path}');
        await file.delete();
        AppLogger().i('Database file deleted successfully');
        
        // Reset the singleton instance so next access creates fresh database
        _instance = null;
      } else {
        AppLogger().i('Database file does not exist');
      }
      
      // Also delete any -wal and -shm files that might exist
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
      // Silently ignore errors in test environments where path_provider might not be available
      if (!e.toString().contains('MissingPluginException') &&
          !e.toString().contains('Binding has not yet been initialized')) {
        AppLogger().e('Failed to delete database file: $e');
        rethrow;
      }
    }
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'app_database.sqlite'));

    // Use background isolate in release/profile builds, main isolate in debug
    if (const bool.fromEnvironment('dart.vm.product')) {
      // Release/Profile: Use background isolate for performance
      return NativeDatabase.createInBackground(file);
    } else {
      // Debug: Use main isolate to avoid debugger noise
      return NativeDatabase(file);
    }
  });
}
