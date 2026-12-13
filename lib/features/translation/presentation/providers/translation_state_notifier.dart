part of 'translation_state_provider.dart';

class TranslationStateNotifier extends StateNotifier<TranslationState> {
  final Ref ref;
  /// The orchestrator for a new run, built from the current model settings.
  /// Each run reads it once at its start and keeps it, so changing the model
  /// or refreshing the model list mid-run neither stops nor rebuilds the run.
  TranslationOrchestrator? get orchestrator =>
      _orchestrator ?? ref.read(translationOrchestratorProvider);
  final TranslationOrchestrator? _orchestrator;
  final TranslationProgressTracker progressTracker;

  static const int _maxBatchAttempts = 3; // Initial try + 2 retries.

  /// Waits before retrying a batch whose request failed in a way that
  /// passes (see [ProviderTemporaryError]), about four minutes in all.
  static const _temporaryErrorWaits = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
    Duration(seconds: 120),
  ];

  // Store cancel tokens for in-flight batches
  final Map<String, CancelToken> _cancelTokens = {};

  DateTime? _lastActivityUpdate;

  /// How far into the running batch its streamed translation is, learned
  /// over the run.
  BatchProgressEstimator _estimator = BatchProgressEstimator();

  /// The run's progress by the expected tokens of its batches.
  RunProgress _progress = RunProgress(const []);

  /// Answer tokens the running batch's latest attempt wrote, for the
  /// thinking and writing in the finished run's card.
  int _attemptWritten = 0;

  /// Starts measuring the bar for [batches], the run's batches in order.
  void _beginRunProgress(String bookId, List<TranslationBatch> batches) {
    final progress = RunProgress([
      for (final b in batches) b.batchIndex ?? b.id,
    ]);
    _progress = progress;
    unawaited(
      ref
          .read(batchEstimatesProvider(bookId).future)
          .then((estimates) {
            progress.estimates = estimates;
          })
          .catchError((Object e, StackTrace st) {
            AppLogger().w(
              'Could not measure the batches of $bookId for the progress bar',
              error: e,
              stackTrace: st,
            );
          }),
    );
  }

  /// The running batch's share so far; never goes back, even when a retry
  /// starts its answer again.
  double _batchShare = 0;

  /// Translated characters in the latest request's answer.
  int _requestTranslated = 0;

  /// Starts the bar's movement within [batch].
  void _beginBatchProgress(TranslationBatch batch) {
    _progress.running = batch.batchIndex ?? batch.id;
    _batchShare = 0;
    _requestTranslated = 0;
    _batchStarted = DateTime.now();
    // Some providers (Venice, for one) send a tool call's text only once it
    // is complete, so no streamed piece moves the bar; a clock does instead.
    _batchClock?.cancel();
    _batchClock = Timer.periodic(const Duration(seconds: 1), (_) {
      final running = mounted &&
          state.maybeWhen(translating: (_, _, _, _, _) => true, orElse: () => false);
      if (!running || _batchStarted == null) {
        _stopBatchClock();
        return;
      }
      if (_requestTranslated == 0) _reportBatchShare();
    });
  }

  /// When the running batch started, for [_batchClock].
  DateTime? _batchStarted;

  /// Moves the bar by time while nothing streams; see [_beginBatchProgress].
  Timer? _batchClock;

  void _stopBatchClock() {
    _batchClock?.cancel();
    _batchClock = null;
    _batchStarted = null;
  }

  /// Teaches the estimate how long the finished batch's translation was
  /// and how long it took.
  void _finishBatchProgress() {
    _estimator.record(_progress.expected, _requestTranslated);
    final started = _batchStarted;
    if (started != null) {
      _estimator.recordDuration(
        _progress.expected,
        DateTime.now().difference(started),
      );
    }
    _stopBatchClock();
    _batchShare = 0;
  }

  @override
  void dispose() {
    _stopBatchClock();
    super.dispose();
  }

  /// Moves the bar within the running batch as its translation streams in.
  /// Batch boundaries stay where they were: the batch's share is capped
  /// below its end ([BatchProgressEstimator.cap]).
  void _reportBatchShare() {
    final started = _batchStarted;
    final share = _requestTranslated > 0
        ? _estimator.share(_progress.expected, _requestTranslated)
        : started == null
        ? 0.0
        : _estimator.timeShare(
            _progress.expected,
            DateTime.now().difference(started),
          );
    if (share <= _batchShare) return;
    _batchShare = share;
    final session = progressTracker.currentSession;
    if (session == null || session.totalBatches <= 0) return;
    final current = state;
    current.maybeWhen(
      translating: (done, total, chapter, _, elapsed) {
        state = TranslationState.translating(
          current: done,
          total: total,
          currentChapter: chapter,
          progressPercent: _progress.percent(share),
          elapsedTime: session.elapsedTime,
        );
      },
      orElse: () {},
    );
  }

  /// Shows what the running request is doing. Writing progress arrives with
  /// every streamed piece, so it is passed on at most a few times a second.
  void _reportActivity(
    GenerationPhase phase,
    int characters,
    int translatedCharacters,
  ) {
    if (!mounted) return;
    _requestTranslated = translatedCharacters;
    final notifier = ref.read(generationActivityProvider.notifier);
    final current = notifier.state;
    final now = DateTime.now();
    if (current != null && current.phase == phase) {
      final last = _lastActivityUpdate;
      if (last != null && now.difference(last).inMilliseconds < 250) return;
      notifier.state = GenerationActivity(
        phase: phase,
        characters: characters,
        since: current.since,
      );
      _reportBatchShare();
    } else {
      notifier.state = GenerationActivity(
        phase: phase,
        characters: characters,
        since: now,
      );
    }
    _lastActivityUpdate = now;
  }

  /// How book [bookId] is split now, from the Max batch size setting.
  Future<BatchMeasure> _batchMeasure(String bookId) => batchMeasureForBook(
    ref.read(translationRepositoryProvider).db,
    bookId,
    settings: ref.read(translationContextSettingsProvider),
    targetLanguage: ref.read(targetLanguageProvider),
  );

  /// Splits book [bookId]'s untranslated batches again for the Max batch
  /// size setting now (see [BatchResplit]), unless it is being translated.
  /// The chapter list reloads when anything changed.
  Future<void> resplitUntranslated(String bookId) async {
    if (ref.read(activeRunProvider)?.bookId == bookId) return;
    await _resplit(bookId);
  }

  /// [resplitUntranslated] for a book not being translated. A failure
  /// leaves the batches as they were and is only logged: the book still
  /// translates.
  Future<void> _resplit(String bookId) async {
    try {
      final result = await BatchResplit(
        ref.read(databaseProvider),
      ).run(bookId, await _batchMeasure(bookId));
      if (!mounted || !result.changed) return;
      clearFailedBatches(bookId, result.rewritten);
      ref.read(bookStructureRevisionProvider.notifier).state++;
    } catch (e, st) {
      AppLogger().w(
        'Could not split the untranslated batches of $bookId again',
        error: e,
        stackTrace: st,
      );
    }
  }

  void _clearActivity() {
    if (!mounted) return;
    ref.read(generationActivityProvider.notifier).state = null;
  }

  TranslationStateNotifier({
    required this.ref,
    TranslationOrchestrator? orchestrator,
    required this.progressTracker,
  }) : _orchestrator = orchestrator,
       super(const TranslationState.idle());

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
            (sum, ch) => sum + ch.htmlContent.length,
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

  /// Translates the chosen chapters of the book at [epubPath], and
  /// completes when the run has ended.
  ///
  /// [allChapters] takes every chapter of the book, and [skipTranslated]
  /// leaves out batches that are already translated instead of translating
  /// them again (as a queued book does). Only one run goes at a time: a call
  /// while one runs does nothing.
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    required bool translateMetadata,
    Set<int>? onlyBatchIds,
    bool allChapters = false,
    bool skipTranslated = false,
  }) async {
    if (ref.read(isTranslatingProvider)) return;
    _stopRequested = false;
    ref.read(lastRunBookIdProvider.notifier).state = _generateBookId(epubPath);
    try {
      await _translate(
        epubPath: epubPath,
        yamlPath: yamlPath,
        selectedChapterIndices: selectedChapterIndices,
        translateMetadata: translateMetadata,
        onlyBatchIds: onlyBatchIds,
        wholeBook: allChapters,
        skipTranslated: skipTranslated,
      );
    } finally {
      ref.read(activeRunProvider.notifier).state = null;
      if (ref.read(isTranslatingProvider)) {
        ref.read(isTranslatingProvider.notifier).state = false;
      }
    }
  }

  /// Marks [batchIndex] of the running book as done with, so it can be
  /// edited again.
  void _releaseBatch(int? batchIndex) {
    final run = ref.read(activeRunProvider);
    final pending = run?.pendingBatches;
    if (run == null || pending == null || batchIndex == null) return;
    ref.read(activeRunProvider.notifier).state = run.copyWith(
      pendingBatches: {...pending}..remove(batchIndex),
    );
  }

  /// Refuses to change [bookId] while the run is translating it.
  void _requireNotRunning(String bookId) {
    if (ref.read(activeRunProvider)?.bookId == bookId) {
      throw const BookBusyException(
        'This book is being translated right now. Wait for the run to '
        'finish, or stop it first.',
      );
    }
  }

  /// Shows nothing on the run panel, unless a run is going: changing
  /// another book must not hide the run's progress.
  void _idleUnlessRunning() {
    if (!ref.read(isTranslatingProvider)) {
      state = const TranslationState.idle();
    }
  }

  /// Downloads a synced web novel's Japanese from its site when this
  /// device doesn't have it yet (sync leaves it on the device that
  /// imported the novel). Shows an error and returns false when some
  /// chapters still have none.
  Future<bool> _haveSource(String bookId) async {
    final refill = WebNovelSourceRefill(
      db: ref.read(databaseProvider),
      importer: ref.read(syosetuImporterFactoryProvider),
    );
    if (!await refill.needsSource(bookId)) return true;
    state = const TranslationState.loading(
      message: 'Downloading the Japanese from the site...',
    );
    String? reason;
    try {
      final result = await refill.run(bookId);
      if (result.missing > 0) {
        reason =
            '${result.missing} chapters could not be found on the site, '
            'so there is no Japanese to translate.';
      }
    } on Object catch (error) {
      reason = 'Could not download the Japanese from the site: $error';
    }
    if (reason == null) return true;
    state = TranslationState.error(message: reason);
    ref.read(isTranslatingProvider.notifier).state = false;
    return false;
  }

  /// Closes the finished or failed run's report.
  void dismissReport() => _idleUnlessRunning();

  Future<void> _translate({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    required bool translateMetadata,
    Set<int>? onlyBatchIds,
    required bool wholeBook,
    required bool skipTranslated,
  }) async {
    final orchestrator = this.orchestrator;
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before starting translation.');
      return;
    }

    // New run starts: clear any previous summary card metrics.
    ref.read(lastTranslationRunStatsProvider.notifier).state = null;

    var totalSentTokens = 0;
    var totalReceivedTokens = 0;
    var totalWrittenTokens = 0;
    final failures = <BatchFailure>[];
    final unfinished = <BatchFailure>[];
    String? haltReason;
    final runBookId = _generateBookId(epubPath);
    String? runTitle;

    try {
      // Resolve the input parser for this file. A stored book whose file
      // is gone keeps the kind it was added as; it runs from the database.
      final storedStyle = (await ref
              .read(translationRepositoryProvider)
              .getBook(runBookId))
          ?.inputStyle;
      final parser =
          InputStyleRegistry.findForFile(epubPath) ??
          (storedStyle == null
              ? null
              : InputStyleRegistry.findById(storedStyle));
      if (parser == null) {
        state = const TranslationState.error(
          message: 'Unsupported file format. '
              'Please select an EPUB or Syosetu HTML file.',
        );
        ref.read(isTranslatingProvider.notifier).state = false;
        return;
      }

      state = TranslationState.loading(
        message: 'Loading ${parser.displayName}...',
      );
      ref.read(isTranslatingProvider.notifier).state = true;

      // Generate book ID from source path (deterministic hash).
      final bookId = runBookId;
      ref.read(activeRunProvider.notifier).state = ActiveRun(
        bookId: bookId,
        epubPath: epubPath,
      );
      final translationRepo = ref.read(translationRepositoryProvider);
      if (!await _haveSource(bookId)) return;
      // A retry translates the batches that failed, by their numbers.
      if (onlyBatchIds == null) await _resplit(bookId);
      final existingBatches = await translationRepo.getBatchesForBook(bookId);

      // The run keeps to the book's own project, whichever project is open
      // while it runs.
      final storedBook = await translationRepo.getBook(bookId);
      final projectId =
          storedBook?.projectId ?? ref.read(currentProjectIdProvider);
      final storedTitle = storedBook?.translatedTitle;
      runTitle = storedTitle != null && storedTitle.isNotEmpty
          ? storedTitle
          : storedBook?.title;
      ref.read(activeRunProvider.notifier).state = ref
          .read(activeRunProvider)
          ?.copyWith(projectId: projectId, title: runTitle);

      // Load title and author. For first-time EPUB imports, preprocess in an
      // isolate to avoid blocking the UI thread.
      Map<String, String> bookMetadata;
      List<TranslatableChapter>? preprocessedChapters;
      List<TranslationBatch>? preprocessedBatches;

      if (parser.id == 'epub') {
        if (existingBatches.isEmpty) {
          state = const TranslationState.loading(
            message: 'Preprocessing EPUB in background isolate...',
          );
          final preprocessed = await orchestrator.preprocessEpubForTranslation(
            epubPath,
            oneChapterPerContentBatch: false,
            measure: await _batchMeasure(bookId),
          );
          bookMetadata = preprocessed.metadata;
          preprocessedChapters = preprocessed.chapters;
          preprocessedBatches = preprocessed.batches;
        } else {
          final existingBook = await translationRepo.getBook(bookId);
          if (existingBook != null) {
            bookMetadata = {
              'title': existingBook.title,
              'author': existingBook.author ?? 'Unknown Author',
            };
          } else {
            final epubBook = await orchestrator.loadEpubBook(epubPath);
            bookMetadata = orchestrator.extractMetadata(epubBook);
          }
        }
      } else {
        // A stored book runs from the database; its file may be gone.
        final existingBook = existingBatches.isEmpty
            ? null
            : await translationRepo.getBook(bookId);
        if (existingBook != null) {
          bookMetadata = {
            'title': existingBook.title,
            'author': existingBook.author ?? 'Unknown Author',
          };
        } else {
          final parseResult = await parser.parse(epubPath);
          bookMetadata = {
            'title': parseResult.title,
            'author': parseResult.author,
          };
        }
      }

      final bookTitle = bookMetadata['title']!;
      final author = bookMetadata['author']!;
      if (runTitle == null) {
        runTitle = bookTitle;
        ref.read(activeRunProvider.notifier).state = ref
            .read(activeRunProvider)
            ?.copyWith(title: runTitle);
      }

      // Use the StartTranslationUsecase
      final startUsecase = ref.read(startTranslationUsecaseProvider);
      if (startUsecase == null) {
        state = const TranslationState.error(message: 'No AI model selected. Please select a model before starting translation.');
        return;
      }
      final targetLanguage = ref.read(targetLanguageProvider);
      final session = await startUsecase.execute(
        bookId: bookId,
        bookTitle: bookTitle,
        author: author,
        epubPath: epubPath,
        // The book keeps the language it was added with.
        sourceLanguage: Languages.unknown,
        targetLanguage: targetLanguage,
        selectedChapterIndices: selectedChapterIndices,
      );

      progressTracker.setSession(session);
      // Stop was pressed while the book was being prepared.
      if (_stopRequested) progressTracker.cancel();
      ref.read(translationSessionProvider.notifier).state = session;
      _estimator = BatchProgressEstimator(
        tokensPerCharacter: BatchMeasure.tokensPerCharacter(
          (await languagesOfBook(
            ref.read(databaseProvider),
            bookId,
            targetLanguage,
          )).target.script,
        ),
      );

      // Load glossary
      final glossary = <GlossaryEntry>[];
      if (yamlPath != null && projectId == ref.read(currentProjectIdProvider)) {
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
      glossary.addAll(
        await glossaryRepo.fetchGlossary(projectId: projectId),
      );

      List<TranslatableChapter> allChapters;
      Map<int, int> chapterIdMap;
      List<TranslationBatch> allBatches;

      if (existingBatches.isEmpty) {
        // Book not parsed yet – parse the source file and save to database.
        AppLogger().i('Book not found in database, parsing input file...');

        if (preprocessedChapters != null && preprocessedBatches != null) {
          allChapters = preprocessedChapters;
          allBatches = preprocessedBatches;
        } else {
          // Non-EPUB path: re-use the earlier parse (avoids double read)
          final parseResult = await parser.parse(epubPath);
          allChapters = parseResult.chapters;

          allBatches = await EpubBatchBuilder().buildTranslationBatches(
            allPages: allChapters,
            bookTitle: bookTitle,
            bookAuthor: author,
            oneChapterPerContentBatch: parser.id == 'syosetu_html',
            measure: await _batchMeasure(bookId),
          );
        }

        // Save all chapters to database on initial load and get chapter ID mapping
        chapterIdMap = await orchestrator.saveChaptersToDatabase(
          bookId: bookId,
          chapters: allChapters,
          bookMetadata: bookMetadata,
        );

        // Save batches to database with chapter mappings
        await orchestrator.saveBatchesToDatabase(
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
        allBatches = await _reconstructBatchesFromDatabase(
          bookId,
          allChapters,
          translationRepo,
        );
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
      final chapterIndicesSet = wholeBook
          ? {
              for (final batch in allBatches)
                if (batch.batchType != 'metadata')
                  ...batch.getChapterIndices(),
            }
          : selectedChapterIndices.toSet();
      AppLogger().i('Grouping batches for ${chapterIndicesSet.length} selected chapters: $chapterIndicesSet');

      // First, add the metadata batch if requested and not already translated
      if (translateMetadata) {
        final metadataBatch = allBatches
            .where((batch) => batch.batchType == 'metadata')
            .firstOrNull;
        if (metadataBatch != null) {
          // Check if metadata batch is already translated
          final translationRepo = ref.read(translationRepositoryProvider);
          final dbMetadataBatch = await translationRepo.getBatchByBookAndIndex(
            bookId,
            metadataBatch.batchIndex!,
          );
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

      // A retry translates only the batches that failed, not the other
      // parts of their chapters.
      if (onlyBatchIds != null) {
        selectedBatches.removeWhere((b) => !onlyBatchIds.contains(b.id));
      }

      // Keep only failed or untranslated batches for this run.
      final failedBatchIds = ref.read(failedBatchIndicesProvider(bookId));
      final eligibleBatches = <TranslationBatch>[];
      for (final batch in selectedBatches) {
        final batchIndex = batch.batchIndex ?? batch.id;
        final dbBatch = await translationRepo.getBatchByBookAndIndex(
          bookId,
          batchIndex,
        );
        final isFailed = failedBatchIds.contains(batch.id);
        final isUntranslated = dbBatch == null || !dbBatch.isTranslated;

        if (isFailed || isUntranslated) {
          eligibleBatches.add(batch);
        } else if (skipTranslated) {
          continue;
        } else {
          // Batch is already translated, but the user explicitly selected it
          // for retranslation. Reset its status so the translation loop will
          // process it again.
          await translationRepo.resetBatchTranslationById(dbBatch.id);
          eligibleBatches.add(batch);
          AppLogger().i(
            'Resetting already-translated batch for retranslation: ${batch.label}',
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
      _beginRunProgress(bookId, selectedBatches);

      // From here on only the batches this run will translate are busy;
      // the rest of the book can be reviewed and edited.
      ref.read(activeRunProvider.notifier).state = ref
          .read(activeRunProvider)
          ?.copyWith(
            pendingBatches: {
              for (final b in selectedBatches) b.batchIndex ?? b.id,
            },
          );

      if (selectedBatches.isEmpty) {
        AppLogger().i('No batches selected for translation');
        if (mounted) {
          ref.read(lastTranslationRunStatsProvider.notifier).state =
              TranslationRunStats(
                duration: session.elapsedTime,
                sentTokens: totalSentTokens,
                receivedTokens: totalReceivedTokens,
                writtenTokens: totalWrittenTokens,
                completedBatches: 0,
                totalBatches: 0,
                wasStopped: false,
                epubPath: epubPath,
                bookId: bookId,
                bookTitle: runTitle,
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
      for (final (batchNumber, batch) in selectedBatches.indexed) {
        if (haltReason != null) {
          unfinished.addAll([
            for (final rest in selectedBatches.skip(batchNumber))
              BatchFailure(
                label: rest.label,
                message: 'Not started.',
                batchId: rest.id,
                chapterIndices: rest.getChapterIndices(),
                isMetadata: rest.batchType == 'metadata',
              ),
          ]);
          break;
        }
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
          _progress.done.add(batch.batchIndex ?? batch.id);
          _releaseBatch(batch.batchIndex);
          continue;
        }

        // Update progress
        AppLogger().i('Batch ${batch.label} starting');
        ref.read(activeRunProvider.notifier).state = ref
            .read(activeRunProvider)
            ?.copyWith(currentBatch: batch.batchIndex ?? batch.id);
        progressTracker.updateProgress(batch.id, batch.label);
        if (mounted) {
          state = TranslationState.translating(
            current: progressTracker.completedBatches,
            total: session.totalBatches,
            currentChapter: batch.label,
            progressPercent: _progress.percent(0),
            elapsedTime: session.elapsedTime,
          );
        }

        _beginBatchProgress(batch);

        // Create cancel token for this batch
        final cancelToken = CancelToken();
        _cancelTokens[batch.id.toString()] = cancelToken;

        try {
          Object? lastError;
          var succeeded = false;
          BatchTranslationResult? batchResult;

          var waits = 0;
          for (int attempt = 1; attempt <= _maxBatchAttempts; attempt++) {
            if (cancelToken.isCancelled) {
              throw DioException(
                requestOptions: RequestOptions(path: ''),
                type: DioExceptionType.cancel,
              );
            }

            try {
              _attemptWritten = 0;
              batchResult = await withGenerationProgress(
                _reportActivity,
                onWritten: (tokens) => _attemptWritten += tokens,
                () => orchestrator.translateBatch(
                  bookMetadata,
                  batch,
                  glossary,
                  bookId,
                  epubPath,
                  cancelToken,
                  ref,
                  temperature: ref.read(aiTemperatureProvider),
                  projectId: projectId,
                ),
              );
              succeeded = true;
              break;
            } catch (e) {
              if (e is DioException && e.type == DioExceptionType.cancel) {
                rethrow;
              }

              lastError = e;
              if (e is BatchChecksFailedException) {
                // Saved with its issues for review; the engine already
                // retried, so another round would only cost tokens.
                totalSentTokens += e.sentTokens;
                totalReceivedTokens += e.receivedTokens;
                totalWrittenTokens += _attemptWritten;
                AppLogger().w(e.toString());
                break;
              }
              AppLogger().e(
                'Batch translation failed (attempt $attempt/$_maxBatchAttempts): ${batch.label}',
                error: e,
              );

              if (e is ProviderFatalError) {
                // A refused key or no credit: every batch would fail alike.
                haltReason = e.message;
                break;
              }
              if (e is ProviderTemporaryError &&
                  waits >= _temporaryErrorWaits.length) {
                // Out of reach for minutes: pause the run instead of
                // failing the rest of the book batch after batch.
                haltReason =
                    'Stopped after several minutes of retrying: ${e.message}';
                break;
              }
              if (e is ProviderTemporaryError &&
                  waits < _temporaryErrorWaits.length) {
                // A dropped connection or a busy provider: wait it out
                // without using up the batch's attempts.
                final wait = _temporaryErrorWaits[waits++];
                AppLogger().i(
                  'Retrying ${batch.label} in ${wait.inSeconds} s: $e',
                );
                attempt--;
                await Future.any<void>([
                  Future<void>.delayed(wait),
                  cancelToken.whenCancel.then((_) {}),
                ]);
                continue;
              }
              final isLastAttempt = attempt >= _maxBatchAttempts;
              if (!isLastAttempt) {
                await Future<void>.delayed(Duration(milliseconds: 400 * attempt));
              }
            }
          }

          if (succeeded) {
            // Batch succeeded: clear failure marker if present.
            final failedNotifier = ref.read(failedBatchIndicesProvider(bookId).notifier);
            failedNotifier.state =
                failedNotifier.state.where((id) => id != batch.id).toSet();

            totalSentTokens += batchResult?.sentTokens ?? 0;
            totalReceivedTokens += batchResult?.receivedTokens ?? 0;
            totalWrittenTokens += _attemptWritten;

            // Invalidate providers so chapter_selection_widget immediately reflects the status change.
            ref.invalidate(translatedChaptersProvider(bookId));
            ref.invalidate(translatedBatchesProvider(bookId));

            _finishBatchProgress();

            // Increment completed batches.
            session.completedBatches++;
          } else {
            // Mark this batch as failed so the UI can highlight it.
            final failedNotifier = ref.read(failedBatchIndicesProvider(bookId).notifier);
            failedNotifier.state = {...failedNotifier.state, batch.id};

            // If this batch had old translated state, clear it so it cannot
            // remain green after a final failure.
            // A batch that failed its checks was saved as untranslated with
            // its issues, which the review screen needs.
            if (lastError is! BatchChecksFailedException &&
                dbBatch != null &&
                dbBatch.isTranslated) {
              await translationRepo.resetBatchTranslationById(dbBatch.id);
            }

            ref.invalidate(translatedChaptersProvider(bookId));
            ref.invalidate(translatedBatchesProvider(bookId));

            final reason = describeBatchFailure(lastError);
            failures.add(BatchFailure(
              label: batch.label,
              message: reason,
              batchId: batch.id,
              chapterIndices: batch.getChapterIndices(),
              isMetadata: batch.batchType == 'metadata',
            ));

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
          _clearActivity();
          _progress.done.add(batch.batchIndex ?? batch.id);
          _releaseBatch(batch.batchIndex ?? batch.id);
        }
      }

      // Get final metrics
      final metrics = await progressTracker.getSessionMetrics();
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        ref.read(lastTranslationRunStatsProvider.notifier).state = TranslationRunStats(
          duration: metrics.totalTime,
          sentTokens: totalSentTokens,
          receivedTokens: totalReceivedTokens,
          writtenTokens: totalWrittenTokens,
          completedBatches: metrics.completedBatches,
          totalBatches: metrics.totalBatches,
          wasStopped: haltReason != null,
          failures: List.unmodifiable(failures),
          haltReason: haltReason,
          unfinished: List.unmodifiable(unfinished),
          epubPath: epubPath,
          bookId: runBookId,
          bookTitle: runTitle,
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
                writtenTokens: totalWrittenTokens,
                completedBatches: completedBatches,
                totalBatches: totalBatches,
                wasStopped: true,
                failures: List.unmodifiable(failures),
                epubPath: epubPath,
                bookId: runBookId,
                bookTitle: runTitle,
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
    final orchestrator = this.orchestrator;
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before resuming translation.');
      return;
    }

    try {
      state = const TranslationState.loading(message: 'Resuming translation...');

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
            progressPercent: _progress.percent(0),
            elapsedTime: progressTracker.currentSession!.elapsedTime,
          );
        }
        ref.read(isTranslatingProvider.notifier).state = true;
      } else {
        AppLogger().e('Failed to resume translation: session not found');
        ref.read(isTranslatingProvider.notifier).state = false;
        if (mounted) {
          state = const TranslationState.error(message: 'Failed to resume translation');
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
  /// Set by Stop, so a run still being prepared (before it has a session
  /// to cancel) stops too.
  bool _stopRequested = false;

  void cancelTranslation() {
    _stopRequested = true;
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
    final orchestrator = this.orchestrator;
    if (orchestrator == null) {
      state = const TranslationState.error(message: 'No AI model selected. Please select a model before exporting.');
      return;
    }

    // Get book ID - either from current session or calculate from epub path
    String? bookId;
    String? epubPath;
    final repository = ref.read(translationRepositoryProvider);

    if (progressTracker.currentSession != null) {
      // Use session's book ID if available
      bookId = progressTracker.currentSession!.sessionId;

      // Guard against stale sessions: if no matching book row exists,
      // fall back to path-based ID resolution.
      final existingBook = await repository.getBook(bookId);
      if (existingBook == null) {
        bookId = null;
      }
    } else {
      // Calculate book ID from epub path for partial exports
      epubPath = ref.read(epubPathProvider);
      if (epubPath != null) {
        bookId = _generateBookId(epubPath);
      }
    }

    if (bookId == null) {
      epubPath ??= ref.read(epubPathProvider);
      if (epubPath != null) {
        bookId = _generateBookId(epubPath);
      }
    }

    if (bookId == null) {
      throw Exception('No book ID available for export');
    }

    try {
      state = const TranslationState.loading(message: 'Exporting translation...');

      final exportUsecase = ref.read(exportTranslationUsecaseProvider);

      // Get epub path from canonical books row if not already available.
      if (epubPath == null) {
        final book = await repository.getBook(bookId);
        epubPath = book?.epubPath;
      }

      // Load the original EPUB as source book only if the input was an EPUB
      // (needed for cover/images).  Non-EPUB sources (e.g. Syosetu HTML)
      // export without a source book.
      // Without the file, the pictures kept at import go in instead.
      final isEpubSource =
          epubPath != null &&
          epubPath.toLowerCase().endsWith('.epub') &&
          await File(epubPath).exists();
      final sourceBook = isEpubSource ? await orchestrator.loadEpubBook(epubPath) : null;
      final imageStore = ref.read(bookImageStoreProvider);
      final storedImages = sourceBook == null
          ? await imageStore.allOf(bookId)
          : const <String, Uint8List>{};
      // A web novel's pictures not downloaded yet are fetched now, so the
      // book carries them; any that fail are left out.
      if ((await imageStore.missingWebRefs(bookId)).isNotEmpty) {
        state = const TranslationState.loading(
          message: 'Downloading pictures...',
        );
        try {
          await imageStore.storeFromWeb(bookId);
        } catch (e) {
          AppLogger().w('Could not download the pictures for export: $e');
        }
        state = const TranslationState.loading(
          message: 'Exporting translation...',
        );
      }
      final webImages = await imageStore.webOf(bookId);
      final bookRow = await repository.getBook(bookId);
      final cover = bookRow == null ? null : await imageStore.coverOf(bookRow);

      await exportUsecase.exportAsEpub(
        bookId: bookId,
        outputPath: outputPath,
        sourceBook: sourceBook,
        images: storedImages,
        webImages: webImages,
        cover: cover,
      );

      // Only show completion state if we had a session (full export)
      // For partial exports, stay in idle state
      if (progressTracker.currentSession != null) {
        final metrics = await progressTracker.getSessionMetrics();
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

  /// Translates again the batches that failed in the last run, if there
  /// were any and nothing is running.
  Future<void> retryFailedBatches() async {
    final stats = ref.read(lastTranslationRunStatsProvider);
    final epubPath = stats?.epubPath;
    if (stats == null || epubPath == null || !stats.hasFailures) return;
    if (ref.read(isTranslatingProvider)) return;
    // A halted run goes on with the batches it never reached as well.
    final batches = [...stats.failures, ...stats.unfinished];
    AppLogger().i('Retrying ${batches.length} failed or unfinished batches');
    await startTranslation(
      epubPath: epubPath,
      yamlPath: null,
      selectedChapterIndices: {
        for (final failure in batches) ...failure.chapterIndices,
      }.toList(),
      translateMetadata: batches.any((f) => f.isMetadata),
      onlyBatchIds: {
        for (final failure in batches)
          if (failure.batchId != null) failure.batchId!,
      },
    );
  }

  /// Takes the failed mark off [batchIds] of [bookId], or off every batch
  /// when null, so the list shows them as ready to translate again.
  void clearFailedBatches(String bookId, [Iterable<int>? batchIds]) {
    final failed = ref.read(failedBatchIndicesProvider(bookId).notifier);
    failed.state = batchIds == null
        ? <int>{}
        : failed.state.difference(batchIds.toSet());
  }

  /// Reset translation for a single chapter
  Future<void> resetChapterTranslation(String bookId, int chapterIndex) async {
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetChapterTranslation(bookId, chapterIndex);
      await _resplit(bookId);

      // Reset translation state to idle
      _idleUnlessRunning();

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
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset metadata translation
      await repository.resetMetadataTranslation(bookId);
      clearFailedBatches(bookId, const [0]);

      // Reset translation state to idle
      _idleUnlessRunning();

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
  Future<void> resetChaptersTranslation(String bookId, List<int> chapterIndices) async {
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetChaptersTranslation(bookId, chapterIndices);
      await _resplit(bookId);

      // Reset translation state to idle
      _idleUnlessRunning();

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
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      // Reset the new schema
      await repository.resetAllTranslations(bookId);
      clearFailedBatches(bookId);
      await _resplit(bookId);

      // Reset translation state to idle
      _idleUnlessRunning();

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
