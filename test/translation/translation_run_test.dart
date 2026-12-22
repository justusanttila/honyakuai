import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:epubx/epubx.dart' show EpubBook;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart'
    hide TranslationBatch;
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/epub/domain/services/epub_pipeline_refactored.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        epubPipelineFactory: (EpubBook book) =>
            EpubPipelineRefactored(book: book),
      );

  Attempt attempt;
  final attempts = <int>[];

  /// Runs before each attempt, to stop the run from inside it.
  void Function(TranslationBatch batch)? before;

  /// What the model does while it answers, before the attempt ends.
  Future<void> Function(TranslationBatch batch)? during;

  @override
  Future<BatchTranslationResult> translateBatch(
    Map<String, String> bookMetadata,
    TranslationBatch batch,
    List<GlossaryEntry> glossary,
    String bookId,
    String filePath,
    CancelToken? cancelToken,
    Ref ref, {
    double temperature = 0.3,
    int? projectId,
  }) async {
    attempts.add(batch.batchIndex!);
    before?.call(batch);
    await during?.call(batch);
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }
    final tries = attempts.where((i) => i == batch.batchIndex).length;
    final error = attempt(batch, tries);
    if (error != null) throw error;
    await translationRepository.db.customStatement(
      "UPDATE batches SET is_translated = 1, translated_text = '<p>x</p>' "
      'WHERE book_id = ? AND batch_index = ?',
      [bookId, batch.batchIndex],
    );
    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: const [],
      sentTokens: 100,
      receivedTokens: 10,
    );
  }
}

TranslatableChapter _chapter(int i) => TranslatableChapter(
  id: 'ch_${i.toString().padLeft(3, '0')}',
  title: '第$i話',
  htmlContent: [
    for (var j = 0; j < 30; j++) '<p>第$i話の$j行目。彼は静かに尋ねた。</p>',
  ].join('\n\n'),
  pageType: 'chapter',
  sourceHref: 'ch_$i.xhtml',
);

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

  Set<int> get failed => container.read(failedBatchIndicesProvider(bookId));

  Future<Map<int, bool>> translated() async {
    final rows = await db
        .customSelect(
          'SELECT batch_index, is_translated FROM batches WHERE book_id = ? '
          'ORDER BY batch_index',
          variables: [Variable.withString(bookId)],
        )
        .get();
    return {
      for (final r in rows)
        r.read<int>('batch_index'): r.read<bool>('is_translated'),
    };
  }

  Future<void> markTranslated(int batchIndex) => db.customStatement(
    "UPDATE batches SET is_translated = 1, translated_text = '<p>old</p>' "
    'WHERE book_id = ? AND batch_index = ?',
    [bookId, batchIndex],
  );

  Future<void> start({
    List<int> chapters = const [0, 1, 2],
    bool metadata = false,
    Set<int>? onlyBatchIds,
    bool skipTranslated = false,
  }) => notifier.startTranslation(
    epubPath: _path,
    yamlPath: null,
    selectedChapterIndices: chapters,
    translateMetadata: metadata,
    onlyBatchIds: onlyBatchIds,
    skipTranslated: skipTranslated,
  );
}

const _path = '/books/run-test.html';

