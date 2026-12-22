part of 'app_database.dart';

MigrationStrategy buildAppDatabaseMigration(AppDatabase db) {
  return MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await seedSystemHonorificsImpl(db);
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 6 && to >= 6) {
        await migrateToNormalizedSchemaImpl(db, m);
      }

      if (from < 7 && to >= 7) {
        await dropLegacyTranslatedChaptersTableImpl(db);
      }

      if (from < 8 && to >= 8) {
        await m.addColumn(db.batches, db.batches.summary);
        await m.addColumn(db.batches, db.batches.chapterTitles);
      }

      if (from < 9 && to >= 9) {
        await dropChapterSummariesTableImpl(db);
      }

      if (from < 10 && to >= 10) {
        await cleanupDuplicateBatchesImpl(db);
      }

      if (from < 11 && to >= 11) {
        await m.addColumn(db.chapters, db.chapters.translatedHtml);
      }

      if (from < 12 && to >= 12) {
        try {
          await db.customStatement(
            'ALTER TABLE glossary_entries DROP COLUMN reading',
          );
        } catch (_) {
          // Ignore if already dropped.
        }
        try {
          await db.customStatement('ALTER TABLE glossary_entries DROP COLUMN pos');
        } catch (_) {
          // Ignore if already dropped.
        }
        await db.customStatement(
          "UPDATE glossary_entries SET notes = NULL WHERE notes = 'System honorific; always preserved'",
        );
      }

      if (from < 13 && to >= 13) {
        await db.customStatement(
          "DELETE FROM glossary_entries WHERE is_system = 1 AND term IN ('お母さん', 'お父さん')",
        );
      }

      if (from < 14 && to >= 14) {
        await addMissingSystemHonorificsImpl(db, {
          '兄さん': 'nii-san',
          '姉さん': 'nee-san',
          'にいさん': 'nii-san',
          'ねえさん': 'nee-san',
          'にいにい': 'nii-nii',
        });
      }

      if (from < 15 && to >= 15) {
        await dropLegacyBookMetadataTableImpl(db);
      }

      if (from < 16 && to >= 16) {
        await m.addColumn(db.batches, db.batches.sourceMarkdown);
        await m.addColumn(db.batches, db.batches.translatedMarkdown);
        await m.addColumn(db.batches, db.batches.reviewStatus);
        await m.addColumn(db.batches, db.batches.issues);
        await m.addColumn(db.batches, db.batches.revision);
        await m.createTable(db.aiSessions);
        // Batches translated before review existed have no Markdown; they
        // show as translated but unreviewed.
        await db.customStatement(
          "UPDATE batches SET review_status = 'legacy' WHERE is_translated = 1",
        );
      }

      if (from < 17 && to >= 17) {
        await m.createTable(db.projects);
        await m.addColumn(db.books, db.books.projectId);
        await m.addColumn(db.books, db.books.inputStyle);
        await m.addColumn(db.glossaryEntries, db.glossaryEntries.projectId);
        // Everything from before projects existed becomes one project, so
        // the books keep the glossary they were translated with.
        final id = await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            name: ProjectsDao.firstProjectName,
            createdAt: DateTime.now(),
          ),
        );
        await db.customStatement('UPDATE books SET project_id = ?', [id]);
        await db.customStatement(
          'UPDATE glossary_entries SET project_id = ? WHERE is_system = 0',
          [id],
        );
      }

      if (from < 18 && to >= 18) {
        for (final column in [
          db.books.synopsis,
          db.books.tags,
          db.books.translatedSynopsis,
          db.books.translatedTags,
          db.books.totalChapters,
          db.books.storyStatus,
          db.books.coverUrl,
          db.books.detailsUpdatedAt,
        ]) {
          await m.addColumn(db.books, column);
        }
      }

      if (from < 19 && to >= 19) {
        await m.addColumn(db.books, db.books.imagesStoredAt);
        await m.createTable(db.bookImages);
      }

      if (from < 20 && to >= 20) {
        // Ids across devices for sync. A table an earlier step made from
        // today's definition has the column already.
        for (final (table, column) in <(TableInfo, GeneratedColumn)>[
          (db.projects, db.projects.uid),
          (db.glossaryEntries, db.glossaryEntries.uid),
          (db.chapters, db.chapters.uid),
          (db.batches, db.batches.uid),
          (db.chapterBatchJunction, db.chapterBatchJunction.uid),
          (db.bookImages, db.bookImages.uid),
        ]) {
          final columns = await db
              .customSelect('PRAGMA table_info(${table.actualTableName})')
              .get();
          // No columns: a table this database never had.
          if (columns.isNotEmpty &&
              !columns.any((c) => c.read<String>('name') == 'uid')) {
            await m.addColumn(table, column);
          }
        }
        await db.customStatement(
          "UPDATE glossary_entries SET uid = 'honorific-' || term "
          'WHERE is_system = 1',
        );
      }
      if (from < 21 && to >= 21) {
        // Web novels' pages on their sites. Filled at import; books from
        // before fill them when their book page opens.
        for (final (table, column) in <(TableInfo, GeneratedColumn)>[
          (db.books, db.books.sourceUrl),
          (db.chapters, db.chapters.sourceUrl),
        ]) {
          final columns = await db
              .customSelect('PRAGMA table_info(${table.actualTableName})')
              .get();
          if (columns.isNotEmpty &&
              !columns.any((c) => c.read<String>('name') == 'source_url')) {
            await m.addColumn(table, column);
          }
        }
      }
      if (from < 22 && to >= 22) {
        // Book covers. EPUBs look theirs up when their book page opens.
        final columns = await db.customSelect('PRAGMA table_info(books)').get();
        if (columns.isNotEmpty &&
            !columns.any((c) => c.read<String>('name') == 'cover_picture')) {
          await m.addColumn(db.books, db.books.coverPicture);
        }
      }

      if (from < 23 && to >= 23) {
        // Web novels' start and latest chapter dates; filled when their
        // details are next looked up.
        final columns = await db.customSelect('PRAGMA table_info(books)').get();
        for (final column in [
          db.books.storyStartedAt,
          db.books.latestChapterAt,
        ]) {
          if (columns.isNotEmpty &&
              !columns.any((c) => c.read<String>('name') == column.name)) {
            await m.addColumn(db.books, column);
          }
        }
      }
      if (from < 24 && to >= 24) {
        // Sync for big libraries: a cover every device can show, the
        // reading place across devices, and whether the book is here.
        final columns = await db.customSelect('PRAGMA table_info(books)').get();
        for (final column in [
          db.books.coverSha256,
          db.books.readingPlace,
          db.books.downloadState,
        ]) {
          if (columns.isNotEmpty &&
              !columns.any((c) => c.read<String>('name') == column.name)) {
            await m.addColumn(db.books, column);
          }
        }
      }

      if (from < 25 && to >= 25) {
        // Books read as they are, without translating, and shelves.
        final columns = await db.customSelect('PRAGMA table_info(books)').get();
        if (columns.isNotEmpty &&
            !columns.any((c) => c.read<String>('name') == 'read_as_is')) {
          await m.addColumn(db.books, db.books.readAsIs);
        }
        for (final table in <TableInfo>[db.shelves, db.shelfSeries]) {
          final exists = await db
              .customSelect(
                "SELECT name FROM sqlite_master WHERE type='table' "
                'AND name = ?',
                variables: [Variable.withString(table.actualTableName)],
              )
              .get();
          if (exists.isEmpty) await m.createTable(table);
        }
      }

      if (from < 26 && to >= 26) {
        await addSiblingHonorificsImpl(db);
      }
    },
  );
}

