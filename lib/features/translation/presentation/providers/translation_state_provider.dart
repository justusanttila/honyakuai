import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/translation_session.dart';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../data/models/translation_batch.dart';

import '../../domain/services/translation_orchestrator.dart';
import '../../domain/services/translation_progress_tracker.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../services/app_logger.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import 'translation_state.dart';
import 'chapter_status_provider.dart';

/// Generates a deterministic hash from a string path
String _generateBookId(String path) {
  // Normalize path to lowercase for case-insensitive file systems (Windows)
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

/// Provider for the current translation session
final translationSessionProvider =
    StateProvider<TranslationSession?>((ref) => null);

/// Provider for is translating flag
final isTranslatingProvider = StateProvider<bool>((ref) => false);

/// Provider for translation orchestrator
/// NOTE: `translationOrchestratorProvider` and `translationProgressTrackerProvider`
/// are provided centrally in `core/providers/translation_providers.dart` and
/// imported at the top of this file. This file must not re-declare them to
/// avoid provider duplication and ensure reactivity when `aiServiceProvider`
/// changes.

/// Provider for translation state
final translationStateProvider = StateNotifierProvider.autoDispose<
    TranslationStateNotifier, TranslationState>((ref) {
  return TranslationStateNotifier(
    ref: ref,
    orchestrator: ref.watch(translationOrchestratorProvider),
    progressTracker: ref.watch(translationProgressTrackerProvider),
  );
});

class TranslationStateNotifier extends StateNotifier<TranslationState> {
  final Ref ref;
  final TranslationOrchestrator orchestrator;
  final TranslationProgressTracker progressTracker;

  TranslationStateNotifier({
    required this.ref,
    required this.orchestrator,
    required this.progressTracker,
  }) : super(const TranslationState.idle());

  /// Start a new translation
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
  }) async {
    try {
      // Log the AI provider being used
      final aiProvider = ref.read(aiProviderProvider);
      final selectedModel = ref.read(selectedModelProvider);

      state = const TranslationState.loading(message: 'Loading EPUB...');
      ref.read(isTranslatingProvider.notifier).state = true;

      // Load EPUB and extract metadata using orchestrator
      final epubBook = await orchestrator.loadEpubBook(epubPath);
      final metadata = orchestrator.extractMetadata(epubBook);
      final bookTitle = metadata['title']!;
      final author = metadata['author']!;

      // Save EPUB path to settings
      await ref.read(settingsServiceProvider).setEpubPath(epubPath);

      // Generate book ID from epub path (deterministic hash)
      final bookId = _generateBookId(epubPath);

      // Use the StartTranslationUsecase
      final startUsecase = ref.read(startTranslationUsecaseProvider);
      final sourceLanguage = ref.read(sourceLanguageProvider);
      final targetLanguage = ref.read(targetLanguageProvider);
      final session = await startUsecase.execute(
        bookId: bookId,
        bookTitle: bookTitle,
        author: author,
        epubPath: epubPath,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        selectedChapterIndices: selectedChapterIndices,
      );

      progressTracker.setSession(session);
      ref.read(translationSessionProvider.notifier).state = session;

      // Load glossary
      final glossary = <GlossaryEntry>[];
      if (yamlPath != null) {
        try {
          await ref
              .read(glossaryManagerProvider.notifier)
              .importFromYaml(yamlPath);
          final glossaryRepo = ref.read(glossaryRepositoryProvider);
          glossary.addAll(await glossaryRepo.fetchGlossary());

          // Save YAML path to settings after successful import
          await ref.read(settingsServiceProvider).setYamlPath(yamlPath);
        } catch (e) {
          AppLogger().w('Failed to load glossary from $yamlPath', error: e);
        }
      }

      // Create EPUB pipeline and get batches
      final pipeline = EpubPipelineRefactored(book: epubBook);
      final allChapters = await pipeline.extractChapters();

      // Save all chapters to database on initial load and get chapter ID mapping
      final chapterIdMap = await orchestrator.saveChaptersToDatabase(
        bookId: bookId,
        chapters: allChapters,
        bookMetadata: metadata,
      );

      final allBatches = await pipeline.batchBuilder
          .buildTranslationBatches(allPages: allChapters);

      // Save batches to database with chapter mappings
      await orchestrator.saveBatchesToDatabase(
        bookId: bookId,
        batches: allBatches,
        chapterIdMap: chapterIdMap,
      );

      // Group selected chapter indices into filtered batches
      final selectedBatches = <TranslationBatch>[];
      final chapterIndicesSet = selectedChapterIndices.toSet();

      for (final batch in allBatches) {
        final filteredBatch = batch.filterByChapterIndices(chapterIndicesSet);
        if (filteredBatch.chapters.isNotEmpty) {
          selectedBatches.add(filteredBatch);
        }
      }

      // Update session with correct total batches
      session.totalBatches = selectedBatches.length;

      // Translate each batch
      for (final batch in selectedBatches) {
        if (progressTracker.isCancelled) {
          state = const TranslationState.idle();
          return;
        }

        if (progressTracker.isPaused) {
          state = TranslationState.paused(
            current: progressTracker.completedBatches,
            total: session.totalBatches,
            lastChapter: batch.label,
            elapsedTime: session.elapsedTime,
          );
          return;
        }

        // Update progress
        progressTracker.updateProgress(batch.id, batch.label);
        if (mounted) {
          state = TranslationState.translating(
            current: progressTracker.completedBatches,
            total: session.totalBatches,
            currentChapter: batch.label,
            progressPercent: progressTracker.progressRatio * 100.0,
            elapsedTime: session.elapsedTime,
          );
        }

        // Translate batch using orchestrator
        await orchestrator.translateBatch(
          epubBook,
          batch,
          glossary,
          bookId,
          epubPath,
        );

        // Increment completed batches
        session.completedBatches++;
      }

      // Get final metrics
      final metrics = await progressTracker
          .getSessionMetrics(ref.read(translationRepositoryProvider));
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        state = TranslationState.completed(
          totalBatches: metrics.totalBatches,
          totalTime: metrics.totalTime,
        );
      }
    } catch (e) {
      AppLogger().e('Failed to start translation', error: e);
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        state = TranslationState.error(
          message: 'Failed to start translation',
          details: e.toString(),
        );
      }
    }
  }

  /// Pause the current translation
  Future<void> pauseTranslation() async {
    try {
      state = const TranslationState.loading(message: 'Pausing translation...');

      final pauseUsecase = ref.read(pauseTranslationUsecaseProvider);
      final (batchId, chapterName) = progressTracker.getCurrentBatchInfo();

      await pauseUsecase.execute(
        bookId: progressTracker.currentSession!.sessionId,
        currentChapterName: chapterName,
        currentBatchId: batchId,
      );

      progressTracker.pause();

      if (mounted) {
        state = TranslationState.paused(
          current: progressTracker.completedBatches,
          total: progressTracker.currentSession!.totalBatches,
          lastChapter: chapterName,
          elapsedTime: progressTracker.currentSession!.elapsedTime,
        );
      }
      ref.read(isTranslatingProvider.notifier).state = false;
    } catch (e) {
      AppLogger().e('Failed to pause translation', error: e);
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        state = TranslationState.error(
          message: 'Failed to pause translation',
          details: e.toString(),
        );
      }
    }
  }

  /// Resume the paused translation
  Future<void> resumeTranslation() async {
    try {
      state =
          const TranslationState.loading(message: 'Resuming translation...');

      final startUsecase = ref.read(startTranslationUsecaseProvider);
      final resumedSession =
          await startUsecase.resume(progressTracker.currentSession!.sessionId);

      if (resumedSession != null) {
        progressTracker.setSession(resumedSession);
        progressTracker.resume();
        ref.read(translationSessionProvider.notifier).state = resumedSession;

        if (mounted) {
          state = TranslationState.translating(
            current: progressTracker.completedBatches,
            total: progressTracker.currentSession!.totalBatches,
            currentChapter: progressTracker.getCurrentChapterName(),
            progressPercent: progressTracker.progressRatio * 100.0,
            elapsedTime: progressTracker.currentSession!.elapsedTime,
          );
        }
        ref.read(isTranslatingProvider.notifier).state = true;
      } else {
        AppLogger().e('Failed to resume translation: session not found');
        ref.read(isTranslatingProvider.notifier).state = false;
        if (mounted) {
          state = const TranslationState.error(
              message: 'Failed to resume translation');
        }
      }
    } catch (e) {
      AppLogger().e('Failed to resume translation', error: e);
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        state = TranslationState.error(
          message: 'Failed to resume translation',
          details: e.toString(),
        );
      }
    }
  }

  /// Cancel the current translation
  void cancelTranslation() {
    progressTracker.cancel();
    progressTracker.clearSession();
    ref.read(translationSessionProvider.notifier).state = null;
    ref.read(isTranslatingProvider.notifier).state = false;
    if (mounted) {
      state = const TranslationState.idle();
    }
  }

  /// Export the completed translation
  Future<void> exportTranslation({
    required String outputPath,
  }) async {
    if (progressTracker.currentSession == null) return;

    try {
      state =
          const TranslationState.loading(message: 'Exporting translation...');

      final exportUsecase = ref.read(exportTranslationUsecaseProvider);
      final repository = ref.read(translationRepositoryProvider);
      final metadata = await repository
          .getBookMetadata(progressTracker.currentSession!.sessionId);

      if (metadata?.epubPath == null) {
        throw Exception('EPUB path not found in metadata');
      }

      await exportUsecase.exportAsEpub(
        bookId: progressTracker.currentSession!.sessionId,
        outputPath: outputPath,
        sourceBook: await orchestrator.loadEpubBook(metadata!.epubPath!),
      );

      final metrics = await progressTracker.getSessionMetrics(repository);
      if (mounted) {
        state = TranslationState.completed(
          totalBatches: metrics.totalBatches,
          totalTime: metrics.totalTime,
        );
      }
    } catch (e) {
      AppLogger().e('Failed to export translation', error: e);
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        state = TranslationState.error(
          message: 'Failed to export translation',
          details: e.toString(),
        );
      }
    }
  }

  /// Reset translation for a single chapter
  Future<void> resetChapterTranslation(String bookId, int chapterIndex) async {
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetChapterTranslation(bookId, chapterIndex);

      // Keep legacy deleteTranslatedChapter call for backward compatibility
      // ignore: deprecated_member_use_from_same_package
      await repository.deleteTranslatedChapter(bookId, chapterIndex);

      // Delete the chapter summary (already done in resetChapterTranslation, but keeping for compatibility)
      await repository.deleteChapterSummariesByIndices(bookId, [chapterIndex]);

      // Reset translation state to idle
      state = const TranslationState.idle();

      // Invalidate providers so chapter_selection_widget immediately reflects the status change
      ref.invalidate(translatedChaptersProvider(bookId));
      ref.invalidate(translatedBatchesProvider(bookId));

      AppLogger().i('Reset translation for chapter $chapterIndex');
    } catch (e) {
      AppLogger().e('Failed to reset chapter translation', error: e);
      throw Exception('Failed to reset chapter: $e');
    }
  }

  /// Reset translations for multiple chapters
  Future<void> resetChaptersTranslation(
      String bookId, List<int> chapterIndices) async {
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetChaptersTranslation(bookId, chapterIndices);

      // Keep legacy deleteTranslatedChapters call for backward compatibility
      // ignore: deprecated_member_use_from_same_package
      await repository.deleteTranslatedChapters(bookId, chapterIndices);

      // Delete the chapter summaries (already done in resetChaptersTranslation, but keeping for compatibility)
      await repository.deleteChapterSummariesByIndices(bookId, chapterIndices);

      // Reset translation state to idle
      state = const TranslationState.idle();

      // Invalidate providers so chapter_selection_widget immediately reflects the status change
      ref.invalidate(translatedChaptersProvider(bookId));
      ref.invalidate(translatedBatchesProvider(bookId));

      AppLogger().i('Reset translations for ${chapterIndices.length} chapters');
    } catch (e) {
      AppLogger().e('Failed to reset chapters translation', error: e);
      throw Exception('Failed to reset chapters: $e');
    }
  }

  /// Reset all translations for a book
  Future<void> resetAllTranslations(String bookId) async {
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetAllTranslations(bookId);

      // Keep legacy deleteAllChaptersForBook call for backward compatibility
      // ignore: deprecated_member_use_from_same_package
      await repository.deleteAllChaptersForBook(bookId);
      await repository.deleteSummariesForBook(bookId);

      // Reset translation state to idle
      state = const TranslationState.idle();

      // Invalidate providers so chapter_selection_widget immediately reflects the status change
      ref.invalidate(translatedChaptersProvider(bookId));
      ref.invalidate(translatedBatchesProvider(bookId));

      AppLogger().i('Reset all translations for book $bookId');
    } catch (e) {
      AppLogger().e('Failed to reset all translations', error: e);
      throw Exception('Failed to reset all translations: $e');
    }
  }
}
