import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// One call to [_FakeRuns.startTranslation].
class _Run {
  _Run(
    this.path,
    this.chapters,
    this.allChapters,
    this.skipTranslated,
    this.automatic,
  );

  final String path;
  final List<int> chapters;
  final bool allChapters;
  final bool skipTranslated;
  final bool automatic;
  final done = Completer<TranslationRunStats?>();
}

/// Stands in for real runs: each waits until the test ends it.
class _FakeRuns extends TranslationStateNotifier {
  _FakeRuns(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker());

  final runs = <_Run>[];

  @override
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    bool translateMetadata = true,
    List<TranslationBatch>? retry,
    bool allChapters = false,
    bool skipTranslated = false,
    bool automatic = false,
  }) async {
    if (ref.read(isTranslatingProvider)) return;
    final run = _Run(
      epubPath,
      selectedChapterIndices,
      allChapters,
      skipTranslated,
      automatic,
    );
    runs.add(run);
    ref.read(lastTranslationRunStatsProvider.notifier).state = null;
    ref.read(isTranslatingProvider.notifier).state = true;
    ref.read(activeRunProvider.notifier).state = ActiveRun(
      bookId: bookIdForPath(epubPath),
      epubPath: epubPath,
    );
    final stats = await run.done.future;
    ref.read(isTranslatingProvider.notifier).state = false;
    ref.read(lastTranslationRunStatsProvider.notifier).state = stats;
    ref.read(activeRunProvider.notifier).state = null;
    state = TranslationState.completed(
      totalBatches: stats?.totalBatches ?? 0,
      totalTime: Duration.zero,
    );
  }

  @override
  void cancelTranslation() {
    final run = runs.lastOrNull;
    if (run != null && !run.done.isCompleted) {
      run.done.complete(_stats(stopped: true));
    }
  }
}

TranslationRunStats _stats({bool stopped = false, int failed = 0}) =>
    TranslationRunStats(
      duration: Duration.zero,
      sentTokens: 0,
      receivedTokens: 0,
      completedBatches: 3 - failed,
      totalBatches: 3,
      wasStopped: stopped,
      failures: [
        for (var i = 0; i < failed; i++)
          BatchFailure(
            batch: TranslationBatch.bookDetails(number: i),
            message: 'The model gave up.',
          ),
      ],
    );

