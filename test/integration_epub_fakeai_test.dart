import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:epubx/epubx.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';

void main() {
  group('End-to-end EPUB translation using FakeAI (DB-free)', () {
    test('loads EPUB, builds batches, and translates first batch with FakeAI',
        () async {
      final epubPath = '新妹魔王の契約者 III.epub';
      expect(File(epubPath).existsSync(), isTrue,
          reason: 'Test EPUB must exist at project root');

      final aiService = AIService(
          apiKey: '', provider: AIProvider.fakeai, model: 'fakeai-fast');

      final epubBytes = await File(epubPath).readAsBytes();
      final book = await EpubReader.readBook(epubBytes);

      final pipeline = EpubPipelineRefactored(book: book);
      final batches = await pipeline.buildTranslationBatches();
      expect(batches, isNotEmpty);

      final firstBatch = batches.first;

      final allChapters = await pipeline.extractChapters();
      final batchChapters =
          allChapters.where((c) => firstBatch.pageIds.contains(c.id)).toList();
      expect(batchChapters, isNotEmpty);

      // Create originalText by combining chapter contents (like the orchestrator does)
      final originalText = batchChapters.map((c) => c.htmlContent).join('\n\n');

      final response = await TranslationEngine.translateChapters(
        aiService: aiService,
        originalText: originalText,
        glossary: [],
        overallSummary: 'Test run: fakeai translation',
        priorChapterSummaries: [],
      );

      final results = TranslationEngine.parseResponse(response, glossary: []);
      expect(results, isNotEmpty);
      // FakeAI returns a default of 3 pages if the prompt does not specify page count.
      // Ensure we got at least one parsed result and each has required fields.
      for (final res in results) {
        expect(res.translatedHtml, isNotEmpty);
        expect(res.summary, isNotEmpty);
      }
    }, timeout: Timeout(Duration(minutes: 2)));

    test('fake AI translates metadata JSON correctly', () async {
      final aiService = AIService(apiKey: '', provider: AIProvider.fakeai);

      final translated = await TranslationEngine.translateMetadata(
        aiService: aiService,
        originalTitle: '原題',
        originalAuthor: '原作者',
        chapterTitles: ['第一章', '第二章'],
      );

      expect(translated['title']?.isNotEmpty, isTrue);
      expect(translated['author']?.isNotEmpty, isTrue);
      expect(translated['chapters'], isA<List<String>>());
      expect((translated['chapters'] as List).length, greaterThanOrEqualTo(2));
    });
  });
}
