import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// What the scripted model does with one attempt at a batch: null
/// translates it, anything else is thrown.
typedef Attempt = Object? Function(TranslationBatch batch, int attempt);

/// Translates by marking the batch translated, or fails as [attempt] says,
/// and records every attempt.
class _ScriptedOrchestrator extends TranslationOrchestrator {
  _ScriptedOrchestrator(AppDatabase db, this.attempt)
    : super(
        aiService: AIService(
          apiKey: '',
          provider: AIProvider.fakeai,
          model: 'fakeai-fast',
        ),
        translationRepository: TranslationRepository(db: db),
      );

  Attempt attempt;
  final attempts = <String>[];

  /// Runs before each attempt, to stop the run from inside it.
  void Function(TranslationBatch batch)? before;

  /// What the model does while it answers, before the attempt ends.
  Future<void> Function(TranslationBatch batch)? during;

  @override
  Future<BatchTranslationResult> translateBatch(
    TranslationBatch batch, {
    required String bookId,
    required List<GlossaryEntry> glossary,
    required Ref ref,
    CancelToken? cancelToken,
    double temperature = 0.3,
    int? projectId,
  }) async {
    attempts.add(batch.label);
    before?.call(batch);
    await during?.call(batch);
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }
    final tries = attempts.where((label) => label == batch.label).length;
    final error = attempt(batch, tries);
    if (error != null) throw error;
    final db = translationRepository.db;
    if (batch.isBookDetails) {
      await translationRepository.updateTranslatedMetadata(
        bookId,
        'Book',
        'Author',
      );
      for (final c in await translationRepository.getChaptersByBook(bookId)) {
        await translationRepository.updateChapterTranslatedTitle(c.id, 'Title');
      }
    }
    await db.paragraphsDao.saveTranslations({
      for (final part in batch.parts)
        for (final row in part.rows) row: 'New.',
    });
    return const BatchTranslationResult(sentTokens: 100, receivedTokens: 10);
  }
}

class _Run {
  _Run(this.db, this.container, this.orchestrator, this.bookId);

  final AppDatabase db;
  final ProviderContainer container;
  final _ScriptedOrchestrator orchestrator;
  final String bookId;

  TranslationStateNotifier get notifier =>
      container.read(translationStateProvider.notifier);

  TranslationRunStats get stats =>
      container.read(lastTranslationRunStatsProvider)!;

  Set<int> get failed => container.read(failedChaptersProvider(bookId));

  /// The translations of the book's three chapters.
  Future<List<List<String>>> texts() async => [
    for (var i = 0; i < 3; i++) await db.translationsOf(bookId, i),
  ];

  /// The chapters that are translated whole.
  Future<Set<int>> translated() async => {
    for (final (i, chapter) in (await texts()).indexed)
      if (chapter.every((text) => text.isNotEmpty)) i,
  };

  Future<void> markTranslated(int chapter) async {
    final counts = await db.paragraphsDao.countsOf(bookId);
    await db.paragraphsDao.saveTranslations({
      for (final row in await db.paragraphsDao.rowsOf(
        counts[chapter].chapterId,
      ))
        row.id: 'Old.',
    });
  }

  Future<void> start({
    List<int> chapters = const [0, 1, 2],
    bool metadata = false,
    List<TranslationBatch>? retry,
    bool skipTranslated = false,
  }) => notifier.startTranslation(
    epubPath: _path,
    yamlPath: null,
    selectedChapterIndices: chapters,
    translateMetadata: metadata,
    retry: retry,
    skipTranslated: skipTranslated,
  );
}

const _path = '/books/run-test.html';

