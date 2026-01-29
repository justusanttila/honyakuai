import 'package:epubx/epubx.dart';
import 'dart:io';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../services/translation_engine.dart';
import '../services/html_processor.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../../services/cost_estimator.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../data/repositories/translation_repository.dart';
import '../../data/models/translation_batch.dart';
import '../../data/models/translatable_chapter.dart';
import '../../../../services/app_logger.dart';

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

  /// Save chapters to database on initial load
  Future<Map<int, int>> saveChaptersToDatabase({
    required String bookId,
    required List<dynamic> chapters,
    required Map<String, String> bookMetadata,
  }) async {
    AppLogger().i('Saving ${chapters.length} chapters to database for book: ${bookMetadata['title']}');
    
    // Check if book already exists
    final existingBook = await translationRepository.getBook(bookId);
    if (existingBook != null) {
      // Book already exists, just return existing chapter mapping
      final existingChapters = await translationRepository.getChaptersByBook(bookId);
      final chapterIdMap = {
        for (final chapter in existingChapters)
          chapter.chapterIndex: chapter.id
      };
      AppLogger().i('Book $bookId already exists, returning existing chapter mapping');
      return chapterIdMap;
    }
    
    // First, save book metadata
    await translationRepository.saveBook(
      bookId: bookId,
      title: bookMetadata['title']!,
      author: bookMetadata['author'],
      language: 'ja', // Default to Japanese for now
      epubPath: null, // Will be set by caller if needed
      yamlPath: null,
    );
    
    // Map of chapterIndex -> chapterId
    final chapterIdMap = <int, int>{};
    
    for (int i = 0; i < chapters.length; i++) {
      final chapter = chapters[i];

      // Extract properties from TranslatableChapter
      final imageRefs = (chapter as TranslatableChapter).imageRefs;
      final htmlPrefix = chapter.htmlPrefix;
      final htmlSuffix = chapter.htmlSuffix;
      final sourceHref = chapter.sourceHref;
      final originalFilename = chapter.originalFilename ?? '';
      final title = chapter.title;

      // Save chapter metadata and get the chapter ID
      final chapterId = await translationRepository.saveChapter(
        bookId: bookId,
        chapterIndex: i,
        title: title,
        translatedTitle: '',
        htmlPrefix: htmlPrefix,
        htmlSuffix: htmlSuffix,
        sourceHref: sourceHref,
        originalFilename: originalFilename,
        imageRefs: imageRefs,
      );
      
      chapterIdMap[i] = chapterId;
    }
    
    AppLogger().i('Successfully saved ${chapters.length} chapters to database');
    return chapterIdMap;
  }

  /// Save batches to database after building them
  Future<void> saveBatchesToDatabase({
    required String bookId,
    required List<TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) async {
    AppLogger().i('Saving ${batches.length} batches to database for book: $bookId');
    
    // Check if batches already exist for this book
    final existingBatches = await translationRepository.getBatchesForBook(bookId);
    if (existingBatches.isNotEmpty) {
      AppLogger().i('Batches for book $bookId already exist, skipping batch save');
      return;
    }
    
    for (int batchIdx = 0; batchIdx < batches.length; batchIdx++) {
      final batch = batches[batchIdx];
      
      // Combine all chapter contents in the batch into originalText
      final originalText = batch.chapters.map((c) => c.htmlContent).join('\n\n');
      
      // Save batch and get the batch ID
      final batchId = await translationRepository.saveBatch(
        bookId: bookId,
        batchIndex: batchIdx,
        batchType: 'content', // Could be 'metadata' or 'content' based on batch type
        originalText: originalText,
        translatedText: '',
        isTranslated: false,
      );
      
      // Link each chapter in the batch to the batch
      for (int seqIdx = 0; seqIdx < batch.chapters.length; seqIdx++) {
        final chapterInBatch = batch.chapters[seqIdx];
        
        // Parse chapter index and part number from chapter ID
        final (chapterIndex, partNumber) = _parseChapterPart(chapterInBatch.id);
        
        // Get the chapter ID from our map
        final chapterId = chapterIdMap[chapterIndex];
        if (chapterId == null) {
          AppLogger().w('Could not find chapter ID for chapter index $chapterIndex');
          continue;
        }
        
        // Link chapter to batch
        await translationRepository.linkChapterToBatch(
          chapterId,
          batchId,
          seqIdx, // sequence order within the batch
          partNumber,
        );
      }
    }
    
    AppLogger().i('Successfully saved ${batches.length} batches to database');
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
    final allBatches = await pipeline.batchBuilder
        .buildTranslationBatches(allPages: allChapters);

    // Filter to selected batches
    final selectedBatches = allBatches
        .where((batch) => selectedBatchIds.contains(batch.id))
        .toList();

    // Get chapters for selected batches
    final selectedChapters =
        selectedBatches.expand((batch) => batch.chapters).toList();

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
    final existingSummaries =
        await translationRepository.getChapterSummaries(bookId);

    // Generate overall summary
    final metadata = extractMetadata(epubBook);
    final overallSummary = _buildOverallSummary(metadata, existingSummaries);

    // Build prior chapter summaries list
    final priorChapterSummaries =
        existingSummaries.map((s) => s.summary).toList();

    // Get chapters for this batch
    final batchChapters = batch.chapters;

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
    final translationResults =
        TranslationEngine.parseResponse(response, glossary: glossary);

    // Combine all translated chapter results for the batch
    final translatedTextParts = <String>[];
    final chapterResults = <ChapterTranslationResult>[];
    
    for (int i = 0; i < batchChapters.length; i++) {
      final originalChapter = batchChapters[i];
      final translationResult = i < translationResults.length
          ? translationResults[i]
          : TranslationResult(
              translatedHtml: '',
              footnotes: const {},
              summary: '',
              glossaryEntries: const [],
              untranslatedSpans: const [],
            );

      // Translate chapter title
      final translatedTitle = await TranslationEngine.translateChapterTitle(
        aiService: aiService,
        originalTitle: originalChapter.title,
      );

      // Parse chapter index and part number
      final (chapterIndex, partNumber) = _parseChapterPart(originalChapter.id);

      // Get stored chapter metadata to retrieve htmlPrefix/htmlSuffix
      final storedChapter = await translationRepository.getChapterByBookAndIndex(
          bookId, chapterIndex);

      // Merge translated body with htmlPrefix/htmlSuffix and inject translated title
      final mergedHtml = storedChapter != null
          ? HtmlProcessor.mergeTranslatedHtml(
              htmlPrefix: storedChapter.htmlPrefix,
              htmlSuffix: storedChapter.htmlSuffix,
              translatedBody: translationResult.translatedHtml,
              bookTitle: metadata['title']!,
              translatedChapterTitle: translatedTitle,
              pageType: 'chapter',
            )
          : translationResult.translatedHtml;

      // Add to combined translated text for the batch
      translatedTextParts.add(mergedHtml);

      // Update chapter's translated title
      if (storedChapter != null) {
        await translationRepository.updateChapterTranslatedTitle(
            storedChapter.id, translatedTitle);
      }

      // Compute word count from translated content (strip HTML)
      final wordCount = _computeWordCount(translationResult.translatedHtml);

      // Save chapter summary for future context
      await translationRepository.saveChapterSummary(
        bookId: bookId,
        chapterIndex: chapterIndex,
        chapterTitle: originalChapter.title,
        summary: translationResult.summary,
        wordCount: wordCount,
        estimatedTokens: 0,
      );

      chapterResults.add(ChapterTranslationResult(
        chapterIndex: chapterIndex,
        title: originalChapter.title,
      ));
    }

    // Combine all translated texts and save to batch
    final combinedTranslatedText = translatedTextParts.join('\n\n');
    
    // Get the batch from database by bookId and batch.id (which is the batchIndex)
    final dbBatch = await translationRepository.getBatchByBookAndIndex(bookId, batch.id);
    if (dbBatch != null) {
      await translationRepository.saveTranslatedBatch(dbBatch.id, combinedTranslatedText);
    } else {
      AppLogger().w('Could not find batch in database: bookId=$bookId, batchIndex=${batch.id}');
    }

    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: chapterResults,
    );
  }

  String _buildOverallSummary(
      Map<String, String> metadata, List<dynamic> existingSummaries) {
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

  /// Parse chapter index and part number from chapter id
  /// Examples:
  /// - "chapter-1" -> (1, null)
  /// - "chapter-5_part_2" -> (5, 2)
  (int, int?) _parseChapterPart(String chapterId) {
    // Check if it's a part
    final partMatch = RegExp(r'chapter-(\d+)_part_(\d+)').firstMatch(chapterId);
    if (partMatch != null) {
      final chapterIndex = int.parse(partMatch.group(1)!);
      final partNumber = int.parse(partMatch.group(2)!);
      return (chapterIndex, partNumber);
    }

    // Regular chapter (no parts)
    final match = RegExp(r'chapter-(\d+)').firstMatch(chapterId);
    if (match != null) {
      return (int.parse(match.group(1)!), null);
    }

    // Fallback
    return (0, null);
  }
}

/// Result of translating a single batch
class BatchTranslationResult {
  final int batchId;
  final List<ChapterTranslationResult> chapterResults;

  BatchTranslationResult({
    required this.batchId,
    required this.chapterResults,
  });
}

/// Result of translating a single chapter
class ChapterTranslationResult {
  final int chapterIndex;
  final String title;

  ChapterTranslationResult({
    required this.chapterIndex,
    required this.title,
  });
}
