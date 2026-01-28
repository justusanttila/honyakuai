import 'package:epubx/epubx.dart';
import 'dart:io';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../services/translation_engine.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../../services/cost_estimator.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../data/repositories/translation_repository.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/models/translation_batch.dart';

/// Service responsible for coordinating the translation workflow
class TranslationOrchestrator {
  final AIService aiService;
  final TranslationRepository translationRepository;
  final EpubPipelineRefactored Function(EpubBook) epubPipelineFactory;

  TranslationOrchestrator({
    required this.aiService,
    required this.translationRepository,
    required this.epubPipelineFactory,
  });

  /// Load EPUB book from file path
  Future<EpubBook> loadEpubBook(String epubPath) async {
    final file = File(epubPath);
    final bytes = await file.readAsBytes();
    return await EpubReader.readBook(bytes);
  }

  /// Extract title and author from EPUB metadata
  Map<String, String> extractMetadata(EpubBook book) {
    final title = book.Title ?? 'Unknown Title';
    final author = book.Author ?? 'Unknown Author';
    return {'title': title, 'author': author};
  }

  /// Calculate actual cost by reading EPUB content
  Future<(double cost, int tokens)> calculateActualCost(
    String epubPath,
    List<int> selectedBatchIds,
    String model,
  ) async {
    final epubBook = await loadEpubBook(epubPath);
    final pipeline = epubPipelineFactory(epubBook);

    // Extract all chapters
    final allChapters = await pipeline.extractChapters();

    // Build translation batches
    final allBatches = await pipeline.batchBuilder.buildTranslationBatches(allPages: allChapters);

    // Filter to selected batches
    final selectedBatches = allBatches
        .where((batch) => selectedBatchIds.contains(batch.id))
        .toList();

    // Get chapters for selected batches
    final selectedChapters = <dynamic>[];
    for (final batch in selectedBatches) {
      final batchChapters = allChapters
          .where((chapter) => batch.pageIds.contains(chapter.id))
          .toList();
      selectedChapters.addAll(batchChapters);
    }

    // Calculate total content
    final totalContent = selectedChapters.map((c) => c.htmlContent).join('');
    final totalChars = totalContent.length;
    final chapterCount = selectedChapters.length;

    return CostEstimator.estimateCost(
      model: model,
      totalChars: totalChars,
      chapterCount: chapterCount,
    );
  }

  /// Translate a single batch with proper context
  Future<BatchTranslationResult> translateBatch(
    EpubBook epubBook,
    TranslationBatch batch,
    List<GlossaryEntry> glossary,
    String bookId,
    String epubPath,
  ) async {
    // Load chapter summaries from database
    final existingSummaries = await translationRepository.getChapterSummaries(bookId);

    // Generate overall summary
    final metadata = extractMetadata(epubBook);
    final overallSummary = _buildOverallSummary(metadata, existingSummaries);

    // Build prior chapter summaries list
    final priorChapterSummaries = existingSummaries.map((s) => s.summary).toList();

    // Get chapters for this batch
    final pipeline = epubPipelineFactory(epubBook);
    final allChapters = await pipeline.extractChapters();
    final batchChapters = allChapters
        .where((chapter) => batch.pageIds.contains(chapter.id))
        .fold<Map<String, TranslatableChapter>>({}, (map, chapter) => map..[chapter.id] = chapter)
        .values
        .toList();

    if (batchChapters.isEmpty) {
      throw Exception('No chapters found for batch ${batch.id}');
    }

    // Call translation engine
    final response = await TranslationEngine.translateChapters(
      aiService: aiService,
      chapters: batchChapters,
      glossary: glossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
    );

    // Parse the response
    final translationResults = TranslationEngine.parseResponse(response, glossary: glossary);

    // Map results back to batch chapters by id/order
    final chapterResults = <ChapterTranslationResult>[];
    for (int i = 0; i < batchChapters.length; i++) {
      final originalChapter = batchChapters[i];
      final translationResult = i < translationResults.length ? translationResults[i] : TranslationResult(
        translatedHtml: '',
        footnotes: const {},
        summary: '',
        glossaryEntries: const [],
        untranslatedSpans: const [],
      );

      // Estimate tokens and cost for this chapter
      final estimatedTokens = CostEstimator.estimateChapterTokens(originalChapter.htmlContent);
      final (estimatedCost, _) = aiService.provider == AIProvider.kobolcpp
          ? (0.0, estimatedTokens)
          : CostEstimator.estimateCost(
              model: 'claude-3-5-sonnet-20241022',
              totalChars: originalChapter.htmlContent.length,
              chapterCount: 1,
            );

      // Compute word count from translated content (strip HTML)
      final wordCount = _computeWordCount(translationResult.translatedHtml);

      // Derive absolute chapter index from chapter id
      final chapterIndex = _parseChapterIndex(originalChapter.id);

      // Save to database
      await translationRepository.saveTranslatedChapter(
        bookId: bookId,
        chapterIndex: chapterIndex,
        chapterTitle: originalChapter.title,
        originalContent: originalChapter.htmlContent,
        translatedContent: translationResult.translatedHtml,
        tokensUsed: estimatedTokens,
        costUsd: estimatedCost,
        aiModel: aiService.provider.name,
      );

      // Save chapter summary for future context
      await translationRepository.saveChapterSummary(
        bookId: bookId,
        chapterIndex: chapterIndex,
        chapterTitle: originalChapter.title,
        summary: translationResult.summary,
        wordCount: wordCount,
        estimatedTokens: estimatedTokens,
      );

      chapterResults.add(ChapterTranslationResult(
        chapterIndex: chapterIndex,
        title: originalChapter.title,
        tokensUsed: estimatedTokens,
        cost: estimatedCost,
      ));
    }

    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: chapterResults,
      totalTokens: chapterResults.fold(0, (sum, r) => sum + r.tokensUsed),
      totalCost: chapterResults.fold(0.0, (sum, r) => sum + r.cost),
    );
  }

  String _buildOverallSummary(Map<String, String> metadata, List<dynamic> existingSummaries) {
    final title = metadata['title']!;
    final author = metadata['author']!;

    if (existingSummaries.isEmpty) {
      return 'Novel: $title by $author. Chapter content for translation.';
    }

    final summaryTexts = existingSummaries.map((s) => s.summary).join(' ');
    return 'Novel: $title by $author. Previous chapters summary: $summaryTexts. Current chapter content for translation.';
  }

  /// Compute word count from HTML content by stripping tags
  int _computeWordCount(String htmlContent) {
    // Strip HTML tags
    final text = htmlContent.replaceAll(RegExp(r'<[^>]*>'), '');
    // Split by whitespace and count non-empty words
    return text.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).length;
  }

  /// Parse chapter index from chapter id (e.g., "chapter-1" -> 1)
  int _parseChapterIndex(String chapterId) {
    final match = RegExp(r'(\d+)$').firstMatch(chapterId);
    return match != null ? int.parse(match.group(1)!) : 0;
  }
}

/// Result of translating a single batch
class BatchTranslationResult {
  final int batchId;
  final List<ChapterTranslationResult> chapterResults;
  final int totalTokens;
  final double totalCost;

  BatchTranslationResult({
    required this.batchId,
    required this.chapterResults,
    required this.totalTokens,
    required this.totalCost,
  });
}

/// Result of translating a single chapter
class ChapterTranslationResult {
  final int chapterIndex;
  final String title;
  final int tokensUsed;
  final double cost;

  ChapterTranslationResult({
    required this.chapterIndex,
    required this.title,
    required this.tokensUsed,
    required this.cost,
  });
}