/// A stored book of three chapters, one content batch each (batch indices
/// 1, 2 and 3 after the metadata batch, 0), and a run on it whose model
/// does what [attempt] says.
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
  final repo = TranslationRepository(db: db);
  final chapters = [_chapter(0), _chapter(1), _chapter(2)];
  final ids = await repo.saveChaptersBulk(
    bookId: bookId,
    chapters: chapters,
    bookMetadata: {'title': '本', 'author': '作者'},
  );
  final batches = await EpubBatchBuilder().buildTranslationBatches(
    allPages: chapters,
    bookTitle: '本',
    bookAuthor: '作者',
    oneChapterPerContentBatch: true,
    measure: BatchMeasure(maxAnswerTokens: 100000),
  );
  await repo.saveBatchesBulk(
    bookId: bookId,
    batches: batches,
    chapterIdMap: ids,
  );
  await db.customStatement(
    "UPDATE books SET input_style = 'syosetu_html' WHERE id = ?",
    [bookId],
  );
  final run = _Run(db, container, orchestrator, bookId);
  expect(await run.translated(), {0: false, 1: false, 2: false, 3: false});
  return run;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('translates the chosen chapters\' batches in order', () async {
    final run = await _book((_, _) => null);
    await run.start(chapters: [0, 2]);

    expect(run.orchestrator.attempts, [1, 3]);
    expect(await run.translated(), {0: false, 1: true, 2: false, 3: true});
    expect(run.stats.completedBatches, 2);
    expect(run.stats.totalBatches, 2);
    expect(run.stats.sentTokens, 200);
    expect(run.stats.failures, isEmpty);
    expect(run.stats.wasStopped, isFalse);
    expect(run.container.read(isTranslatingProvider), isFalse);
    expect(run.container.read(activeRunProvider), isNull);
  });

  test('the bar moves within the first batch, while the model thinks and as '
      'its text streams in', () async {
    final run = await _book((_, _) => null);
    final shown = <double>[];
    run.orchestrator.during = (batch) async {
      if (batch.batchIndex != 1) return;
      final report =
          Zone.current[generationProgressZoneKey] as GenerationProgress;
      double percent() =>
          run.container
              .read(translationStateProvider)
              .maybeWhen(
                translating: (_, _, _, percent, _) => percent,
                orElse: () => -1,
              );
      report(GenerationPhase.thinking, 0, 0);
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      shown.add(percent());
      for (final characters in [50, 200, 400]) {
        // Pieces are shown a few times a second.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        report(GenerationPhase.writing, characters, characters);
        shown.add(percent());
      }
    };
    await run.start();

    expect(shown, hasLength(4));
    expect(shown.first, greaterThan(0));
    for (var i = 1; i < shown.length; i++) {
      expect(shown[i], greaterThan(shown[i - 1]), reason: '$shown');
    }
    expect(shown.last, lessThan(100 / 3));
  });

  test('the book details batch goes first when asked for, and only while '
      'untranslated', () async {
    final run = await _book((_, _) => null);
    await run.start(chapters: [1], metadata: true);
    expect(run.orchestrator.attempts, [0, 2]);

    run.orchestrator.attempts.clear();
    await run.start(chapters: [0], metadata: true);
    expect(run.orchestrator.attempts, [1]);
  });

  test('a chosen translated batch is translated again, unless the run skips '
      'translated ones', () async {
    final run = await _book((_, _) => null);
    await run.markTranslated(2);

    await run.start(skipTranslated: true);
    expect(run.orchestrator.attempts, [1, 3]);

    run.orchestrator.attempts.clear();
    await run.start(chapters: [1]);
    expect(run.orchestrator.attempts, [2]);
    expect(run.stats.completedBatches, 1);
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
    expect(run.orchestrator.attempts, [1]);
    expect((await run.translated())[1], isTrue);
  });

  test('a retry translates only the batches it names', () async {
    final run = await _book((_, _) => null);
    // A run's batches are known by their batch index.
    await run.start(onlyBatchIds: {2});
    expect(run.orchestrator.attempts, [2]);
  });

  test('a failing batch is tried three times, marked failed, and the run '
      'goes on', () async {
    final run = await _book(
      (batch, _) => batch.batchIndex! == 2 ? Exception('bad answer') : null,
    );
    await run.start();

    expect(run.orchestrator.attempts, [1, 2, 2, 2, 3]);
    expect(await run.translated(), {0: false, 1: true, 2: false, 3: true});
    expect(run.failed, {2});
    expect(run.stats.completedBatches, 2);
    expect(run.stats.failures.single.message, 'bad answer');
    expect(run.stats.failures.single.chapterIndices, [1]);
    expect(run.stats.wasStopped, isFalse);
  });

  test('a batch that succeeds on a later attempt counts as done', () async {
    final run = await _book(
      (batch, attempt) =>
          batch.batchIndex! == 1 && attempt < 3 ? Exception('flaky') : null,
    );
    await run.start(chapters: [0]);
    expect(run.orchestrator.attempts, [1, 1, 1]);
    expect(run.failed, isEmpty);
    expect(run.stats.completedBatches, 1);
  });

  test(
    'a translated batch that fails again loses its old translation',
    () async {
      final run = await _book((_, _) => Exception('down'));
      await run.markTranslated(1);
      await run.start(chapters: [0]);
      expect((await run.translated())[1], isFalse);
      expect(run.failed, {1});
    },
  );

  test('a batch that failed its checks is not tried again, and its tokens '
      'count', () async {
    final run = await _book(
      (batch, _) => batch.batchIndex! == 1
          ? BatchChecksFailedException(
              batchLabel: 'Batch 2',
              issues: [
                const TranslationIssue(
                  code: 'truncated',
                  severity: IssueSeverity.error,
                  message: 'Cut off.',
                ),
              ],
              sentTokens: 40,
              receivedTokens: 4,
            )
          : null,
    );
    await run.start(chapters: [0, 1]);

    expect(run.orchestrator.attempts, [1, 2]);
    expect(run.failed, {1});
    expect(run.stats.sentTokens, 140);
    expect(run.stats.receivedTokens, 14);
    expect(run.stats.failures.single.message, contains('Cut off'));
  });

  test(
    'a refused key stops the run; the rest is listed as not started',
    () async {
      final run = await _book(
        (batch, _) =>
            batch.batchIndex! == 2 ? ProviderFatalError('Key refused.') : null,
      );
      await run.start();

      expect(run.orchestrator.attempts, [1, 2]);
      expect(run.stats.wasStopped, isTrue);
      expect(run.stats.haltReason, 'Key refused.');
      expect(run.stats.failures.single.batchId, 2);
      expect(
        [for (final f in run.stats.unfinished) (f.batchId, f.message)],
        [(3, 'Not started.')],
      );
      expect(run.stats.completedBatches, 1);
    },
  );

  test('stopping the run in a batch ends it as stopped', () async {
    final run = await _book((_, _) => null);
    run.orchestrator.before = (batch) {
      if (batch.batchIndex! == 2) run.notifier.cancelTranslation();
    };
    await run.start();

    expect(run.orchestrator.attempts, [1, 2]);
    expect(run.stats.wasStopped, isTrue);
    expect(run.stats.completedBatches, 1);
    expect(await run.translated(), {0: false, 1: true, 2: false, 3: false});
    expect(run.container.read(isTranslatingProvider), isFalse);
  });

  test('nothing to translate completes at once', () async {
    final run = await _book((_, _) => null);
    await run.markTranslated(1);
    await run.start(chapters: [0], skipTranslated: true);
    expect(run.orchestrator.attempts, isEmpty);
    expect(run.stats.totalBatches, 0);
  });
}