/// Lets the queue's timers, database reads and file checks finish.
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late Directory dir;
  late String knight;
  late String slime;
  late SharedPreferences prefs;

  _FakeRuns runs() =>
      container.read(translationStateProvider.notifier) as _FakeRuns;
  TranslationQueueController queue() =>
      container.read(translationQueueProvider.notifier);
  List<QueueItemStatus> statuses() => [
    for (final item in container.read(translationQueueProvider).items)
      item.status,
  ];

  ProviderContainer makeContainer() {
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        translationStateProvider.overrideWith((ref) => _FakeRuns(ref)),
      ],
    );
    // Created like the app does, so it sees runs started by hand.
    c.listen(translationQueueProvider, (_, _) {});
    return c;
  }

  setUp(() async {
    BookPaths.clear();
    dir = await Directory.systemTemp.createTemp('queue_test');
    knight = '${dir.path}/knight.epub';
    slime = '${dir.path}/slime.epub';
    await File(knight).writeAsString('k');
    await File(slime).writeAsString('s');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final first = await db.projectsDao.ensureProject();
    final second = await db.projectsDao.createProject('Slime series');
    final library = ProjectLibrary(db);
    await library.addOrOpen(projectId: first, path: knight);
    await library.addOrOpen(projectId: second, path: slime);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    container = makeContainer();
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });

  test('a stored book runs without a file', () async {
    await db.seedBook('file-synced');
    await db.seedChapter('file-synced', 0, [('朝。', null)]);
    await queue().add(bookId: 'file-synced');
    await _settle();
    expect(runs().runs.single.path, missingFilePath('file-synced'));
    expect(statuses(), [QueueItemStatus.running]);
  });

  test('queued books of different projects run one after another', () async {
    await queue().add(bookId: bookIdForPath(knight), chapterIndices: [3, 1]);
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();

    expect(runs().runs, hasLength(1));
    final first = runs().runs.single;
    expect(first.path, knight);
    expect(first.chapters, [1, 3]);
    expect(first.skipTranslated, isTrue);
    expect(statuses(), [QueueItemStatus.running, QueueItemStatus.waiting]);
    expect(
      container.read(translationQueueProvider).items.last.projectName,
      'Slime series',
    );

    first.done.complete(_stats());
    await _settle();
    expect(runs().runs, hasLength(2));
    final second = runs().runs.last;
    expect(second.path, slime);
    expect(second.allChapters, isTrue);
    expect(statuses(), [QueueItemStatus.done, QueueItemStatus.running]);

    second.done.complete(_stats());
    await _settle();
    expect(statuses(), [QueueItemStatus.done, QueueItemStatus.done]);
  });

  test('a failed book is flagged and the queue goes on', () async {
    await queue().add(bookId: bookIdForPath(knight));
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();

    runs().runs.single.done.complete(_stats(failed: 1));
    await _settle();

    final items = container.read(translationQueueProvider).items;
    expect(items.first.status, QueueItemStatus.failed);
    expect(items.first.message, contains('1 of 3 batches failed'));
    expect(items.last.status, QueueItemStatus.running);

    // Tried again after the rest.
    queue().retry(items.first.id);
    runs().runs.last.done.complete(_stats());
    await _settle();
    expect(runs().runs, hasLength(3));
    expect(runs().runs.last.path, knight);
  });

  test('a book whose file is gone fails without a run', () async {
    await File(knight).delete();
    await queue().add(bookId: bookIdForPath(knight));
    await _settle();

    expect(runs().runs, isEmpty);
    final item = container.read(translationQueueProvider).items.single;
    expect(item.status, QueueItemStatus.failed);
    expect(item.message, contains('Locate file'));
  });

  test('stopping a run pauses the queue until it is resumed', () async {
    await queue().add(bookId: bookIdForPath(knight));
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();

    runs().cancelTranslation();
    await _settle();

    final state = container.read(translationQueueProvider);
    expect(state.paused, isTrue);
    expect(statuses(), [QueueItemStatus.waiting, QueueItemStatus.waiting]);
    expect(runs().runs, hasLength(1));

    queue().resume();
    await _settle();
    expect(runs().runs, hasLength(2));
    expect(runs().runs.last.path, knight);
  });

  test(
    'removing the running book stops it and goes on with the next',
    () async {
      await queue().add(bookId: bookIdForPath(knight));
      await queue().add(bookId: bookIdForPath(slime));
      await _settle();

      queue().remove(container.read(translationQueueProvider).items.first.id);
      await _settle();

      expect(container.read(translationQueueProvider).paused, isFalse);
      expect(runs().runs, hasLength(2));
      expect(runs().runs.last.path, slime);
      expect(statuses(), [QueueItemStatus.running]);
    },
  );

  test('books queued during a run started by hand wait for it', () async {
    unawaited(
      runs().startTranslation(
        epubPath: knight,
        yamlPath: null,
        selectedChapterIndices: const [0],
        translateMetadata: false,
      ),
    );
    await _settle();
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();
    expect(runs().runs, hasLength(1));
    expect(statuses(), [QueueItemStatus.waiting]);

    runs().runs.single.done.complete(_stats());
    await _settle();
    expect(runs().runs, hasLength(2));
    expect(runs().runs.last.path, slime);
  });

  test('stopping a run started by hand holds the queue', () async {
    unawaited(
      runs().startTranslation(
        epubPath: knight,
        yamlPath: null,
        selectedChapterIndices: const [0],
        translateMetadata: false,
      ),
    );
    await _settle();
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();

    runs().cancelTranslation();
    await _settle();

    expect(container.read(translationQueueProvider).paused, isTrue);
    expect(statuses(), [QueueItemStatus.waiting]);
    expect(runs().runs, hasLength(1));
  });

  test(
    'chapters translated now start a run, or wait for the one that goes',
    () async {
      final now = await queue().translateNow(
        bookId: bookIdForPath(knight),
        chapterIndices: [1],
        again: true,
      );
      await _settle();
      expect(now, (started: true, problem: null));
      // A run of its own, as Start on the Translate tab: nothing is queued.
      expect(statuses(), isEmpty);
      expect(runs().runs.single.path, knight);
      expect(runs().runs.single.skipTranslated, isFalse);

      final later = await queue().translateNow(
        bookId: bookIdForPath(knight),
        chapterIndices: [2],
        again: true,
      );
      await _settle();
      expect(later, (started: false, problem: null));
      expect(statuses(), [QueueItemStatus.waiting]);
      // Kept across a restart as one to translate again.
      final saved = QueueItem.decodeList(prefs.getString('translation_queue'));
      expect(saved.single.again, isTrue);

      runs().runs.single.done.complete(_stats());
      await _settle();
      expect(runs().runs, hasLength(2));
      expect(runs().runs.last.skipTranslated, isFalse);

      final gone = await queue().translateNow(
        bookId: 'gone',
        chapterIndices: [0],
      );
      expect(gone.problem, 'The book was deleted.');
    },
  );

  test('a chapter HonyakuAI translates by itself is marked so', () async {
    Future<void> next(int chapter) async {
      await queue().translateNow(
        bookId: bookIdForPath(knight),
        chapterIndices: [chapter],
        first: true,
        automatic: true,
      );
      await _settle();
    }

    await next(1);
    expect(runs().runs.single.automatic, isTrue);

    // Also when it waits for the run that goes, and over a restart.
    await next(2);
    final item = container.read(translationQueueProvider).items.single;
    expect(item.automatic, isTrue);
    expect(
      QueueItem.decodeList(QueueItem.encodeList([item])).single.automatic,
      isTrue,
    );
    runs().runs.last.done.complete(_stats());
    await _settle();
    expect(runs().runs, hasLength(2));
    expect(runs().runs.last.automatic, isTrue);

    // Tried again by hand, it is the user's.
    runs().runs.last.done.complete(_stats(failed: 1));
    await _settle();
    queue().retry(item.id);
    await _settle();
    expect(runs().runs, hasLength(3));
    expect(runs().runs.last.automatic, isFalse);
  });

  test('items can be reordered', () async {
    queue().pause();
    await queue().add(bookId: bookIdForPath(knight));
    await queue().add(bookId: bookIdForPath(slime));
    Iterable<String> order() =>
        container.read(translationQueueProvider).items.map((i) => i.bookId);

    queue().move(1, 0);
    expect(order(), [bookIdForPath(slime), bookIdForPath(knight)]);
    queue().move(0, 1);
    expect(order(), [bookIdForPath(knight), bookIdForPath(slime)]);
  });

  test('the queue is kept, and is paused when the app opens again', () async {
    await queue().add(bookId: bookIdForPath(knight));
    await queue().add(bookId: bookIdForPath(slime));
    await _settle();

    container.dispose();
    container = makeContainer();

    final state = container.read(translationQueueProvider);
    expect(state.paused, isTrue);
    expect(statuses(), [QueueItemStatus.waiting, QueueItemStatus.waiting]);
    await _settle();
    expect(runs().runs, isEmpty);
  });

  test('a run started by hand as a queued book is looked up goes first, and '
      'the book waits for it', () async {
    await queue().add(bookId: bookIdForPath(knight));
    while (!statuses().contains(QueueItemStatus.running)) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(runs().runs, isEmpty);
    unawaited(
      runs().startTranslation(
        epubPath: slime,
        yamlPath: null,
        selectedChapterIndices: const [0],
      ),
    );
    await _settle();
    expect(runs().runs.map((r) => r.path), [slime]);
    expect(statuses(), [QueueItemStatus.waiting]);
    runs().runs.single.done.complete(_stats());
    await _settle();
    expect(runs().runs.map((r) => r.path), [slime, knight]);
    expect(statuses(), [QueueItemStatus.running]);
  });
}
