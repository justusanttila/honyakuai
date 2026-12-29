import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/work_notices.dart';
import '../../../projects/domain/project_library.dart';
import '../../domain/queue/translation_queue.dart';
import 'translation_state.dart';
import 'translation_state_provider.dart';

/// The books waiting to be translated, one after another, by the same
/// background run.
final translationQueueProvider =
    StateNotifierProvider<TranslationQueueController, TranslationQueueState>(
      (ref) => TranslationQueueController(ref),
    );

/// What came of [TranslationQueueController.translateNow]: the run
/// started, the chapters wait in the queue, or [problem] says why neither.
typedef TranslateNow = ({bool started, String? problem});

/// Runs queued books one at a time.
///
/// Whenever no translation runs and the queue isn't paused, the first
/// waiting item starts. A book started by hand runs first; the queue goes
/// on after it. A failed book is flagged and the queue moves on; stopping
/// a run by hand pauses the queue and puts that book back in line.
class TranslationQueueController extends StateNotifier<TranslationQueueState> {
  TranslationQueueController(this.ref) : super(const TranslationQueueState()) {
    _load();
    // A run started by hand ending is the queue's cue to go on.
    ref.listen<bool>(isTranslatingProvider, (was, now) {
      if (was == true && !now && !_pumping) Timer.run(_afterRunByHand);
    });
  }

  final Ref ref;

  static const _storageKey = 'translation_queue';

  bool _pumping = false;

  /// The item whose run was stopped because it was removed, so the queue
  /// goes on instead of pausing.
  String? _skipping;

  /// Counts for the notice when the queue has gone through, without the
  /// chapters HonyakuAI queued by itself: a failed run of those has its own.
  int _done = 0;
  int _failed = 0;

  final _random = Random();

  /// Goes on after a run started by hand, or holds the queue when that run
  /// was stopped, by hand or because the model can't be reached.
  void _afterRunByHand() {
    if (!mounted || _pumping || ref.read(isTranslatingProvider)) return;
    final stats = ref.read(lastTranslationRunStatsProvider);
    if (stats?.wasStopped == true && state.waiting.isNotEmpty) {
      _update(state.copyWith(paused: true));
      return;
    }
    unawaited(_pump());
  }

