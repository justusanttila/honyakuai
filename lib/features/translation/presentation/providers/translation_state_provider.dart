import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:epubx/epubx.dart';
import 'dart:io';
import '../../data/models/translation_session.dart';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../domain/services/translation_engine.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../services/app_logger.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../../services/cost_estimator.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import 'translation_state.dart';

/// Provider for the current translation session
final translationSessionProvider = StateProvider<TranslationSession?>((ref) => null);

/// Provider for translation state
final translationStateProvider = StateNotifierProvider<TranslationStateNotifier, TranslationState>((ref) {
  return TranslationStateNotifier(
    ref: ref,
  );
});

class TranslationStateNotifier extends StateNotifier<TranslationState> {
  final Ref ref;
  TranslationSession? _currentSession;
  EpubBook? _sourceBook;
  int _totalTokensUsed = 0;
  double _totalCost = 0.0;

  TranslationStateNotifier({required this.ref}) : super(const TranslationState.idle());

  /// Load EPUB book and extract metadata
  Future<EpubBook> _loadEpubBook(String epubPath) async {
    final file = File(epubPath);
    final bytes = await file.readAsBytes();
    return await EpubReader.readBook(bytes);
  }

  /// Extract title and author from EPUB metadata
  Map<String, String> _extractMetadata(EpubBook book) {
    final title = book.Title ?? 'Unknown Title';
    final author = book.Author ?? 'Unknown Author';

    return {'title': title, 'author': author};
  }