Future<void> dropLegacyBookMetadataTableImpl(AppDatabase db) async {
  AppLogger().i('Checking for legacy book_metadata table');

  try {
    final tableExists = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='book_metadata'",
    ).get();

    if (tableExists.isNotEmpty) {
      AppLogger().i('Dropping legacy book_metadata table');
      await db.customUpdate('DROP TABLE book_metadata');
      AppLogger().i('Legacy book_metadata table dropped successfully');
    } else {
      AppLogger().i('No legacy book_metadata table found');
    }
  } catch (e) {
    AppLogger().e('Error dropping legacy book_metadata table: $e');
  }
}

Future<void> dropLegacyTranslatedChaptersTableImpl(AppDatabase db) async {
  AppLogger().i('Checking for legacy translated_chapters table');

  try {
    final tableExists = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='translated_chapters'",
    ).get();

    if (tableExists.isNotEmpty) {
      AppLogger().i('Dropping legacy translated_chapters table');
      await db.customUpdate('DROP TABLE translated_chapters');
      AppLogger().i('Legacy table dropped successfully');
    } else {
      AppLogger().i('No legacy translated_chapters table found');
    }
  } catch (e) {
    AppLogger().e('Error dropping legacy table: $e');
  }
}

Future<void> dropChapterSummariesTableImpl(AppDatabase db) async {
  AppLogger().i('Checking for chapter_summaries table');

  try {
    final tableExists = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='chapter_summaries'",
    ).get();

    if (tableExists.isNotEmpty) {
      AppLogger().i('Dropping chapter_summaries table');
      await db.customUpdate('DROP TABLE chapter_summaries');
      AppLogger().i('Chapter summaries table dropped successfully');
    } else {
      AppLogger().i('No chapter_summaries table found');
    }
  } catch (e) {
    AppLogger().e('Error dropping chapter_summaries table: $e');
  }
}

