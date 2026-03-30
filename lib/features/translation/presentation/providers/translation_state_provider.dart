import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'dart:convert';
import '../../data/models/translation_session.dart';
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';
import '../../../input/domain/input_style_registry.dart';
import '../../data/models/translation_batch.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/repositories/translation_repository.dart';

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

class TranslationRunStats {
  final Duration duration;
  final int sentTokens;
  final int receivedTokens;
  final int completedBatches;
  final int totalBatches;
  final bool wasStopped;

  const TranslationRunStats({
    required this.duration,
    required this.sentTokens,
    required this.receivedTokens,
    required this.completedBatches,
    required this.totalBatches,
    this.wasStopped = false,
  });
}

/// Summary from the latest translation run, shown after completion/stop.
final lastTranslationRunStatsProvider =
    StateProvider<TranslationRunStats?>((ref) => null);

/// Per-book set of failed batch indices for the current app session.
/// Used by selection UI to highlight failed batches in red.
final failedBatchIndicesProvider =
  StateProvider.family<Set<int>, String>((ref, bookId) => <int>{});

/// Provider for translation orchestrator
/// NOTE: `translationOrchestratorProvider` and `translationProgressTrackerProvider`
/// are provided centrally in `core/providers/translation_providers.dart` and
/// imported at the top of this file. This file must not re-declare them to
/// avoid provider duplication and ensure reactivity when `aiServiceProvider`
/// changes.

