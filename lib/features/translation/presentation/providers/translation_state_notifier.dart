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

  /// When a failed batch is tried again, and when the run stops.
  final BatchRetryPolicy retryPolicy;

  // Store cancel tokens for in-flight batches
  final Map<String, CancelToken> _cancelTokens = {};

  DateTime? _lastActivityUpdate;

  /// How far into the running batch its streamed translation is, learned
  /// over the run.
  BatchProgressEstimator _estimator = BatchProgressEstimator();

  /// The run's progress by the expected tokens of its batches.
  RunProgress _progress = RunProgress(const {});

  /// Answer tokens the running batch's latest attempt wrote, for the
  /// thinking and writing in the finished run's card.
  int _attemptWritten = 0;

  /// The running batch's share so far; never goes back, even when a retry
  /// starts its answer again.
  double _batchShare = 0;

  /// Translated characters in the latest request's answer.
  int _requestTranslated = 0;

  /// Where the bar stood in the running batch when its text began to
  /// arrive; null while none has.
  double? _waitedShare;

  /// How many times more of the running batch's text has arrived.
  int _translatedPieces = 0;

  /// Starts the bar's movement within [batch].
  void _beginBatchProgress(TranslationBatch batch) {
    _progress.running = batch.number;
    _batchShare = 0;
    _requestTranslated = 0;
    _waitedShare = null;
    _translatedPieces = 0;
    _batchStarted = DateTime.now();
    // While the model thinks nothing is written, and some providers (Venice,
    // for one) send a tool call's text only once it is complete: with no
    // streamed piece to move the bar, a clock does.
    _batchClock?.cancel();
    _batchClock = Timer.periodic(const Duration(seconds: 1), (_) {
      final running =
          mounted &&
          state.maybeWhen(
            translating: (_, _, _, _, _) => true,
            orElse: () => false,
          );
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
    if (_translatedPieces > 0) _estimator.streams = _translatedPieces > 2;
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
        ? _estimator.shareAfterWaiting(
            _waitedShare ??= _batchShare,
            _estimator.share(_progress.expected, _requestTranslated),
          )
        : started == null
        ? 0.0
        : _estimator.waitingShare(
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
    if (translatedCharacters > _requestTranslated) _translatedPieces++;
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
    } else {
      notifier.state = GenerationActivity(
        phase: phase,
        characters: characters,
        since: now,
      );
    }
    _lastActivityUpdate = now;
    _reportBatchShare();
  }

  /// How large the batches of book [bookId] may be, from the Max batch size
  /// setting.
  Future<BatchMeasure> _batchMeasure(String bookId) => batchMeasureForBook(
    ref.read(translationRepositoryProvider).db,
    bookId,
    settings: ref.read(translationContextSettingsProvider),
    targetLanguage: ref.read(targetLanguageProvider),
  );

  void _clearActivity() {
    if (!mounted) return;
    ref.read(generationActivityProvider.notifier).state = null;
  }

  TranslationStateNotifier({
    required this.ref,
    TranslationOrchestrator? orchestrator,
    required this.progressTracker,
    this.retryPolicy = const BatchRetryPolicy(),
  }) : _orchestrator = orchestrator,
       super(const TranslationState.idle());

  /// Translates the chosen chapters of the book at [epubPath], and
  /// completes when the run has ended.
  ///
  /// [allChapters] takes every chapter of the book, and [skipTranslated]
  /// leaves out chapters that are already translated instead of translating
  /// them again (as a queued book does). Of a chapter translated in part,
  /// only the rest is translated. [translateMetadata] does the titles still
  /// missing first. [retry] goes on with batches an earlier
  /// run left, and nothing else. Only one run goes at a time: a call while
  /// one runs does nothing.
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    bool translateMetadata = true,
    List<TranslationBatch>? retry,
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
        retry: retry,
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

  /// Tells what the run still has to do: only the chapters of [left] are
  /// busy, and the rest of the book can be reviewed and edited.
  void _setPending(Iterable<TranslationBatch> left, {TranslationBatch? now}) {
    ref.read(activeRunProvider.notifier).state = ref
        .read(activeRunProvider)
        ?.copyWith(
          pendingChapters: {for (final batch in left) ...batch.chapterIndices},
          currentChapters: now?.chapterIndices,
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
    required List<TranslationBatch>? retry,
    required bool wholeBook,
    required bool skipTranslated,
  }) async {
    final orchestrator = this.orchestrator;
    if (orchestrator == null) {
      state = const TranslationState.error(
        message:
            'No AI model selected. Please select a model before starting translation.',
      );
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
      final storedStyle =
          (await ref.read(translationRepositoryProvider).getBook(runBookId))
              ?.inputStyle;
      final parser =
          InputStyleRegistry.findForFile(epubPath) ??
          (storedStyle == null
              ? null
              : InputStyleRegistry.findById(storedStyle));
      if (parser == null) {
        state = const TranslationState.error(
          message:
              'Unsupported file format. '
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
      final db = translationRepo.db;
      if (!await db.paragraphsDao.bookHasChapters(bookId)) {
        AppLogger().i('$bookId is not stored yet, reading its file');
        await ref
            .read(bookStructureProvider)
            .storeFromFile(bookId: bookId, path: epubPath);
      }
      if (!await _haveSource(bookId)) return;

      // The run keeps to the book's own project, whichever project is open
      // while it runs.
      final storedBook = (await translationRepo.getBook(bookId))!;
      final projectId =
          storedBook.projectId ?? ref.read(currentProjectIdProvider);
      runTitle = storedBook.shownTitle;
      ref.read(activeRunProvider.notifier).state = ref
          .read(activeRunProvider)
          ?.copyWith(projectId: projectId, title: runTitle);
      await translationRepo.saveBook(
        bookId: bookId,
        title: storedBook.title,
        author: storedBook.author,
        // The book keeps the language it was added with.
        language: Languages.unknown,
        epubPath: epubPath,
      );

      final session = TranslationSession(sessionId: bookId, totalBatches: 0);
      progressTracker.setSession(session);
      // Stop was pressed while the book was being prepared.
      if (_stopRequested) progressTracker.cancel();
      ref.read(translationSessionProvider.notifier).state = session;
      final measure = await _batchMeasure(bookId);
      _estimator = BatchProgressEstimator(
        tokensPerCharacter: BatchMeasure.tokensPerCharacter(
          measure.languages.target.script,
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
      glossary.addAll(await glossaryRepo.fetchGlossary(projectId: projectId));

      final batches =
          retry ??
          await _plan(
            storedBook,
            measure,
            chosen: wholeBook ? null : selectedChapterIndices.toSet(),
            translateMetadata: translateMetadata,
            skipTranslated: skipTranslated,
          );
      AppLogger().i('Total batches to translate: ${batches.length}');

      // New translation run: clear previous failure markers for this book.
      ref.read(failedChaptersProvider(bookId).notifier).state = <int>{};

      // Update session with correct total batches
      session.totalBatches = batches.length;
      _progress = RunProgress({
        for (final batch in batches) batch.number: batch.answerTokens,
      });
      _setPending(batches);

      if (batches.isEmpty) {
        AppLogger().i('Nothing to translate');
        if (mounted) {
          ref
              .read(lastTranslationRunStatsProvider.notifier)
              .state = TranslationRunStats(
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
      for (final (at, batch) in batches.indexed) {
        if (haltReason != null) {
          unfinished.addAll([
            for (final rest in batches.skip(at))
              BatchFailure(batch: rest, message: 'Not started.'),
          ]);
          break;
        }
        if (progressTracker.isCancelled) {
          state = const TranslationState.idle();
          return;
        }

        // Update progress
        AppLogger().i('${batch.label} starting');
        _setPending(batches.skip(at), now: batch);
        progressTracker.updateProgress(batch.number, batch.label);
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
        _cancelTokens[batch.number.toString()] = cancelToken;

        try {
          Object? lastError;
          var succeeded = false;
          BatchTranslationResult? batchResult;

          var waits = 0;
          for (var attempt = 1; attempt <= retryPolicy.maxAttempts; attempt++) {
            if (cancelToken.isCancelled) {
              throw DioException(
                requestOptions: RequestOptions(path: ''),
                type: DioExceptionType.cancel,
              );
            }

            try {
              _attemptWritten = 0;
              // A sync round can move the book to another series while it
              // is translated: new terms go to the one it is in now.
              final series =
                  (await translationRepo.getBook(bookId))?.projectId ??
                  projectId;
              batchResult = await withGenerationProgress(
                _reportActivity,
                onWritten: (tokens) => _attemptWritten += tokens,
                () => orchestrator.translateBatch(
                  batch,
                  bookId: bookId,
                  glossary: glossary,
                  ref: ref,
                  cancelToken: cancelToken,
                  temperature: ref.read(aiTemperatureProvider),
                  projectId: series,
                ),
              );
              succeeded = true;
              break;
            } catch (e) {
              if (e is DioException && e.type == DioExceptionType.cancel) {
                rethrow;
              }

              lastError = e;
              if (e is IncompleteTranslationException) {
                totalSentTokens += e.sentTokens;
                totalReceivedTokens += e.receivedTokens;
                totalWrittenTokens += _attemptWritten;
                AppLogger().w(e.toString());
              } else {
                AppLogger().e(
                  'Batch translation failed (attempt $attempt/'
                  '${retryPolicy.maxAttempts}): ${batch.label}',
                  error: e,
                );
              }
              final step = retryPolicy.after(
                e,
                attempt: attempt,
                waitsUsed: waits,
              );
              if (step is HaltRun) {
                haltReason = step.reason;
                break;
              }
              if (step is! RetryBatch) break;
              if (!step.usesAttempt) {
                waits++;
                attempt--;
                AppLogger().i(
                  'Retrying ${batch.label} in ${step.wait.inSeconds} s: $e',
                );
              }
              await Future.any<void>([
                Future<void>.delayed(step.wait),
                cancelToken.whenCancel.then((_) {}),
              ]);
            }
          }

          if (succeeded) {
            totalSentTokens += batchResult?.sentTokens ?? 0;
            totalReceivedTokens += batchResult?.receivedTokens ?? 0;
            totalWrittenTokens += _attemptWritten;

            _finishBatchProgress();

            // Increment completed batches.
            session.completedBatches++;
          } else {
            // Show its chapters as failed. What they had of a translation
            // from before stays.
            final failed = ref.read(failedChaptersProvider(bookId).notifier);
            failed.state = {...failed.state, ...batch.chapterIndices};
            failures.add(
              BatchFailure(
                batch: lastError is IncompleteTranslationException
                    ? lastError.batch
                    : batch,
                message: describeBatchFailure(lastError),
              ),
            );

            if (lastError != null) {
              AppLogger().e(
                'Batch translation failed after ${retryPolicy.maxAttempts} attempts: ${batch.label}',
                error: lastError,
              );
            }

            // Continue with the next batch.
            continue;
          }
        } finally {
          // Always clean up cancel token.
          _cancelTokens.remove(batch.number.toString());
          _clearActivity();
          _progress.done.add(batch.number);
          _setPending(batches.skip(at + 1));
        }
      }

      // Get final metrics
      final metrics = await progressTracker.getSessionMetrics();
      ref.read(isTranslatingProvider.notifier).state = false;
      if (mounted) {
        ref
            .read(lastTranslationRunStatsProvider.notifier)
            .state = TranslationRunStats(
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
          ref
              .read(lastTranslationRunStatsProvider.notifier)
              .state = TranslationRunStats(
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

  /// The batches of a run over book [book]'s chapters [chosen], or all of
  /// them when null: first the titles still missing, the book's and those
  /// of its chapters. A run over the whole book does the synopsis and tags
  /// with them.
  Future<List<TranslationBatch>> _plan(
    Book book,
    BatchMeasure measure, {
    required Set<int>? chosen,
    required bool translateMetadata,
    required bool skipTranslated,
  }) async {
    final repository = ref.read(translationRepositoryProvider);
    final dao = repository.db.paragraphsDao;
    final details =
        translateMetadata &&
        !await repository.bookDetailsTranslated(book.id, chapters: chosen);
    return [
      if (details) TranslationBatch.bookDetails(number: 0, titlesOf: chosen),
      ...BatchPlanner(measure, oneChapterPerBatch: book.isWebNovel).plan(
        await dao.planLines(book.id),
        chosen: chosen,
        // Chosen though translated: to be translated again.
        again: skipTranslated
            ? const {}
            : {
                for (final chapter in await dao.countsOf(book.id))
                  if (chapter.isTranslated) chapter.chapterIndex,
              },
        firstNumber: details ? 1 : 0,
      ),
    ];
  }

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
      state = const TranslationState.loading(
        message: 'Stopping translation...',
      );
    }
  }

  /// Export the completed translation
  Future<void> exportTranslation({required String outputPath}) async {
    final orchestrator = this.orchestrator;
    if (orchestrator == null) {
      state = const TranslationState.error(
        message:
            'No AI model selected. Please select a model before exporting.',
      );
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
      state = const TranslationState.loading(
        message: 'Exporting translation...',
      );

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
      final sourceBook = isEpubSource
          ? await EpubReader.readBook(await File(epubPath).readAsBytes())
          : null;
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
      selectedChapterIndices: const [],
      translateMetadata: false,
      retry: [
        for (final (i, failure) in batches.indexed) failure.batch.withNumber(i),
      ],
    );
  }

  /// Takes the failed mark off the chapters [indices] of [bookId], or off
  /// every one when null, so the list shows them as ready to translate
  /// again.
  void clearFailedChapters(String bookId, [Iterable<int>? indices]) {
    final failed = ref.read(failedChaptersProvider(bookId).notifier);
    failed.state = indices == null
        ? <int>{}
        : failed.state.difference(indices.toSet());
  }

  /// Reset translation for a single chapter
  Future<void> resetChapterTranslation(String bookId, int chapterIndex) async {
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      await repository.resetChaptersTranslation(bookId, [chapterIndex]);

      // Reset translation state to idle
      _idleUnlessRunning();

      AppLogger().i('Reset translation for chapter $chapterIndex');
    } catch (e) {
      AppLogger().e('Failed to reset chapter translation', error: e);
      throw Exception('Failed to reset chapter: $e');
    }
  }

  /// Takes the translation off [part] of the book's details.
  Future<void> resetBookDetails(String bookId, BookDetailsPart part) async {
    _requireNotRunning(bookId);
    final repository = ref.read(translationRepositoryProvider);
    switch (part) {
      case BookDetailsPart.title:
        await repository.db.booksDao.clearTranslatedTitle(bookId);
      case BookDetailsPart.about:
        await repository.db.booksDao.clearTranslatedAbout(bookId);
      case BookDetailsPart.chapterTitles:
        await repository.resetChapterTitles(bookId);
    }
    clearFailedChapters(bookId, const [bookDetailsIndex]);
    // The chapter list shows the titles it read when it loaded.
    ref.read(bookStructureRevisionProvider.notifier).state++;
    AppLogger().i('Reset ${part.name} of book $bookId');
  }

  /// Reset translations for multiple chapters
  Future<void> resetChaptersTranslation(
    String bookId,
    List<int> chapterIndices,
  ) async {
    _requireNotRunning(bookId);
    try {
      final repository = ref.read(translationRepositoryProvider);

      await repository.resetChaptersTranslation(bookId, chapterIndices);

      // Reset translation state to idle
      _idleUnlessRunning();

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

      await repository.resetAllTranslations(bookId);
      clearFailedChapters(bookId);

      // Reset translation state to idle
      _idleUnlessRunning();

      AppLogger().i('Reset all translations for book $bookId');
    } catch (e) {
      AppLogger().e('Failed to reset all translations', error: e);
      throw Exception('Failed to reset all translations: $e');
    }
  }
}