  /// Perform the actual translation process with title injection
  Future<void> _performTranslation(EpubBook epubBook, List<int> selectedBatchIds, String? yamlPath, String epubPath) async {
    try {
      final startTime = DateTime.now();

      // Create EPUB pipeline
      final pipeline = EpubPipelineRefactored(book: epubBook);

      // Extract all chapters
      final allChapters = await pipeline.extractChapters();

      // Build translation batches using the pipeline's batch builder
      final allBatches = await pipeline.batchBuilder.buildTranslationBatches(allPages: allChapters);

      // Filter to selected batches only
      final selectedBatches = allBatches
          .where((batch) => selectedBatchIds.contains(batch.id))
          .toList();

      // Separate metadata and content batches
      final metadataBatches = selectedBatches.where((batch) => batch.batchType == 'metadata').toList();
      final contentBatches = selectedBatches.where((batch) => batch.batchType == 'content').toList();

      int completedPages = 0;
      final totalPages = selectedBatches.fold<int>(0, (sum, batch) => sum + batch.pageCount);

      // Get translation repository for saving results
      // final translationRepo = ref.read(translationRepositoryProvider);

      // Get AI service
      final aiService = ref.read(aiServiceProvider);

      final glossary = <GlossaryEntry>[];
      if (yamlPath != null) {
        try {
          await ref.read(glossaryManagerProvider.notifier).importFromYaml(yamlPath);
          // Get the imported entries
          final glossaryRepo = ref.read(glossaryRepositoryProvider);
          glossary.addAll(await glossaryRepo.fetchGlossary());
        } catch (e) {
          AppLogger().w('Failed to load glossary from $yamlPath', error: e);
        }
      }

      // Phase 1: Translate metadata batches to get translated titles
      final titleMapping = <String, String>{};
      if (metadataBatches.isNotEmpty) {
        AppLogger().d('Starting metadata translation phase');

        for (final batch in metadataBatches) {
          // Check if translation was cancelled
          if (_currentSession?.isCancelled == true) {
            state = const TranslationState.idle();
            return;
          }

          // Update progress
          state = TranslationState.translating(
            current: completedPages,
            total: totalPages,
            currentChapter: 'Translating titles: ${batch.label}',
            progressPercent: completedPages / totalPages,
            elapsedTime: DateTime.now().difference(startTime),
          );

          // Get chapters for this metadata batch
          final batchChapters = allChapters
              .where((chapter) => batch.pageIds.contains(chapter.id))
              .toList();

          if (batchChapters.isEmpty) continue;

          // Translate titles individually for metadata batches
          for (final chapter in batchChapters) {
            final translatedTitle = await TranslationEngine.translateChapterTitle(
              aiService: aiService,
              originalTitle: chapter.title,
            );
            titleMapping[chapter.title] = translatedTitle;
            AppLogger().d('Translated title: "${chapter.title}" -> "$translatedTitle"');
          }

          AppLogger().d('Translated metadata batch ${batch.id}: ${batch.label}');
          completedPages += batch.pageCount;
        }
      }

      // Phase 2: Translate content batches with injected titles
      AppLogger().d('Starting content translation phase');

      for (final batch in contentBatches) {
        // Check if translation was cancelled
        if (_currentSession?.isCancelled == true) {
          state = const TranslationState.idle();
          return;
        }

        // Check if paused
        if (_currentSession?.isPaused == true) {
          state = TranslationState.paused(
            current: completedPages,
            total: totalPages,
            lastChapter: batch.label,
            elapsedTime: DateTime.now().difference(startTime),
          );
          return;
        }

        // Update progress
        state = TranslationState.translating(
          current: completedPages,
          total: totalPages,
          currentChapter: batch.label,
          progressPercent: completedPages / totalPages,
          elapsedTime: DateTime.now().difference(startTime),
        );

        // Prepare content for translation - get chapters that belong to this batch
        final batchChapters = allChapters
            .where((chapter) => batch.pageIds.contains(chapter.id))
            .toList();

        if (batchChapters.isEmpty) continue;

        // Inject translated titles into chapters (preserve other fields)
        final chaptersWithTranslatedTitles = batchChapters.map((chapter) {
          final translatedTitle = titleMapping[chapter.title] ?? chapter.title;
          return chapter.copyWith(title: translatedTitle);
        }).toList();

        // Call translation engine
        final response = await TranslationEngine.translateChapters(
          aiService: aiService,
          chapters: chaptersWithTranslatedTitles,
          glossary: glossary,
          overallSummary: 'Novel chapter content', // TODO: Generate or load summary
          priorChapterSummaries: [], // TODO: Load prior summaries
        );

        // Parse the response
        final translationResult = TranslationEngine.parseResponse(response, glossary: glossary);

        // Estimate tokens and cost for this batch
        final batchContent = chaptersWithTranslatedTitles.map((c) => c.htmlContent).join('');
        final estimatedTokens = CostEstimator.estimateChapterTokens(batchContent);
        final (estimatedCost, _) = CostEstimator.estimateCost(
          model: 'claude-3-5-sonnet-20241022',
          totalChars: batchContent.length,
          chapterCount: chaptersWithTranslatedTitles.length,
        );
        
        _totalTokensUsed += estimatedTokens;
        _totalCost += estimatedCost;

        // Save translation results to database
        final translationRepo = ref.read(translationRepositoryProvider);
        final bookId = epubPath.hashCode.toString();
        
        // Save each translated chapter
        for (int i = 0; i < chaptersWithTranslatedTitles.length; i++) {
          final chapter = chaptersWithTranslatedTitles[i];
          await translationRepo.saveTranslatedChapter(
            bookId: bookId,
            chapterIndex: i, // Use loop index as chapter index
            chapterTitle: chapter.title,
            originalContent: chapter.htmlContent,
            translatedContent: translationResult.translatedHtml, // TODO: Extract individual chapter content
            tokensUsed: (estimatedTokens / chaptersWithTranslatedTitles.length).round(),
            costUsd: estimatedCost / chaptersWithTranslatedTitles.length,
            aiModel: 'claude-3-5-sonnet-20241022',
          );
        }

        AppLogger().d('Translated content batch ${batch.id}: ${batch.label}');

        completedPages += batch.pageCount;
      }

      // Translation completed
      final totalTime = DateTime.now().difference(startTime);
      state = TranslationState.completed(
        totalChapters: selectedBatches.length,
        totalTime: totalTime,
        totalTokens: _totalTokensUsed,
        totalCost: _totalCost,
      );

    } catch (e) {
      AppLogger().e('Translation failed', error: e);
      state = TranslationState.error(
        message: 'Translation failed',
        details: e.toString(),
      );
    }
  }