  void _load() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final items = [
        // An item that was running when the app closed waits again.
        for (final item in QueueItem.decodeList(prefs.getString(_storageKey)))
          item.isRunning
              ? item.copyWith(status: QueueItemStatus.waiting)
              : item,
      ];
      // Nothing starts on its own when the app opens.
      state = TranslationQueueState(
        items: items,
        paused: items.any((i) => i.isWaiting),
      );
    } catch (e) {
      AppLogger().w('Could not read the translation queue', error: e);
    }
  }

  void _update(TranslationQueueState next) {
    if (!mounted) return;
    state = next;
    try {
      ref
          .read(sharedPreferencesProvider)
          .setString(_storageKey, QueueItem.encodeList(next.items));
    } catch (e) {
      AppLogger().w('Could not save the translation queue', error: e);
    }
  }

  void _setItem(String id, QueueItem Function(QueueItem item) change) {
    _update(
      state.copyWith(
        items: [
          for (final item in state.items) item.id == id ? change(item) : item,
        ],
      ),
    );
  }

  String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(1 << 20)}';

  /// Puts a book, or [chapterIndices] of it, at the end of the queue. It
  /// starts right away when nothing else runs and the queue isn't paused.
  ///
  /// With [chapterIndices] null, every chapter not yet translated goes.
  /// With [again], chosen chapters that have a translation get a new one.
  /// With [first] it goes before the others waiting. [automatic] is for what
  /// the user didn't ask for: only its failure has a notification.
  Future<void> add({
    required String bookId,
    List<int>? chapterIndices,
    bool translateMetadata = true,
    bool again = false,
    String? chapterLabel,
    bool first = false,
    bool automatic = false,
  }) async {
    final db = ref.read(databaseProvider);
    final book = await db.booksDao.getBook(bookId);
    if (book == null) return;
    final project = book.projectId == null
        ? null
        : await db.projectsDao.getProject(book.projectId!);
    final translated = book.translatedTitle;
    final waiting = first ? state.items.indexWhere((i) => i.isWaiting) : -1;
    final at = waiting < 0 ? state.items.length : waiting;
    _update(
      state.copyWith(
        items: [
          ...state.items.take(at),
          QueueItem(
            id: _newId(),
            bookId: bookId,
            title: translated != null && translated.isNotEmpty
                ? translated
                : book.title,
            projectName: project?.name,
            chapterIndices: chapterIndices == null
                ? null
                : (chapterIndices.toSet().toList()..sort()),
            translateMetadata: translateMetadata,
            again: again,
            chapterLabel: chapterLabel,
            automatic: automatic,
          ),
          ...state.items.skip(at),
        ],
      ),
    );
    Timer.run(_pump);
  }

  /// Translates [chapterIndices] of a book as Start on its Translate tab
  /// does: the run starts now, before anything waiting here. While another
  /// run goes they wait in the queue instead, as with Add to queue, or
  /// before the others there with [first]. [automatic] is as in [add].
  Future<TranslateNow> translateNow({
    required String bookId,
    required List<int> chapterIndices,
    bool again = false,
    bool first = false,
    bool automatic = false,
  }) async {
    final problem = await _bookProblem(bookId);
    if (problem != null) return (started: false, problem: problem);
    final book = (await ref.read(databaseProvider).booksDao.getBook(bookId))!;
    final path = ProjectLibrary.pathOf(book);
    BookPaths.remember(path, book.id);
    if (ref.read(isTranslatingProvider)) {
      await add(
        bookId: bookId,
        chapterIndices: chapterIndices,
        again: again,
        first: first,
        automatic: automatic,
      );
      return (started: false, problem: null);
    }
    unawaited(
      ref
          .read(translationStateProvider.notifier)
          .startTranslation(
            epubPath: path,
            yamlPath: null,
            selectedChapterIndices: chapterIndices,
            skipTranslated: !again,
            automatic: automatic,
          ),
    );
    return (started: true, problem: null);
  }

  /// Takes an item out. A running one is stopped, and the queue goes on
  /// with the next.
  void remove(String id) {
    final item = state.items.where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    if (item.isRunning) {
      _skipping = id;
      ref.read(translationStateProvider.notifier).cancelTranslation();
    }
    _update(
      state.copyWith(items: [...state.items]..removeWhere((i) => i.id == id)),
    );
  }

  /// Moves an item from [oldIndex] to [newIndex] of [TranslationQueueState.items],
  /// as [ReorderableListView.onReorderItem] reports it: [newIndex] is the
  /// item's place once it has been taken out of its old one.
  void move(int oldIndex, int newIndex) {
    final items = [...state.items];
    if (oldIndex < 0 || oldIndex >= items.length) return;
    final item = items.removeAt(oldIndex);
    items.insert(newIndex.clamp(0, items.length), item);
    _update(state.copyWith(items: items));
  }

  /// Puts a failed item back in line. The user asked for it now, so its end
  /// is announced even if HonyakuAI had queued it by itself.
  void retry(String id) {
    _setItem(
      id,
      (item) => item.copyWith(
        status: QueueItemStatus.waiting,
        clearMessage: true,
        automatic: false,
      ),
    );
    Timer.run(_pump);
  }

  /// Removes the items that are done or failed.
  void clearFinished() {
    _update(
      state.copyWith(items: state.items.where((i) => !i.isFinished).toList()),
    );
  }

  /// Empties the queue, stopping the queued book that runs.
  void clear() {
    final running = state.running;
    if (running != null) {
      _skipping = running.id;
      ref.read(translationStateProvider.notifier).cancelTranslation();
    }
    _update(const TranslationQueueState());
  }

  /// Lets the waiting items run, starting now when nothing else runs.
  void resume() {
    _update(state.copyWith(paused: false));
    Timer.run(_pump);
  }

  /// Stops the queue after the book it is on, or, with [stopRun], at once.
  void pause({bool stopRun = false}) {
    _update(state.copyWith(paused: true));
    if (stopRun && state.running != null) {
      ref.read(translationStateProvider.notifier).cancelTranslation();
    }
  }

  /// Starts waiting items one after another until none is left, the queue
  /// is paused, or a run started elsewhere is going.
  Future<void> _pump() async {
    if (_pumping || !mounted) return;
    _pumping = true;
    var ranAny = false;
    try {
      while (mounted && !state.paused && !ref.read(isTranslatingProvider)) {
        final next = state.waiting.firstOrNull;
        if (next == null) break;
        ranAny = true;
        await _run(next);
      }
    } catch (e, st) {
      AppLogger().e('The translation queue stopped', error: e, stackTrace: st);
    } finally {
      _pumping = false;
    }
    if (ranAny && mounted && state.waiting.isEmpty && state.running == null) {
      _announceEnd();
    }
  }

  Future<void> _run(QueueItem item) async {
    _setItem(
      item.id,
      (i) => i.copyWith(status: QueueItemStatus.running, clearMessage: true),
    );

    final failure = await _bookProblem(item.bookId);
    if (failure != null) {
      _finish(item.id, QueueItemStatus.failed, failure);
      return;
    }
    final book = (await ref
        .read(databaseProvider)
        .booksDao
        .getBook(item.bookId))!;
    final path = ProjectLibrary.pathOf(book);
    BookPaths.remember(path, book.id);

    // Removed while the book was looked up: there is no run to stop.
    if (_skipping == item.id) {
      _skipping = null;
      return;
    }
    // A run started by hand meanwhile goes first.
    if (ref.read(isTranslatingProvider)) {
      _setItem(item.id, (i) => i.copyWith(status: QueueItemStatus.waiting));
      return;
    }

    final notifier = ref.read(translationStateProvider.notifier);
    await notifier.startTranslation(
      epubPath: path,
      yamlPath: null,
      selectedChapterIndices: item.chapterIndices ?? const [],
      translateMetadata: item.translateMetadata,
      allChapters: item.chapterIndices == null,
      skipTranslated: !item.again,
      automatic: item.automatic,
    );
    if (!mounted) return;

    // Removed while it ran: it's gone from the list already.
    if (_skipping == item.id) {
      _skipping = null;
      return;
    }

    final stats = ref.read(lastTranslationRunStatsProvider);
    final runState = ref.read(translationStateProvider);
    final error = runState.maybeWhen(
      error: (message, details) =>
          details == null ? message : '$message: $details',
      orElse: () => null,
    );
    if (error != null) {
      _finish(item.id, QueueItemStatus.failed, error);
    } else if (stats == null || stats.wasStopped) {
      // Stopped by hand: wait in line again, and hold the queue.
      _setItem(
        item.id,
        (i) => i.copyWith(
          status: QueueItemStatus.waiting,
          message: stats?.haltReason == null
              ? 'Stopped. Resume the queue to go on.'
              : 'Paused: ${stats!.haltReason} Resume the queue to go on.',
        ),
      );
      _update(state.copyWith(paused: true));
    } else if (stats.hasFailures) {
      final first = stats.failures.first;
      _finish(
        item.id,
        QueueItemStatus.failed,
        '${stats.failures.length} of ${stats.totalBatches} batches failed. '
        '${first.label}: ${first.message}',
      );
    } else {
      _finish(
        item.id,
        QueueItemStatus.done,
        stats.totalBatches == 0
            ? 'Nothing left to translate.'
            : '${stats.completedBatches} batches translated.',
      );
    }
  }

  /// Why book [bookId] can't be translated now, or null when it can.
  Future<String?> _bookProblem(String bookId) async {
    final db = ref.read(databaseProvider);
    final book = await db.booksDao.getBook(bookId);
    if (book == null) return 'The book was deleted.';
    if (book.downloadState != null) {
      return 'The book is only in the cloud. Open its page to download it.';
    }
    if (await ProjectLibrary.isUsable(db, ProjectLibrary.pathOf(book))) {
      return null;
    }
    return 'The book was never read from its file, which is not where it was. '
        'Use "Locate file…" in its Book settings.';
  }

  void _finish(String id, QueueItemStatus status, String message) {
    final automatic = state.items.any((i) => i.id == id && i.automatic);
    if (!automatic) {
      status == QueueItemStatus.failed ? _failed++ : _done++;
    }
    _setItem(id, (i) => i.copyWith(status: status, message: message));
  }

  void _announceEnd() {
    final done = _done;
    final failed = _failed;
    _done = 0;
    _failed = 0;
    if (done + failed == 0) return;
    unawaited(
      WorkNotices.instance.show(
        id: WorkNotices.translationQueue,
        title: failed > 0 ? 'Queue finished with errors' : 'Queue finished',
        message:
            '$done book${done == 1 ? '' : 's'} translated'
            '${failed > 0 ? ', $failed failed' : ''}.',
      ),
    );
  }
}