/// A stored web novel of three chapters of two paragraphs, each a batch of
/// its own, and a run on it whose model does what [attempt] says.
Future<_Run> _book(Attempt attempt) async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  SharedPreferences.setMockInitialValues({});
  final orchestrator = _ScriptedOrchestrator(db, attempt);
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
      aiServiceProvider.overrideWithValue(orchestrator.aiService),
      translationStateProvider.overrideWith(
        (ref) => TranslationStateNotifier(
          ref: ref,
          orchestrator: orchestrator,
          progressTracker: TranslationProgressTracker(),
        ),
      ),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  final bookId = bookIdForPath(_path);
  await db.seedBook(bookId, title: '本');
  for (var i = 0; i < 3; i++) {
    await db.seedChapter(bookId, i, [
      ('第$i話の一行目。${'彼は静かに尋ねた。' * 30}', null),
      ('第$i話の二行目。${'雨が降った。' * 30}', null),
    ]);
  }
  await db.customStatement(
    "UPDATE books SET input_style = 'syosetu_html' WHERE id = ?",
    [bookId],
  );
  final run = _Run(db, container, orchestrator, bookId);
  expect(await run.translated(), isEmpty);
  return run;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('translates the chosen chapters\' batches in order', () async {
    final run = await _book((_, _) => null);
    await run.start(chapters: [0, 2]);

    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 3']);
    expect(await run.translated(), {0, 2});
    expect(run.stats.completedBatches, 2);
    expect(run.stats.totalBatches, 2);
    expect(run.stats.sentTokens, 200);
    expect(run.stats.failures, isEmpty);
    expect(run.stats.wasStopped, isFalse);
    expect(run.container.read(isTranslatingProvider), isFalse);
    expect(run.container.read(activeRunProvider), isNull);
  });

  test('a run adds up what its requests cost, failed attempts too', () async {
    final run = await _book(
      (batch, attempt) =>
          batch.label == 'Chapter 1' && attempt == 1 ? Exception('no') : null,
    );
    // As the AI service does after each answer.
    run.orchestrator.during = (_) async =>
        (Zone.current[generationCostZoneKey] as GenerationCost)(0.01);
    await run.start(chapters: [0, 2]);
    expect(run.orchestrator.attempts, hasLength(3));
    expect(run.stats.cost!.text, r'$0.03 ($0.015 a chapter)');
  });

  test('a run begins a conversation of its own', () async {
    final run = await _book((_, _) => null);
    final sessions = run.db.aiSessionsDao;
    const kind = TranslationSessionService.translatorKind;
    await sessions.startSession(run.bookId, kind);
    await sessions.startSession(run.bookId, 'editor');
    final found = <bool>[];
    run.orchestrator.during = (batch) async {
      found.add(await sessions.activeSession(run.bookId, kind) != null);
      await sessions.startSession(run.bookId, kind);
    };
    await run.start();

    // The one from before is gone; the batches share the new one.
    expect(found, [false, true, true]);
    expect(await sessions.activeSession(run.bookId, 'editor'), isNotNull);
  });

  test(
    'the bar moves with each paragraph written, and by nothing else',
    () async {
      final run = await _book((_, _) => null);
      final shown = <double>[];
      run.orchestrator.during = (batch) async {
        final report =
            Zone.current[generationProgressZoneKey] as GenerationProgress;
        double percent() => run.container
            .read(translationStateProvider)
            .maybeWhen(
              translating: (_, _, _, percent, _) => percent,
              orElse: () => -1,
            );
        // Reports are shown a few times a second.
        Future<void> after(GenerationPhase phase, Set<int> paragraphs) async {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          report(phase, 100, paragraphs);
          shown.add(percent());
        }

        if (batch.isBookDetails) {
          shown.add(percent());
          return;
        }
        if (batch.chapterIndices.single != 0) return;
        report(GenerationPhase.thinking, 0, const {});
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        await after(GenerationPhase.writing, const {});
        await after(GenerationPhase.writing, const {1});
        // Asked again for the second one alone.
        await after(GenerationPhase.writing, const {});
        await after(GenerationPhase.writing, const {2});
      };
      // The title, then three chapters of two paragraphs each.
      await run.start(metadata: true);

      expect(shown.take(5).map((p) => p.round()), [0, 0, 17, 17, 33]);
    },
  );

  test('the book\'s title goes first, and only while untranslated', () async {
    final run = await _book((_, _) => null);
    await run.start(chapters: [1], metadata: true);
    expect(run.orchestrator.attempts, ['Book title', 'Chapter 2']);

    run.orchestrator.attempts.clear();
    await run.start(chapters: [1], metadata: true);
    expect(run.orchestrator.attempts, ['Chapter 2']);
  });

  test('chapter titles are asked for on their own only when they did not come '
      'with the text', () async {
    final run = await _book((_, _) => null);
    await run.db.booksDao.setTranslatedTitle(run.bookId, 'Book');
    var titled = true;
    run.orchestrator.during = (batch) async {
      if (!titled) return;
      for (final part in batch.parts) {
        await run.db.chaptersDao.updateTranslatedTitle(part.chapterId, 'T');
      }
    };
    await run.start(chapters: [0, 1], metadata: true);
    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 2']);
    expect(run.stats.totalBatches, 2);

    // An answer without its title.
    titled = false;
    run.orchestrator.attempts.clear();
    await run.start(chapters: [2], metadata: true);
    expect(run.orchestrator.attempts, ['Chapter 3', 'Chapter titles']);
    expect(run.stats.completedBatches, 2);
    expect(run.stats.totalBatches, 2);
  });

  test('a translated chapter still gets the title it lacks', () async {
    final run = await _book((_, _) => null);
    await run.db.booksDao.setTranslatedTitle(run.bookId, 'Book');
    await run.markTranslated(1);
    await run.start(chapters: [1], metadata: true, skipTranslated: true);
    expect(run.orchestrator.attempts, ['Chapter titles']);
  });

  test('a chosen translated batch is translated again, unless the run skips '
      'translated ones', () async {
    final run = await _book((_, _) => null);
    await run.markTranslated(1);

    await run.start(skipTranslated: true);
    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 3']);

    run.orchestrator.attempts.clear();
    await run.start(chapters: [1]);
    expect(run.orchestrator.attempts, ['Chapter 2']);
    expect(run.stats.completedBatches, 1);
  });

  test('a chapter a run translated again can be put back with Undo', () async {
    final run = await _book((_, _) => null);
    await run.markTranslated(0);
    await run.markTranslated(1);
    // Stopped in the second chapter, after the first is done.
    run.orchestrator.before = (batch) {
      if (batch.label == 'Chapter 2') run.notifier.cancelTranslation();
    };
    await run.start(chapters: [0, 1]);
    expect(await run.db.translationsOf(run.bookId, 0), ['New.', 'New.']);
    expect(await run.db.translationsOf(run.bookId, 1), ['Old.', 'Old.']);

    final review = run.container.read(reviewRepositoryProvider);
    // The second chapter did not change, and the third had nothing before.
    final edit = (await review.watchEdits(run.bookId).first).single;
    expect(edit.description, 'Translated chapter 1 again');
    await review.undo(run.bookId, edit, const []);
    expect(await run.db.translationsOf(run.bookId, 0), ['Old.', 'Old.']);
  });

  test('a book opened without its file still translates after the file was '
      'downloaded', () async {
    final run = await _book((_, _) => null);
    addTearDown(BookPaths.clear);
    // The Japanese of a novel from another device came from its site while
    // the book was open.
    BookPaths.remember('/syosetu/downloaded.html', run.bookId);

    await run.notifier.startTranslation(
      epubPath: missingFilePath(run.bookId),
      yamlPath: null,
      selectedChapterIndices: const [0],
      translateMetadata: false,
    );
    expect(run.orchestrator.attempts, ['Chapter 1']);
    expect(await run.translated(), {0});
  });

  test(
    'of a chapter translated in part, only the rest is translated',
    () async {
      final run = await _book((_, _) => null);
      final chapter = (await run.db.paragraphsDao.countsOf(run.bookId)).first;
      final rows = await run.db.paragraphsDao.rowsOf(chapter.chapterId);
      await run.db.paragraphsDao.saveTranslations({rows.first.id: 'Old.'});

      await run.start(chapters: [0]);
      expect((await run.texts()).first, ['Old.', 'New.']);
    },
  );

  test('a retry translates only what the run left', () async {
    var fail = true;
    final run = await _book(
      (batch, _) => fail && batch.chapterIndices.single == 1
          ? IncompleteTranslationException(
              batch: batch.only({batch.parts.single.rows.last}),
              missing: const {1: 1},
            )
          : null,
    );
    await run.start();
    expect(run.failed, {1});

    fail = false;
    run.orchestrator.attempts.clear();
    await run.notifier.retryFailedBatches();
    expect(run.orchestrator.attempts, ['Chapter 2']);
    // Only the paragraph the batch was left with.
    expect((await run.texts())[1], ['', 'New.']);
    expect(run.failed, isEmpty);
  });

  test('a failing batch is tried three times, marked failed, and the run '
      'goes on', () async {
    final run = await _book(
      (batch, _) =>
          batch.chapterIndices.single == 1 ? Exception('bad answer') : null,
    );
    await run.start();

    expect(run.orchestrator.attempts, [
      'Chapter 1',
      'Chapter 2',
      'Chapter 2',
      'Chapter 2',
      'Chapter 3',
    ]);
    expect(await run.translated(), {0, 2});
    expect(run.failed, {1});
    expect(run.stats.completedBatches, 2);
    expect(run.stats.failures.single.message, 'bad answer');
    expect(run.stats.failures.single.batch.chapterIndices, {1});
    expect(run.stats.wasStopped, isFalse);
  });

  test('a batch that succeeds on a later attempt counts as done', () async {
    final run = await _book(
      (batch, attempt) => batch.chapterIndices.single == 0 && attempt < 3
          ? Exception('flaky')
          : null,
    );
    await run.start(chapters: [0]);
    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 1', 'Chapter 1']);
    expect(run.failed, isEmpty);
    expect(run.stats.completedBatches, 1);
  });

  test(
    'a translated chapter that fails again keeps its old translation',
    () async {
      final run = await _book((_, _) => Exception('down'));
      await run.markTranslated(0);
      await run.start(chapters: [0]);
      expect((await run.texts()).first, ['Old.', 'Old.']);
      expect(run.failed, {0});
    },
  );

  test('a batch that came back incomplete is not tried again, and its tokens '
      'count', () async {
    final run = await _book(
      (batch, _) => batch.chapterIndices.single == 0
          ? IncompleteTranslationException(
              batch: batch,
              missing: const {0: 2},
              reason: 'Cut off.',
              sentTokens: 40,
              receivedTokens: 4,
            )
          : null,
    );
    await run.start(chapters: [0, 1]);

    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 2']);
    expect(run.failed, {0});
    expect(run.stats.sentTokens, 140);
    expect(run.stats.receivedTokens, 14);
    expect(run.stats.failures.single.message, contains('Cut off'));
  });

  test(
    'a refused key stops the run; the rest is listed as not started',
    () async {
      final run = await _book(
        (batch, _) => batch.chapterIndices.single == 1
            ? ProviderFatalError('Key refused.')
            : null,
      );
      await run.start();

      expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 2']);
      expect(run.stats.wasStopped, isTrue);
      expect(run.stats.haltReason, 'Key refused.');
      expect(run.stats.failures.single.label, 'Chapter 2');
      expect(
        [for (final f in run.stats.unfinished) (f.label, f.message)],
        [('Chapter 3', 'Not started.')],
      );
      expect(run.stats.completedBatches, 1);
    },
  );

  test('stopping the run in a batch ends it as stopped', () async {
    final run = await _book((_, _) => null);
    run.orchestrator.before = (batch) {
      if (batch.chapterIndices.single == 1) run.notifier.cancelTranslation();
    };
    await run.start();

    expect(run.orchestrator.attempts, ['Chapter 1', 'Chapter 2']);
    expect(run.stats.wasStopped, isTrue);
    expect(run.stats.completedBatches, 1);
    expect(await run.translated(), {0});
    expect(run.container.read(isTranslatingProvider), isFalse);
  });

  test('a stopped run counts as running until its Undo is written, so another '
      'started meanwhile cannot lose its hold on the book', () async {
    final run = await _book((_, _) => null);
    for (var i = 0; i < 3; i++) {
      await run.markTranslated(i);
    }
    run.orchestrator.before = (batch) {
      if (batch.chapterIndices.single == 1) run.notifier.cancelTranslation();
    };
    final heldAtEnd = <bool>[];
    run.container.listen(isTranslatingProvider, (_, running) {
      if (running) return;
      heldAtEnd.add(run.container.read(activeRunProvider) != null);
    });
    await run.start();
    expect(heldAtEnd, [false]);
  });

  test('nothing to translate completes at once', () async {
    final run = await _book((_, _) => null);
    await run.markTranslated(0);
    await run.start(chapters: [0], skipTranslated: true);
    expect(run.orchestrator.attempts, isEmpty);
    expect(run.stats.totalBatches, 0);
  });
}
