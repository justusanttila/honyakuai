import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DB-backed EPUB translation with FakeAI (New Schema)', () {
    late AppDatabase db;
    late TranslationRepository repository;

    setUp(() async {
      // Use in-memory NativeDatabase for tests (isolated from main app)
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      repository = TranslationRepository(db: db);
    });

    tearDown(() async {
      await db.close();
    });

    test(
        'translateBatch persists to books, chapters, batches, and junctions tables',
        () async {
      final epubPath = '新妹魔王の契約者 III.epub';
      expect(File(epubPath).existsSync(), isTrue,
          reason: 'Test EPUB must exist at project root');

      final aiService = AIService(
          apiKey: '', provider: AIProvider.fakeai, model: 'fakeai-quality');

      final orchestrator = TranslationOrchestrator(
        aiService: aiService,
        translationRepository: repository,
        epubPipelineFactory: (book) => EpubPipelineRefactored(book: book),
      );

      final epubBook = await orchestrator.loadEpubBook(epubPath);
      final metadata = orchestrator.extractMetadata(epubBook);

      // Save book metadata
      await repository.saveBook(
        bookId: 'db-test-book',
        title: metadata['title']!,
        author: metadata['author'],
        language: 'ja',
      );

      final pipeline = EpubPipelineRefactored(book: epubBook);
      final allChapters = await pipeline.extractChapters();
      final frontMatter = await pipeline.extractFrontMatter();
      final allPages = [...frontMatter, ...allChapters];

      // Save chapters to database
      final chapterIdMap = await orchestrator.saveChaptersToDatabase(
        bookId: 'db-test-book',
        chapters: allPages,
        bookMetadata: metadata,
      );

      // Build batches
      final batches = await pipeline.buildTranslationBatches();
      expect(batches, isNotEmpty);

      // Save batches to database
      await orchestrator.saveBatchesToDatabase(
        bookId: 'db-test-book',
        batches: batches,
        chapterIdMap: chapterIdMap,
      );

      final firstBatch = batches.firstWhere(
        (batch) => batch.batchType == 'content',
        orElse: () => batches.first,
      );

      // Run translation which should save to batches table
      final result = await orchestrator.translateBatch(
        epubBook,
        firstBatch,
        [],
        'db-test-book',
        epubPath,
        null,
      );

      expect(result.chapterResults.length, greaterThan(0));

      // Verify data was persisted to new schema
      final book = await repository.getBook('db-test-book');
      expect(book, isNotNull,
          reason: 'Book should be persisted to books table');

      final chapters = await repository.getChaptersByBook('db-test-book');
      expect(chapters.length, greaterThan(0),
          reason: 'Chapters should be persisted to chapters table');

      final savedBatches = await repository.getBatchesForBook('db-test-book');
      expect(savedBatches.length, greaterThan(0),
          reason: 'Batches should be persisted to batches table');

      // Check that at least one batch is translated
      final translatedBatches =
          savedBatches.where((b) => b.isTranslated).toList();
      expect(translatedBatches.length, greaterThan(0),
          reason: 'At least one batch should be marked as translated');

      // Verify junctions exist
      if (chapters.isNotEmpty) {
        final firstChapterId = chapters.first.id;
        final junctions =
            await repository.getJunctionsForChapter(firstChapterId);
        expect(junctions.length, greaterThan(0),
            reason: 'Chapter-batch junctions should be created');
      }

      // Verify summaries still work
      final summaries = await repository.getChapterSummaries('db-test-book');
      expect(summaries.length, greaterThan(0),
          reason: 'Chapter summaries should be persisted to DB');
    }, timeout: Timeout(Duration(minutes: 3)));
  });
}