Future<void> cleanupDuplicateBatchesImpl(AppDatabase db) async {
  AppLogger().i('Cleaning up duplicate batches and junctions');

  try {
    final duplicateJunctions = await db.customSelect('''
        SELECT chapter_id, batch_id, part_number, COUNT(*) as count, GROUP_CONCAT(id) as ids
        FROM chapter_batch_junction
        GROUP BY chapter_id, batch_id, part_number
        HAVING COUNT(*) > 1
      ''').get();

    if (duplicateJunctions.isNotEmpty) {
      AppLogger().i('Found ${duplicateJunctions.length} sets of duplicate junction entries');

      for (final duplicate in duplicateJunctions) {
        final chapterId = duplicate.data['chapter_id'] as int;
        final batchId = duplicate.data['batch_id'] as int;
        final partNumber = duplicate.data['part_number'];
        final ids = (duplicate.data['ids'] as String).split(',');
        final count = duplicate.data['count'] as int;

        AppLogger().i(
          'Cleaning up $count duplicate junctions for chapter $chapterId, batch $batchId, part $partNumber',
        );

        final idsToDelete = ids.sublist(1);

        for (final idToDelete in idsToDelete) {
          await db.customUpdate(
            'DELETE FROM chapter_batch_junction WHERE id = ?',
            variables: [Variable(int.parse(idToDelete))],
          );
        }
      }
    }

    final duplicates = await db.customSelect('''
        SELECT book_id, batch_index, COUNT(*) as count, GROUP_CONCAT(id) as ids
        FROM batches
        GROUP BY book_id, batch_index
        HAVING COUNT(*) > 1
      ''').get();

    if (duplicates.isEmpty) {
      AppLogger().i('No duplicate batches found');
      return;
    }

    AppLogger().i('Found ${duplicates.length} sets of duplicate batches');

    for (final duplicate in duplicates) {
      final bookId = duplicate.data['book_id'] as String;
      final batchIndex = duplicate.data['batch_index'] as int;
      final ids = (duplicate.data['ids'] as String).split(',');
      final count = duplicate.data['count'] as int;

      AppLogger().i(
        'Cleaning up $count duplicate batches for book $bookId, batch index $batchIndex',
      );

      final idsToDelete = ids.sublist(1);

      for (final idToDelete in idsToDelete) {
        await db.customUpdate(
          'DELETE FROM chapter_batch_junction WHERE batch_id = ?',
          variables: [Variable(int.parse(idToDelete))],
        );

        await db.customUpdate(
          'DELETE FROM batches WHERE id = ?',
          variables: [Variable(int.parse(idToDelete))],
        );
      }
    }

    AppLogger().i('Duplicate cleanup completed');
  } catch (e) {
    AppLogger().e('Error cleaning up duplicates: $e');
  }
}