/// Returns the translated book title (falls back to original title, then 'translated_book').
/// Used by the export dialog to suggest a meaningful default filename.
final translatedBookTitleProvider = FutureProvider<String>((ref) async {
  final epubPath = ref.watch(epubPathProvider);
  if (epubPath == null) return 'translated_book';
  final bookId = _generateBookId(epubPath);
  final repository = ref.read(translationRepositoryProvider);
  final translated = await repository.getTranslatedMetadata(bookId);
  if (translated != null && (translated['title'] ?? '').isNotEmpty) {
    return translated['title']!;
  }
  final book = await repository.getBook(bookId);
  return book?.title ?? 'translated_book';
});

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
  final TranslationOrchestrator? orchestrator;
  final TranslationProgressTracker progressTracker;

  static const int _maxBatchAttempts = 3; // Initial try + 2 retries.

  // Store cancel tokens for in-flight batches
  final Map<String, CancelToken> _cancelTokens = {};

  TranslationStateNotifier({
    required this.ref,
    required this.orchestrator,
    required this.progressTracker,
  }) : super(const TranslationState.idle());

  /// Reconstruct TranslationBatch objects from database structure but with EPUB content
  Future<List<TranslationBatch>> _reconstructBatchesFromDatabase(
    String bookId,
    List<TranslatableChapter> allChapters,
    TranslationRepository translationRepo,
  ) async {
    try {
      final batches = await translationRepo.getBatchesForBook(bookId);
      AppLogger().i('Found ${batches.length} batches in database for book $bookId');
      final reconstructedBatches = <TranslationBatch>[];

      // Create a map of chapter index to chapter for quick lookup
      final chapterMap = <int, TranslatableChapter>{};
      for (final chapter in allChapters) {
        final index = _parseChapterIndex(chapter.id);
        if (index != null) {
          chapterMap[index] = chapter;
        }
      }
      AppLogger().i('Built chapter map with ${chapterMap.length} entries');

      for (final batch in batches) {
        // Get chapters for this batch from database
        final dbChapters = await translationRepo.getChaptersForBatch(batch.id);
        
        // Match DB chapters with loaded content by chapter index
        final batchChapters = <TranslatableChapter>[];
        for (final dbChapter in dbChapters) {
          final chapter = chapterMap[dbChapter.chapterIndex];
          if (chapter != null) {
            batchChapters.add(chapter);
          } else {
            AppLogger().w('  Warning: Chapter index ${dbChapter.chapterIndex} not found in chapterMap');
          }
        }

        // Create reconstructed batch
        final reconstructedBatch = TranslationBatch(
          id: batch.batchIndex,
          label: 'Batch ${batch.batchIndex + 1}', // Generate label from batchIndex
          pageIds: batchChapters.map((ch) => ch.id).toList(),
          chapters: batchChapters,
          pageCount: batchChapters.length,
          approxContentLength: batchChapters.fold<int>(
            0, 
            (sum, ch) => sum + ch.htmlContent.length
          ),
          batchType: batch.batchType,
          batchIndex: batch.batchIndex,
          dbId: batch.id,
        );
        
        reconstructedBatches.add(reconstructedBatch);
      }

      AppLogger().i('Successfully reconstructed ${reconstructedBatches.length} batches');
      return reconstructedBatches;
    } catch (e, st) {
      AppLogger().e('Error reconstructing batches from database', error: e, stackTrace: st);
      rethrow;
    }
  }

  /// Parse chapter index from chapter ID (e.g., "chapter_5" or "ch_5" -> 5)
  int? _parseChapterIndex(String chapterId) {
    final match = RegExp(r'(?:ch_|chapter_)(\d+)').firstMatch(chapterId);
    return match != null ? int.tryParse(match.group(1) ?? '') : null;
  }

  /// Start a new translation
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    required bool translateMetadata,
  }) async {
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before starting translation.');
      return;
    }

    // New run starts: clear any previous summary card metrics.
    ref.read(lastTranslationRunStatsProvider.notifier).state = null;

    var totalSentTokens = 0;
    var totalReceivedTokens = 0;
    
    try {
      // Resolve the input parser for this file
      final parser = InputStyleRegistry.findForFile(epubPath);
      if (parser == null) {
        state = const TranslationState.error(
            message: 'Unsupported file format. '
                'Please select an EPUB or Syosetu HTML file.');
        ref.read(isTranslatingProvider.notifier).state = false;
        return;
      }

      state = TranslationState.loading(
          message: 'Loading ${parser.displayName}...');
      ref.read(isTranslatingProvider.notifier).state = true;

      // Load title and author.  For EPUB we use the orchestrator so we can
      // also keep the EpubBook for pipeline use; for other formats we parse
      // directly.
      Map<String, String> bookMetadata;
      EpubPipelineRefactored? epubPipeline;

      if (parser.id == 'epub') {
        final epubBook = await orchestrator!.loadEpubBook(epubPath);
        bookMetadata = orchestrator!.extractMetadata(epubBook);
        epubPipeline = EpubPipelineRefactored(book: epubBook);
      } else {
        final parseResult = await parser.parse(epubPath);
        bookMetadata = {
          'title': parseResult.title,
          'author': parseResult.author,
        };
      }

      final bookTitle = bookMetadata['title']!;
      final author = bookMetadata['author']!;

      // Save EPUB path to settings
      await ref.read(settingsServiceProvider).setEpubPath(epubPath);

      // Generate book ID from epub path (deterministic hash)
      final bookId = _generateBookId(epubPath);

      // Use the StartTranslationUsecase
      final startUsecase = ref.read(startTranslationUsecaseProvider);
      if (startUsecase == null) {
        state = const TranslationState.error(message: 'No AI model selected. Please select a model before starting translation.');
        return;
      }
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
          // Save YAML path to settings after successful import
          await ref.read(settingsServiceProvider).setYamlPath(yamlPath);
        } catch (e) {
          AppLogger().w('Failed to load glossary from $yamlPath', error: e);
        }
      }
      // Always fetch glossary entries from database (includes imported ones if yamlPath was provided)
      final glossaryRepo = ref.read(glossaryRepositoryProvider);
      glossary.addAll(await glossaryRepo.fetchGlossary());

      // Check if book already has chapters/batches in database
      final translationRepo = ref.read(translationRepositoryProvider);
      final existingBatches = await translationRepo.getBatchesForBook(bookId);
      
      List<TranslatableChapter> allChapters;
      Map<int, int> chapterIdMap;
      List<TranslationBatch> allBatches;

      if (existingBatches.isEmpty) {
        // Book not parsed yet – parse the source file and save to database.
        AppLogger().i('Book not found in database, parsing input file...');

        if (epubPipeline != null) {
          // EPUB path: use the pre-built pipeline
          allChapters = await epubPipeline.extractChapters();
        } else {
          // Non-EPUB path: re-use the earlier parse (avoids double read)
          final parseResult = await parser.parse(epubPath);
          allChapters = parseResult.chapters;
        }

        // Save all chapters to database on initial load and get chapter ID mapping
        chapterIdMap = await orchestrator!.saveChaptersToDatabase(
          bookId: bookId,
          chapters: allChapters,
          bookMetadata: bookMetadata,
        );

        allBatches = await EpubBatchBuilder().buildTranslationBatches(
          allPages: allChapters,
          bookTitle: bookTitle,
          bookAuthor: author,
          oneChapterPerContentBatch: parser.id == 'syosetu_html',
        );

        // Save batches to database with chapter mappings
        await orchestrator!.saveBatchesToDatabase(
          bookId: bookId,
          batches: allBatches,
          chapterIdMap: chapterIdMap,
        );

        // Reload chapters from database to ensure single source of truth
        final dbChapters = await translationRepo.getChaptersByBook(bookId);
        allChapters = dbChapters.map((dbChapter) {
          List<String> imageRefs = [];
          try {
            imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
          } catch (e) {
            AppLogger().w('Failed to parse imageRefs for chapter ${dbChapter.id}: $e');
          }
          return TranslatableChapter(
            id: 'chapter_${dbChapter.chapterIndex}',
            title: dbChapter.title,
            htmlContent: '', // Will be loaded from batches
            htmlPrefix: dbChapter.htmlPrefix,
            htmlSuffix: dbChapter.htmlSuffix,
            imageRefs: imageRefs,
            originalFilename: dbChapter.originalFilename,
            pageType: 'chapter',
            sourceHref: dbChapter.sourceHref,
          );
        }).toList();
        
        // Reconstruct batches using DB structure
        allBatches = await _reconstructBatchesFromDatabase(bookId, allChapters, translationRepo);
      } else {
        // Book already parsed - load batches and chapters from database
        AppLogger().i('Book found in database, loading existing batches...');
        
        // Load chapters from database
        final dbChapters = await translationRepo.getChaptersByBook(bookId);
        AppLogger().i('Loaded ${dbChapters.length} chapters from database');
        allChapters = dbChapters.map((dbChapter) {
          List<String> imageRefs = [];
          try {
            imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
          } catch (e) {
            AppLogger().w('Failed to parse imageRefs for chapter ${dbChapter.id}: $e');
          }
          return TranslatableChapter(
            id: 'chapter_${dbChapter.chapterIndex}',
            title: dbChapter.title,
            htmlContent: '', // Will be loaded from batches
            htmlPrefix: dbChapter.htmlPrefix,
            htmlSuffix: dbChapter.htmlSuffix,
            imageRefs: imageRefs,
            originalFilename: dbChapter.originalFilename,
            pageType: 'chapter',
            sourceHref: dbChapter.sourceHref,
          );
        }).toList();
        
        // Reconstruct batches using DB structure
        allBatches = await _reconstructBatchesFromDatabase(bookId, allChapters, translationRepo);
        AppLogger().i('Reconstructed ${allBatches.length} batches from database');
      }

      // Group selected chapter indices into filtered batches
      final selectedBatches = <TranslationBatch>[];
      final chapterIndicesSet = selectedChapterIndices.toSet();
      AppLogger().i('Grouping batches for ${chapterIndicesSet.length} selected chapters: $chapterIndicesSet');

      // First, add the metadata batch if requested and not already translated
      if (translateMetadata) {
        final metadataBatch = allBatches.where((batch) => batch.batchType == 'metadata').firstOrNull;
        if (metadataBatch != null) {
          // Check if metadata batch is already translated
          final translationRepo = ref.read(translationRepositoryProvider);
          final dbMetadataBatch = await translationRepo.getBatchByBookAndIndex(bookId, metadataBatch.batchIndex!);
          if (dbMetadataBatch == null || !dbMetadataBatch.isTranslated) {
            selectedBatches.add(metadataBatch);
            AppLogger().i('Added metadata batch to translation queue');
          } else {
            AppLogger().i('Skipping already translated metadata batch');
          }
        }
      }

      // Then add filtered content batches
      for (final batch in allBatches) {
        if (batch.batchType == 'metadata') continue; // Skip metadata, already handled
        final filteredBatch = batch.filterByChapterIndices(chapterIndicesSet);
        if (filteredBatch.chapters.isNotEmpty) {
          selectedBatches.add(filteredBatch);
          AppLogger().i('Added batch ${batch.label} with ${filteredBatch.chapters.length} chapters to translation queue');
        }
      }

      // Keep only failed or untranslated batches for this run.
      final failedBatchIds = ref.read(failedBatchIndicesProvider(bookId));
      final eligibleBatches = <TranslationBatch>[];
      for (final batch in selectedBatches) {
        final dbBatch = await translationRepo.getBatchByBookAndIndex(
          bookId,
          batch.batchIndex!,
        );
        final isFailed = failedBatchIds.contains(batch.id);
        final isUntranslated = dbBatch == null || !dbBatch.isTranslated;

        if (isFailed || isUntranslated) {
          eligibleBatches.add(batch);
        } else {
          AppLogger().i(
            'Skipping already translated/non-failed selected batch: ${batch.label}',
          );
        }
      }

      selectedBatches
        ..clear()
        ..addAll(eligibleBatches);

      AppLogger().i('Total batches to translate: ${selectedBatches.length}');

      // New translation run: clear previous failure markers for this book.
      ref.read(failedBatchIndicesProvider(bookId).notifier).state = <int>{};

      // Update session with correct total batches
      session.totalBatches = selectedBatches.length;

      if (selectedBatches.isEmpty) {
        AppLogger().i('No batches selected for translation');
        if (mounted) {
          ref.read(lastTranslationRunStatsProvider.notifier).state =
              TranslationRunStats(
            duration: session.elapsedTime,
            sentTokens: totalSentTokens,
            receivedTokens: totalReceivedTokens,
            completedBatches: 0,
            totalBatches: 0,
            wasStopped: false,
          );
          state = TranslationState.completed(
            totalBatches: 0,
            totalTime: session.elapsedTime,
          );
        }
        ref.read(isTranslatingProvider.notifier).state = false;
        return;
      }

      // Translate each batch
      for (final batch in selectedBatches) {
        if (progressTracker.isCancelled) {
          state = const TranslationState.idle();
          return;
        }

        // Check if batch is already translated in the database
        final translationRepo = ref.read(translationRepositoryProvider);
        final dbBatch = await translationRepo.getBatchByBookAndIndex(bookId, batch.batchIndex!);
        if (dbBatch != null && dbBatch.isTranslated) {
          AppLogger().i('Skipping already translated batch: ${batch.label} (batchIndex: ${batch.batchIndex}, isTranslated: ${dbBatch.isTranslated})');
          session.completedBatches++;
          continue;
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

        // Create cancel token for this batch
        final cancelToken = CancelToken();
        _cancelTokens[batch.id.toString()] = cancelToken;

        try {
          Object? lastError;
          var succeeded = false;
          BatchTranslationResult? batchResult;

          for (int attempt = 1; attempt <= _maxBatchAttempts; attempt++) {
            if (cancelToken.isCancelled) {
              throw DioException(
                requestOptions: RequestOptions(path: ''),
                type: DioExceptionType.cancel,
              );
            }

            try {
              batchResult = await orchestrator!.translateBatch(
                bookMetadata,
                batch,
                glossary,
                bookId,
                epubPath,
                cancelToken,
                ref,
                temperature: ref.read(aiTemperatureProvider),
              );
              succeeded = true;
              break;
            } catch (e) {
              if (e is DioException && e.type == DioExceptionType.cancel) {
                rethrow;
              }

              lastError = e;
              AppLogger().e(
                'Batch translation failed (attempt $attempt/$_maxBatchAttempts): ${batch.label}',
                error: e,
              );

              final isLastAttempt = attempt >= _maxBatchAttempts;
              if (!isLastAttempt) {
                await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
              }
            }
          }

          if (succeeded) {
            // Batch succeeded: clear failure marker if present.
            final failedNotifier =
                ref.read(failedBatchIndicesProvider(bookId).notifier);
            failedNotifier.state =
                failedNotifier.state.where((id) => id != batch.id).toSet();

            totalSentTokens += batchResult?.sentTokens ?? 0;
            totalReceivedTokens += batchResult?.receivedTokens ?? 0;

            // Invalidate providers so chapter_selection_widget immediately reflects the status change.
            ref.invalidate(translatedChaptersProvider(bookId));
            ref.invalidate(translatedBatchesProvider(bookId));

            // Increment completed batches.
            session.completedBatches++;
          } else {
            // Mark this batch as failed so the UI can highlight it.
            final failedNotifier =
                ref.read(failedBatchIndicesProvider(bookId).notifier);
            failedNotifier.state = {...failedNotifier.state, batch.id};

            // If this batch had old translated state, clear it so it cannot
            // remain green after a final failure.
            if (dbBatch != null && dbBatch.isTranslated) {
              await translationRepo.resetBatchTranslationById(dbBatch.id);
            }

            ref.invalidate(translatedChaptersProvider(bookId));
            ref.invalidate(translatedBatchesProvider(bookId));

            if (lastError != null) {
              AppLogger().e(
                'Batch translation failed after $_maxBatchAttempts attempts: ${batch.label}',
                error: lastError,
              );
            }

            // Continue with the next batch.
            continue;
          }
        } finally {
          // Always clean up cancel token.
          _cancelTokens.remove(batch.id.toString());
        }
      }

      // Get final metrics
      final metrics = await progressTracker
          .getSessionMetrics(ref.read(translationRepositoryProvider));
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        ref.read(lastTranslationRunStatsProvider.notifier).state =
            TranslationRunStats(
          duration: metrics.totalTime,
          sentTokens: totalSentTokens,
          receivedTokens: totalReceivedTokens,
          completedBatches: metrics.completedBatches,
          totalBatches: metrics.totalBatches,
          wasStopped: false,
        );
        state = TranslationState.completed(
          totalBatches: metrics.totalBatches,
          totalTime: metrics.totalTime,
        );
      }
    } catch (e) {
      // Check if this is a cancellation
      if (e is DioException && e.type == DioExceptionType.cancel) {
        AppLogger().i('Translation cancelled by user');
        ref.read(isTranslatingProvider.notifier).state = false;
        final session = progressTracker.currentSession;
        final duration = session?.elapsedTime ?? Duration.zero;
        final completedBatches = progressTracker.completedBatches;
        final totalBatches = session?.totalBatches ?? completedBatches;
        if (mounted) {
          ref.read(lastTranslationRunStatsProvider.notifier).state =
              TranslationRunStats(
            duration: duration,
            sentTokens: totalSentTokens,
            receivedTokens: totalReceivedTokens,
            completedBatches: completedBatches,
            totalBatches: totalBatches,
            wasStopped: true,
          );
          state = TranslationState.completed(
            totalBatches: completedBatches,
            totalTime: duration,
          );
        }
      } else {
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
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before resuming translation.');
      return;
    }
    
    try {
      state =
          const TranslationState.loading(message: 'Resuming translation...');

      final startUsecase = ref.read(startTranslationUsecaseProvider);
      if (startUsecase == null) {
        state = const TranslationState.error(message: 'No AI model selected. Please select a model before resuming translation.');
        return;
      }
      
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
    // Cancel all in-flight AI requests
    for (final token in _cancelTokens.values) {
      token.cancel('user cancelled');
    }
    _cancelTokens.clear();

    progressTracker.cancel();
    if (mounted) {
      state = const TranslationState.loading(message: 'Stopping translation...');
    }
  }

  /// Export the completed translation
  Future<void> exportTranslation({
    required String outputPath,
  }) async {
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before exporting.');
      return;
    }
    
    // Get book ID - either from current session or calculate from epub path
    String? bookId;
    String? epubPath;

    if (progressTracker.currentSession != null) {
      // Use session's book ID if available
      bookId = progressTracker.currentSession!.sessionId;
    } else {
      // Calculate book ID from epub path for partial exports
      epubPath = ref.read(epubPathProvider);
      if (epubPath != null) {
        final normalizedPath = epubPath.toLowerCase();
        var hash = 5381;
        for (var i = 0; i < normalizedPath.length; i++) {
          hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i);
        }
        bookId = hash.abs().toString();
      }
    }

    if (bookId == null) {
      throw Exception('No book ID available for export');
    }

    try {
      state =
          const TranslationState.loading(message: 'Exporting translation...');

      final exportUsecase = ref.read(exportTranslationUsecaseProvider);
      final repository = ref.read(translationRepositoryProvider);

      // Get epub path from metadata if not already available
      if (epubPath == null) {
        final metadata = await repository.getBookMetadata(bookId);
        epubPath = metadata?.epubPath;
      }

      // Load the original EPUB as source book only if the input was an EPUB
      // (needed for cover/images).  Non-EPUB sources (e.g. Syosetu HTML)
      // export without a source book.
      final isEpubSource =
          epubPath != null && epubPath.toLowerCase().endsWith('.epub');
      final sourceBook =
          isEpubSource ? await orchestrator!.loadEpubBook(epubPath) : null;

      await exportUsecase.exportAsEpub(
        bookId: bookId,
        outputPath: outputPath,
        sourceBook: sourceBook,
      );

      // Only show completion state if we had a session (full export)
      // For partial exports, stay in idle state
      if (progressTracker.currentSession != null) {
        final metrics = await progressTracker.getSessionMetrics(repository);
        if (mounted) {
          state = TranslationState.completed(
            totalBatches: metrics.totalBatches,
            totalTime: metrics.totalTime,
          );
        }
      } else {
        if (mounted) {
          state = const TranslationState.idle();
        }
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

  Future<void> resetMetadataTranslation(String bookId) async {
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset metadata translation
      await repository.resetMetadataTranslation(bookId);

      // Reset translation state to idle
      state = const TranslationState.idle();

      // Invalidate providers so chapter_selection_widget immediately reflects the status change
      ref.invalidate(translatedChaptersProvider(bookId));
      ref.invalidate(translatedBatchesProvider(bookId));

      AppLogger().i('Reset metadata translation for book $bookId');
    } catch (e) {
      AppLogger().e('Failed to reset metadata translation', error: e);
      throw Exception('Failed to reset metadata: $e');
    }
  }

  /// Reset translations for multiple chapters
  Future<void> resetChaptersTranslation(
      String bookId, List<int> chapterIndices) async {
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetChaptersTranslation(bookId, chapterIndices);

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