  /// Start a new translation
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedBatchIds,
  }) async {
    try {
      // Reset tracking variables
      _totalTokensUsed = 0;
      _totalCost = 0.0;
      
      state = const TranslationState.loading(message: 'Loading EPUB...');

      // Load EPUB and extract metadata
      final epubBook = await _loadEpubBook(epubPath);
      _sourceBook = epubBook;
      final metadata = _extractMetadata(epubBook);
      final bookTitle = metadata['title']!;
      final author = metadata['author']!;

      // Generate book ID from epub path
      final bookId = epubPath.hashCode.toString();

      // Use the StartTranslationUsecase
      final startUsecase = ref.read(startTranslationUsecaseProvider);
      final sourceLanguage = ref.read(sourceLanguageProvider);
      final targetLanguage = ref.read(targetLanguageProvider);
      _currentSession = await startUsecase.execute(
        bookId: bookId,
        bookTitle: bookTitle,
        author: author,
        epubPath: epubPath,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        selectedChapterIndices: selectedBatchIds, // Updated to use batch IDs
      );

      ref.read(translationSessionProvider.notifier).state = _currentSession;

      // Start the actual translation process
      await _performTranslation(epubBook, selectedBatchIds, yamlPath, epubPath);

      state = TranslationState.translating(
        current: 0,
        total: selectedBatchIds.length,
        currentChapter: 'Batch 1',
        progressPercent: 0.0,
        elapsedTime: Duration.zero,
      );
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to start translation',
        details: e.toString(),
      );
    }
  }

  /// Pause the current translation
  Future<void> pauseTranslation() async {
    if (_currentSession == null) return;

    try {
      state = const TranslationState.loading(message: 'Pausing translation...');

      final pauseUsecase = ref.read(pauseTranslationUsecaseProvider);
      await pauseUsecase.execute(
        bookId: _currentSession!.sessionId,
        // TODO: Add current chapter and batch info
      );

      _currentSession!.pause();

      state = TranslationState.paused(
        current: _currentSession!.completedChapters,
        total: _currentSession!.totalChapters,
        lastChapter: 'Current Chapter', // TODO: Get actual chapter
        elapsedTime: _currentSession!.elapsedTime,
      );
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to pause translation',
        details: e.toString(),
      );
    }
  }

  /// Resume the paused translation
  Future<void> resumeTranslation() async {
    if (_currentSession == null) return;

    try {
      state = const TranslationState.loading(message: 'Resuming translation...');

      final startUsecase = ref.read(startTranslationUsecaseProvider);
      final resumedSession = await startUsecase.resume(_currentSession!.sessionId);

      if (resumedSession != null) {
        _currentSession = resumedSession;
        _currentSession!.resume();
        ref.read(translationSessionProvider.notifier).state = _currentSession;

        state = TranslationState.translating(
          current: _currentSession!.completedChapters,
          total: _currentSession!.totalChapters,
          currentChapter: 'Resumed Chapter', // TODO: Get actual chapter
          progressPercent: _currentSession!.progressRatio,
          elapsedTime: _currentSession!.elapsedTime,
        );
      } else {
        state = const TranslationState.error(message: 'Failed to resume translation');
      }
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to resume translation',
        details: e.toString(),
      );
    }
  }

  /// Cancel the current translation
  void cancelTranslation() {
    _currentSession?.cancel();
    _currentSession = null;
    ref.read(translationSessionProvider.notifier).state = null;
    state = const TranslationState.idle();
  }

  /// Export the completed translation
  Future<void> exportTranslation({
    required String outputPath,
  }) async {
    if (_currentSession == null || _sourceBook == null) return;

    try {
      state = const TranslationState.loading(message: 'Exporting translation...');

      final exportUsecase = ref.read(exportTranslationUsecaseProvider);
      await exportUsecase.exportAsEpub(
        bookId: _currentSession!.sessionId,
        outputPath: outputPath,
        sourceBook: _sourceBook!,
      );

      state = const TranslationState.completed(
        totalChapters: 0, // TODO: Get from session
        totalTime: Duration.zero, // TODO: Get from session
        totalTokens: 0,
        totalCost: 0.0,
      );
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to export translation',
        details: e.toString(),
      );
    }
  }
}
