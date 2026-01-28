import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:epubx/epubx.dart';
import 'dart:io';
import '../../data/models/translation_session.dart';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../domain/services/translation_engine.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../services/app_logger.dart';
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

  /// Perform the actual translation process
  Future<void> _performTranslation(EpubBook epubBook, List<int> selectedChapters) async {
    try {
      final startTime = DateTime.now();

      // Create EPUB pipeline
      final pipeline = EpubPipelineRefactored(book: epubBook);

      // Extract all chapters
      final allChapters = await pipeline.extractChapters();

      // Filter to selected chapters only
      final selectedChapterIds = selectedChapters.map((i) => 'chapter_$i').toList();
      final chaptersToTranslate = allChapters
          .where((chapter) => selectedChapterIds.contains(chapter.id))
          .toList();

      // Build translation batches
      final batches = await pipeline.buildTranslationBatches();

      // Filter batches to only include selected chapters
      final selectedBatches = batches.where((batch) {
        return batch.pageIds.any((pageId) => selectedChapterIds.contains(pageId));
      }).toList();

      int completedPages = 0;
      final totalPages = selectedBatches.fold<int>(0, (sum, batch) => sum + batch.pageCount);

      // Get translation repository for saving results
      // final translationRepo = ref.read(translationRepositoryProvider);

      // Get AI service
      final aiService = ref.read(aiServiceProvider);

      // TODO: Load glossary if yamlPath provided

      for (final batch in selectedBatches) {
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

        // Prepare content for translation
        final batchChapters = chaptersToTranslate
            .where((chapter) => batch.pageIds.contains(chapter.id))
            .toList();

        if (batchChapters.isEmpty) continue;

        // Call translation engine
        // final response = await TranslationEngine.translateChapters(
        //   aiService: aiService,
        //   chapters: batchChapters,
        //   glossary: [], // TODO: Load glossary
        //   overallSummary: 'Novel summary', // TODO: Generate or load summary
        //   priorChapterSummaries: [], // TODO: Load prior summaries
        // );

        // Parse the response
        // final translationResult = TranslationEngine.parseResponse(response);

        // TODO: Save translation results to database
        // await translationRepo.saveTranslationResults(bookId, batch.id, translationResult);

        AppLogger().d('Translated batch ${batch.id}: ${batch.label}');

        completedPages += batch.pageCount;
      }

      // Translation completed
      final totalTime = DateTime.now().difference(startTime);
      state = TranslationState.completed(
        totalChapters: selectedChapters.length,
        totalTime: totalTime,
        totalTokens: 0, // TODO: Track actual tokens
        totalCost: 0.0, // TODO: Calculate actual cost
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
    required List<int> selectedChapters,
  }) async {
    try {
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
      _currentSession = await startUsecase.execute(
        bookId: bookId,
        bookTitle: bookTitle,
        author: author,
        epubPath: epubPath,
        sourceLanguage: 'ja', // TODO: Make configurable
        targetLanguage: 'en', // TODO: Make configurable
        selectedChapterIndices: selectedChapters,
      );

      ref.read(translationSessionProvider.notifier).state = _currentSession;

      // Start the actual translation process
      await _performTranslation(epubBook, selectedChapters);

      state = TranslationState.translating(
        current: 0,
        total: selectedChapters.length,
        currentChapter: 'Chapter 1',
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
    // TODO: Add EPUB source book parameter
  }) async {
    if (_currentSession == null || _sourceBook == null) return;

    try {
      state = const TranslationState.loading(message: 'Exporting translation...');

      // final exportUsecase = ref.read(exportTranslationUsecaseProvider);
      // final file = await exportUsecase.exportAsEpub(
      //   bookId: _currentSession!.sessionId,
      //   outputPath: outputPath,
      //   sourceBook: _sourceBook!,
      // );

      state = const TranslationState.completed(
        totalChapters: 0, // TODO: Get from session
        totalTime: Duration.zero, // TODO: Get from session
        totalTokens: 0, // TODO: Track tokens used
        totalCost: 0.0, // TODO: Calculate cost
      );
    } catch (e) {
      state = TranslationState.error(
        message: 'Failed to export translation',
        details: e.toString(),
      );
    }
  }
}
