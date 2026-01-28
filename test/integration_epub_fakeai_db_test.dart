import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';

void main() {
  group('DB-backed EPUB translation with FakeAI', () {
    late AppDatabase db;
    late TranslationRepository repository;

    setUp(() {
      // Use in-memory NativeDatabase for tests
      db = AppDatabase.connect(DatabaseConnection.fromExecutor(NativeDatabase.memory()));
      repository = TranslationRepository(db: db);
    });

    tearDown(() async {
      await db.close();
    });

    test('translateBatch persists translated chapters and summaries', () async {
      final epubPath = '新妹魔王の契約者 III.epub';
      expect(File(epubPath).existsSync(), isTrue, reason: 'Test EPUB must exist at project root');

      final aiService = AIService(apiKey: '', provider: AIProvider.fakeai, model: 'fakeai-quality');

      final orchestrator = TranslationOrchestrator(
        aiService: aiService,
        translationRepository: repository,
        epubPipelineFactory: (book) => EpubPipelineRefactored(book: book),
      );

      final epubBook = await orchestrator.loadEpubBook(epubPath);
      final pipeline = EpubPipelineRefactored(book: epubBook);
      final batches = await pipeline.buildTranslationBatches();

      expect(batches, isNotEmpty);

      final firstBatch = batches.first;

      // Run translation which should save to DB via TranslationRepository
      final result = await orchestrator.translateBatch(epubBook, firstBatch, [], 'db-test-book', epubPath);

      expect(result.chapterResults.length, greaterThan(0));

      final translated = await repository.getTranslatedChaptersForBook('db-test-book');
      final summaries = await repository.getChapterSummaries('db-test-book');

      expect(translated.length, greaterThan(0), reason: 'Translated chapters should be persisted to DB');
      expect(summaries.length, greaterThan(0), reason: 'Chapter summaries should be persisted to DB');
    }, timeout: Timeout(Duration(minutes: 3)));
  });
}
