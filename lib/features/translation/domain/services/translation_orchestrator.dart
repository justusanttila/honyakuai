import 'package:epubx/epubx.dart';
import 'dart:io';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../services/translation_engine.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../../services/cost_estimator.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../data/repositories/translation_repository.dart';
import '../../data/models/translation_batch.dart';
import '../../data/models/translatable_chapter.dart';
import '../../../../services/app_logger.dart';
import '../../../../core/database/app_database.dart' as db;
import 'constants.dart';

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

    // First, save book metadata (upsert is safe)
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

      // Parse the actual chapter index from the chapter ID
      final (chapterIndex, _) = _parseChapterPart(chapter.id);
      final effectiveChapterIndex = chapterIndex ?? 0;

      // Save chapter metadata and get the chapter ID
      final chapterId = await translationRepository.saveChapter(
        bookId: bookId,
        chapterIndex: effectiveChapterIndex,
        title: title,
        translatedTitle: '',
        originalContent: chapter.htmlContent,
        htmlPrefix: htmlPrefix,
        htmlSuffix: htmlSuffix,
        sourceHref: sourceHref,
        originalFilename: originalFilename,
        imageRefs: imageRefs,
      );

      chapterIdMap[effectiveChapterIndex] = chapterId;
    }

    return chapterIdMap;
  }

  /// Save batches to database after building them
  Future<void> saveBatchesToDatabase({
    required String bookId,
    required List<TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) async {

    // Check if batches already exist for this book
    final existingBatches =
        await translationRepository.getBatchesForBook(bookId);
    if (existingBatches.isNotEmpty) {
      return;
    }

    for (int batchIdx = 0; batchIdx < batches.length; batchIdx++) {
      final batch = batches[batchIdx];

      // Combine all chapter contents in the batch into originalText.
      // Use PAGE_SEPARATOR as the boundary marker so pages can be reliably
      // split back out after translation (plain \n\n also appears inside HTML).
      final originalText =
          batch.chapters.map((c) => c.htmlContent).join(batchPageSeparator);

      // Save batch and get the batch ID
      final batchId = await translationRepository.saveBatch(
        bookId: bookId,
        batchIndex: batchIdx,
        batchType:
            batch.batchType, // Use batch.batchType instead of hardcoded 'content'
        originalText: originalText,
        translatedText: '',
        isTranslated: false,
      );

      // Link each chapter in the batch to the batch
      for (int seqIdx = 0; seqIdx < batch.chapters.length; seqIdx++) {
        final chapterInBatch = batch.chapters[seqIdx];

        // Parse chapter index and part number from chapter ID
        final (chapterIndex, partNumber) = _parseChapterPart(chapterInBatch.id);
        if (chapterIndex == null) continue;

        // Get the chapter ID from our map
        final chapterId = chapterIdMap[chapterIndex];
        if (chapterId == null) {
          AppLogger()
              .w('Could not find chapter ID for chapter index $chapterIndex');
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

  /// Translate metadata batch (book title, author, and all chapter titles)
  Future<void> translateMetadataBatch(
    TranslationBatch batch,
    String bookId,
    Map<String, String> bookMetadata,
    CancelToken? cancelToken,
    {double temperature = 0.3}) async {
    AppLogger().i('Translating metadata batch for book $bookId');

    // Use provided metadata (already persisted to DB at parse time)
    final originalTitle = bookMetadata['title'] ?? 'Unknown Title';
    final originalAuthor = bookMetadata['author'] ?? 'Unknown Author';

    // Load chapter titles from database (source of truth after initial parse)
    final dbChapters = await translationRepository.getChaptersByBook(bookId);
    final chapterTitles = dbChapters
        .where((ch) => ch.chapterIndex >= 0)
        .map((ch) => ch.title)
        .toList();

    // Translate metadata and chapter titles
    final translatedMetadata = await TranslationEngine.translateMetadata(
      aiService: aiService,
      originalTitle: originalTitle,
      originalAuthor: originalAuthor,
      chapterTitles: chapterTitles,
      temperature: temperature,
    );

    // Save translated book metadata to database
    await translationRepository.updateTranslatedMetadata(
      bookId,
      translatedMetadata['title']!,
      translatedMetadata['author']!,
    );

    // Save translated chapter titles to database
    final translatedChapters = translatedMetadata['chapters'] as List<String>;
    for (int i = 0; i < chapterTitles.length && i < translatedChapters.length; i++) {
      // Find the chapter by title to get its ID
      final chapters = await translationRepository.getChaptersByBook(bookId);
      final chapter = chapters.firstWhere(
        (ch) => ch.title == chapterTitles[i],
        orElse: () => throw Exception('Chapter not found: ${chapterTitles[i]}'),
      );
      
      // Update the translated title
      await translationRepository.updateChapterTranslatedTitle(
        chapter.id,
        translatedChapters[i],
      );
    }

    // Mark metadata batch as translated
    final dbBatch = await translationRepository.getBatchByBookAndIndex(bookId, batch.batchIndex!);
    if (dbBatch != null) {
      await translationRepository.markBatchAsTranslated(
        dbBatch.id,
        'Translated: ${translatedMetadata['title']} by ${translatedMetadata['author']} (${translatedChapters.length} chapters)',
      );
    }

    AppLogger().i('Metadata translation completed');
  }

  /// Translate a single batch with proper context.
  ///
  /// [bookMetadata] is a map with `'title'` and `'author'` keys, used to give
  /// the LLM context about the book.  This replaces the former `EpubBook`
  /// parameter so that non-EPUB inputs (e.g. Syosetu HTML) are also supported.
  Future<BatchTranslationResult> translateBatch(
    Map<String, String> bookMetadata,
    TranslationBatch batch,
    List<GlossaryEntry> glossary,
    String bookId,
    String filePath,
    CancelToken? cancelToken,
    Ref ref,
    {double temperature = 0.3}) async {
    // Check if this is the synthetic book-metadata batch and route accordingly
    if (batch.id == 0 && batch.batchType == 'metadata') {
      await translateMetadataBatch(batch, bookId, bookMetadata, cancelToken, temperature: temperature);
      return BatchTranslationResult(
        batchId: batch.id,
        chapterResults: [],
      );
    }

    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    // Check if this batch is already translated in the database
    final dbBatch = await translationRepository.getBatchByBookAndIndex(bookId, batch.batchIndex!);
    if (dbBatch != null && dbBatch.isTranslated) {
      AppLogger().i('Batch ${batch.label} is already translated, skipping.');
      // Return an empty result since the batch is already done
      return BatchTranslationResult(
        batchId: batch.id,
        chapterResults: [],
      );
    }

    // Load translated batches for context (batch summaries)
    final translatedBatchesDb =
        await translationRepository.getBatchesForBook(bookId);
    final priorBatchesDb = translatedBatchesDb
        .where((b) => b.isTranslated && b.batchIndex < (batch.batchIndex ?? 9999))
        .toList();

    // Generate overall summary
    final overallSummary = _buildOverallSummaryFromBatches(bookMetadata, priorBatchesDb);

    // Build prior chapter summaries list from batch summaries
    final priorChapterSummaries = await _buildPriorSummariesFromBatches(bookId, priorBatchesDb);

    // Get chapters for this batch
    final batchChapters = batch.chapters;

    if (batchChapters.isEmpty) {
      throw Exception('No chapters found for batch ${batch.id}');
    }

    // Load translated chapter titles using two inclusion paths:
    // 1) Chapters explicitly present in this batch (index-based).
    // 2) Source chapter titles found in this batch text (text-match, e.g. TOC pages).
    // This keeps prompt context focused while still supporting title-list pages.
    final allChaptersDb = await translationRepository.getChaptersByBook(bookId);
    final translatedTitleByIndex = <int, String>{
      for (final ch in allChaptersDb)
        if (ch.translatedTitle.trim().isNotEmpty)
          ch.chapterIndex: ch.translatedTitle.trim(),
    };

    final batchChapterIndices = <int>{};
    for (final chapter in batchChapters) {
      final (chapterIndex, _) = _parseChapterPart(chapter.id);
      if (chapterIndex != null) {
        batchChapterIndices.add(chapterIndex);
      }
    }

    final translatedChapterTitles = batchChapterIndices
        .map((index) => translatedTitleByIndex[index])
        .whereType<String>()
        .toList();

    // Add translated titles whose source titles appear anywhere in the current
    // batch text (useful when a TOC chapter lists many chapter titles).
    final matchedByText = <String>{};
    final sourceBatchText = dbBatch!.originalText;
    for (final ch in allChaptersDb) {
      final translated = ch.translatedTitle.trim();
      final sourceTitle = ch.title.trim();
      if (translated.isEmpty || sourceTitle.isEmpty) continue;

      if (sourceBatchText.contains(sourceTitle)) {
        matchedByText.add(translated);
      }
    }

    for (final title in matchedByText) {
      if (!translatedChapterTitles.contains(title)) {
        translatedChapterTitles.add(title);
      }
    }

    // Call the appropriate translation path based on provider.
    TranslationResult batchTranslationResult;

    if (aiService.provider == AIProvider.grok) {
      // Grok: paragraph-level structured output via function calling.
      // Split the stored originalText back into per-chapter HTML segments.
        final chapterHtmlList = batchPageSeparatorRegex
            .hasMatch(dbBatch.originalText)
          ? dbBatch.originalText.split(batchPageSeparatorRegex)
          : [dbBatch.originalText];

      batchTranslationResult = await TranslationEngine.translateChaptersGrok(
        aiService: aiService,
        chapterHtmlList: chapterHtmlList,
        glossary: glossary,
        overallSummary: overallSummary,
        priorChapterSummaries: priorChapterSummaries,
        chapterTitles: translatedChapterTitles,
        cancelToken: cancelToken,
        temperature: temperature,
      );
    } else {
      // Classic path: send raw HTML, expect JSON response.
      final response = await TranslationEngine.translateChapters(
        aiService: aiService,
        originalText: dbBatch.originalText,
        glossary: glossary,
        overallSummary: overallSummary,
        priorChapterSummaries: priorChapterSummaries,
        chapterTitles: translatedChapterTitles,
        cancelToken: cancelToken,
        temperature: temperature,
      );

      final translationResults =
          TranslationEngine.parseResponse(response, glossary: glossary);

      if (translationResults.isEmpty) {
        throw Exception('No translation result received');
      }
      batchTranslationResult = translationResults[0];
    }

    if (batchTranslationResult.translatedHtml.isEmpty) {
      throw Exception('No translation result received');
    }

    // Split the translated content back into individual chapters using the
    // PAGE_SEPARATOR marker (falls back to triple-newline for robustness).
    final rawTranslated = batchTranslationResult.translatedHtml;
    final translatedParts = batchPageSeparatorRegex.hasMatch(rawTranslated)
        ? rawTranslated.split(batchPageSeparatorRegex)
        : rawTranslated.split('\n\n\n');

    // Combine all translated chapter results for the batch
    final translatedTextParts = <String>[];
    final chapterResults = <ChapterTranslationResult>[];

    for (int i = 0; i < batchChapters.length; i++) {
      final originalChapter = batchChapters[i];
      // Single-chapter batch: always use the full translated text.
      // Multi-chapter batch: use the matching split part. If the separator was
      // completely lost (only 1 part for N chapters) only chapter[0] gets the
      // full content; others get '' to avoid duplicating identical pages.
      final translatedHtml = batchChapters.length == 1
          ? rawTranslated
          : (i < translatedParts.length ? translatedParts[i] : '');

      // Parse chapter index and part number
      final (chapterIndex, _) = _parseChapterPart(originalChapter.id);

      translatedTextParts.add(translatedHtml);

      chapterResults.add(ChapterTranslationResult(
        chapterIndex: chapterIndex ?? 0,
        title: originalChapter.title,
      ));
    }

    // Combine all translated texts and save to batch.
    // Re-join with PAGE_SEPARATOR so batch_reconstructor can split reliably.
    final combinedTranslatedText = batchChapters.length == 1
        ? translatedTextParts.first
        : translatedTextParts.join(batchPageSeparator);

    // Extract batch summary from the translation result
    final batchSummary = batchTranslationResult.summary;

    // Extract chapter titles for this batch
    final chapterTitlesJson = jsonEncode(batchChapters.map((ch) => ch.title).toList());

    // Get the batch from database by bookId and batch.batchIndex
    final batchToUpdate =
        await translationRepository.getBatchByBookAndIndex(bookId, batch.batchIndex!);
    if (batchToUpdate != null) {
      await translationRepository.saveTranslatedBatch(
        batchToUpdate.id, 
        combinedTranslatedText,
        summary: batchSummary,
        chapterTitles: chapterTitlesJson,
      );
    } else {
      AppLogger().w(
          'Could not find batch in database: bookId=$bookId, batchIndex=${batch.batchIndex}');
    }

    // For Grok: also persist each chapter's translated HTML directly on the
    // chapter row.  This allows BatchReconstructor to retrieve it without
    // re-splitting combined batch text.
    if (aiService.provider == AIProvider.grok) {
      for (int i = 0; i < batchChapters.length; i++) {
        final (chIdx, _) = _parseChapterPart(batchChapters[i].id);
        if (chIdx == null) continue;
        final ch =
            await translationRepository.getChapterByBookAndIndex(bookId, chIdx);
        if (ch != null && i < translatedTextParts.length) {
          await translationRepository.updateChapterTranslatedHtml(
              ch.id, translatedTextParts[i]);
        }
      }
    }

    // Save AI-generated glossary entries to database
    if (batchTranslationResult.glossaryEntries.isNotEmpty) {
      try {
        final glossaryManager = ref.read(glossaryManagerProvider.notifier);
        for (final entry in batchTranslationResult.glossaryEntries) {
          await glossaryManager.addEntry(entry);
        }
        AppLogger().i('Saved ${batchTranslationResult.glossaryEntries.length} AI-generated glossary entries');
      } catch (e) {
        AppLogger().e('Failed to save AI-generated glossary entries', error: e);
        // Don't fail the entire translation if glossary saving fails
      }
    }

    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: chapterResults,
    );
  }

  /// Build overall summary from batch summaries
  String _buildOverallSummaryFromBatches(
      Map<String, String> metadata, List<db.TranslationBatch> priorBatches) {
    return '';
  }

  /// Build prior summaries list grouped by chapter label.
  ///
  /// If multiple prior batches belong to the same chapter, their summaries are
  /// appended in batch order under a single chapter heading.
  Future<List<String>> _buildPriorSummariesFromBatches(
      String bookId, List<db.TranslationBatch> priorBatches) async {
    final summariesByTitle = <String, List<String>>{};

    final sortedBatches = priorBatches
        .where((b) => b.summary.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.batchIndex.compareTo(b.batchIndex));

    for (final batch in sortedBatches) {
      // Parse chapter titles from JSON and de-duplicate while preserving order.
      final uniqueTitles = <String>{};
      try {
        final decoded = jsonDecode(batch.chapterTitles);
        if (decoded is List) {
          for (final rawTitle in decoded) {
            if (rawTitle is! String) continue;
            final originalTitle = rawTitle.trim();
            if (originalTitle.isEmpty) continue;

            final chapter = await translationRepository.getChapterByBookAndTitle(
              bookId,
              originalTitle,
            );
            final translatedTitle = chapter?.translatedTitle.trim() ?? '';

            uniqueTitles
                .add(translatedTitle.isNotEmpty ? translatedTitle : originalTitle);
          }
        }
      } catch (e) {
        AppLogger().w('Failed to parse chapter titles for batch ${batch.id}: $e');
      }

      final titleLabel = uniqueTitles.isEmpty
          ? 'Batch ${batch.batchIndex + 1}'
          : uniqueTitles.join(' / ');

      summariesByTitle.putIfAbsent(titleLabel, () => <String>[]).add(batch.summary);
    }

    return summariesByTitle.entries
        .map((entry) => '${entry.key}: ${entry.value.join(' ')}')
        .toList();
  }

  /// Parse chapter index and part number from chapter id
  /// Examples:
  /// - "ch_000" -> (0, null)
  /// - "ch_001" -> (1, null)
  /// - "ch_005_part_2" -> (5, 2)
  /// - "chapter-1" -> (1, null)
  /// - "chapter-5_part_2" -> (5, 2)
  (int?, int?) _parseChapterPart(String chapterId) {
    // Check if it's a part
    final partMatch =
        RegExp(r'(?:ch_|chapter[-_])(\d+)_part_(\d+)').firstMatch(chapterId);
    if (partMatch != null) {
      final chapterIndex = int.parse(partMatch.group(1)!);
      final partNumber = int.parse(partMatch.group(2)!);
      return (chapterIndex, partNumber);
    }

    // Regular chapter (ch_ format)
    final chMatch = RegExp(r'ch_(\d+)').firstMatch(chapterId);
    if (chMatch != null) {
      return (int.parse(chMatch.group(1)!), null);
    }

    // Regular chapter (chapter- or chapter_ format)
    final chapterMatch = RegExp(r'chapter[-_](\d+)').firstMatch(chapterId);
    if (chapterMatch != null) {
      return (int.parse(chapterMatch.group(1)!), null);
    }

    // Non-chapter ids (e.g., starting with front_)
    if (chapterId.startsWith('front_')) {
      final frontMatch = RegExp(r'front_(\d+)').firstMatch(chapterId);
      if (frontMatch != null) {
        // Use negative indices for front matter
        return (-int.parse(frontMatch.group(1)!), null);
      }
      return (null, null);
    }

    // Fallback for no match
    return (null, null);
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