Future<void> migrateToNormalizedSchemaImpl(AppDatabase db, Migrator m) async {
  AppLogger().i('Starting migration to normalized schema (version 6)');

  try {
    await m.createTable(db.books);
    await m.createTable(db.chapters);
    await m.createTable(db.batches);
    await m.createTable(db.chapterBatchJunction);

    AppLogger().i('New tables created successfully');

    final tableExists = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='translated_chapters'",
    ).get();

    if (tableExists.isEmpty) {
      AppLogger().i('No old data to migrate');
      return;
    }

    final oldData = await db.customSelect('SELECT * FROM translated_chapters').get();
    AppLogger().i('Found ${oldData.length} rows in old table');

    if (oldData.isEmpty) {
      AppLogger().i('No data to migrate, dropping old table');
      await db.customUpdate('DROP TABLE translated_chapters');
      return;
    }

    final bookDataMap = <String, List<QueryRow>>{};
    for (final row in oldData) {
      final bookId = row.data['book_id'] as String;
      bookDataMap.putIfAbsent(bookId, () => []).add(row);
    }

    AppLogger().i('Migrating data for ${bookDataMap.length} books');

    for (final entry in bookDataMap.entries) {
      final bookId = entry.key;
      final bookRows = entry.value;

      try {
        await db.into(db.books).insert(
              BooksCompanion.insert(
                id: bookId,
                title: bookId,
                language: 'ja',
                author: const Value(null),
                epubPath: const Value(null),
                yamlPath: const Value(null),
                createdAt: DateTime.now(),
                lastAccessedAt: DateTime.now(),
              ),
            );

        final seenIndices = <int>{};
        var duplicateCount = 0;

        for (final row in bookRows) {
          final chapterIndex = row.data['chapter_index'] as int;

          if (seenIndices.contains(chapterIndex)) {
            duplicateCount++;
            AppLogger().w(
              'Duplicate chapter_index=$chapterIndex found for bookId=$bookId. This indicates data was overwritten in the old schema.',
            );
            continue;
          }
          seenIndices.add(chapterIndex);

          final chapterId = await db.into(db.chapters).insert(
                ChaptersCompanion.insert(
                  bookId: bookId,
                  chapterIndex: chapterIndex,
                  title: row.data['chapter_title'] as String,
                  translatedTitle: row.data['translated_title'] as String? ?? '',
                  htmlPrefix: row.data['html_prefix'] as String? ?? '',
                  htmlSuffix: row.data['html_suffix'] as String? ?? '',
                  sourceHref: row.data['source_href'] as String? ?? '',
                  originalFilename: Value(row.data['original_filename'] as String?),
                  imageRefs: row.data['image_refs'] as String? ?? '[]',
                ),
              );

          final batchId = await db.into(db.batches).insert(
                BatchesCompanion.insert(
                  bookId: bookId,
                  batchIndex: chapterIndex,
                  batchType: 'content',
                  originalText: row.data['original_content'] as String,
                  translatedText: row.data['translated_content'] as String? ?? '',
                  isTranslated: Value(row.data['is_translated'] as int == 1),
                  translatedAt: Value(
                    (row.data['translated_at'] as String?) != null
                        ? DateTime.parse(row.data['translated_at'] as String)
                        : null,
                  ),
                  isExported: Value((row.data['is_exported'] as int?) == 1),
                ),
              );

          await db.into(db.chapterBatchJunction).insert(
                ChapterBatchJunctionCompanion.insert(
                  chapterId: chapterId,
                  batchId: batchId,
                  sequenceOrder: 0,
                  partNumber: const Value(null),
                ),
              );
        }

        if (duplicateCount > 0) {
          AppLogger().w(
            'Skipped $duplicateCount duplicate chapters for bookId=$bookId due to old schema bug',
          );
        }

        AppLogger().i('Migrated ${seenIndices.length} chapters for bookId=$bookId');
      } catch (e) {
        AppLogger().e('Error migrating book $bookId: $e');
      }
    }

    final newBooksCount =
        await db.customSelect('SELECT COUNT(*) as count FROM books').getSingle();
    final newChaptersCount =
        await db.customSelect('SELECT COUNT(*) as count FROM chapters').getSingle();
    final newBatchesCount =
        await db.customSelect('SELECT COUNT(*) as count FROM batches').getSingle();
    final newJunctionsCount = await db
        .customSelect('SELECT COUNT(*) as count FROM chapter_batch_junction')
        .getSingle();

    AppLogger().i('Migration complete:');
    AppLogger().i('  Books: ${newBooksCount.data['count']}');
    AppLogger().i('  Chapters: ${newChaptersCount.data['count']}');
    AppLogger().i('  Batches: ${newBatchesCount.data['count']}');
    AppLogger().i('  Junctions: ${newJunctionsCount.data['count']}');

    AppLogger().i(
      'Migration to version 6 complete (legacy table will be dropped in version 7)',
    );
  } catch (e) {
    AppLogger().e('Fatal error during schema migration: $e');
    rethrow;
  }
}
