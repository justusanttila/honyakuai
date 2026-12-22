import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../translation/domain/services/translation_orchestrator.dart'
    show BookDetailsPart;
import '../../translation/presentation/providers/chapter_status_provider.dart';
import 'book_providers.dart';

enum BookDetailsStage {
  /// Another book's details go first.
  waiting,
  running,

  /// Kept until it is tried again, so the reason is there when the book is
  /// opened later.
  failed,
}

/// One part of a book's details that is being translated, or waits to be.
class BookDetailsJob {
  const BookDetailsJob({
    required this.bookId,
    required this.title,
    required this.part,
    this.stage = BookDetailsStage.waiting,
    this.phase,
    this.error,
  });

  final String bookId;
  final String title;
  final BookDetailsPart part;
  final BookDetailsStage stage;

  /// What the model is doing, once it was asked.
  final GenerationPhase? phase;
  final String? error;

  bool get busy => stage != BookDetailsStage.failed;

  /// What it is doing, in a few words.
  String get activity => switch ((stage, phase)) {
    (BookDetailsStage.failed, _) => 'Not translated',
    (BookDetailsStage.waiting, _) => 'Waiting for its turn',
    (_, null) => 'Starting',
    (_, GenerationPhase.waiting) => 'Waiting for the model',
    (_, GenerationPhase.thinking) => 'Thinking',
    (_, GenerationPhase.writing) => 'Writing',
  };

  BookDetailsJob _with({
    BookDetailsStage? stage,
    GenerationPhase? phase,
    String? error,
  }) => BookDetailsJob(
    bookId: bookId,
    title: title,
    part: part,
    stage: stage ?? this.stage,
    phase: phase ?? this.phase,
    error: error ?? this.error,
  );
}

/// The book details being translated, in the order they were asked for.
/// They run apart from the book page, one part at a time, so leaving the
/// page and coming back shows the same work instead of offering to start it
/// again.
final bookDetailsJobsProvider =
    StateNotifierProvider<BookDetailsJobs, List<BookDetailsJob>>(
      BookDetailsJobs.new,
    );

/// What stands for book [bookId] in [bookDetailsJobsProvider]: the part
/// being translated, else one that waits, else one that failed, or null.
final bookDetailsJobProvider = Provider.family<BookDetailsJob?, String>((
  ref,
  bookId,
) {
  final jobs = ref
      .watch(bookDetailsJobsProvider)
      .where((job) => job.bookId == bookId);
  return jobs.where((job) => job.busy).firstOrNull ?? jobs.firstOrNull;
});

class BookDetailsJobs extends StateNotifier<List<BookDetailsJob>> {
  BookDetailsJobs(this._ref) : super(const []);

  final Ref _ref;
  Future<void>? _working;
  CancelToken? _cancel;

  /// Translates what is missing of the [parts] of book [bookId], one
  /// after another and after those asked for before. Returns false when all
  /// of them are going on already.
  bool start(
    String bookId, {
    required String title,
    Set<BookDetailsPart> parts = const {...BookDetailsPart.values},
  }) {
    final busy = {
      for (final job in state)
        if (job.bookId == bookId && job.busy) job.part,
    };
    final asked = [
      for (final part in BookDetailsPart.values)
        if (parts.contains(part) && !busy.contains(part)) part,
    ];
    if (asked.isEmpty) return false;
    state = [
      for (final job in state)
        if (job.bookId != bookId || !asked.contains(job.part)) job,
      for (final part in asked)
        BookDetailsJob(bookId: bookId, title: title, part: part),
    ];
    _working ??= _work().whenComplete(() => _working = null);
    return true;
  }

  /// Stops the one running and forgets the others, and waits until nothing
  /// is written any more: signing out does this before the account's
  /// library closes.
  Future<void> stopAll() async {
    state = const [];
    _cancel?.cancel();
    await _working?.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  Future<void> _work() async {
    // Lets [start] return first, so its caller sees the job waiting.
    await null;
    // Held over all of them: Android doesn't let an app in the background
    // start its notification again between two.
    final hold = Object();
    try {
      while (mounted) {
        final next = state
            .where((job) => job.stage == BookDetailsStage.waiting)
            .firstOrNull;
        if (next == null) return;
        BackgroundWork.instance.hold(hold, 'Translating the book details');
        await _run(next);
      }
    } finally {
      BackgroundWork.instance.release(hold);
    }
  }

  Future<void> _run(BookDetailsJob asked) async {
    final bookId = asked.bookId;
    bool same(BookDetailsJob job) =>
        job.bookId == bookId && job.part == asked.part;
    final cancel = _cancel = CancelToken();
    _update(same, (job) => job._with(stage: BookDetailsStage.running));
    try {
      final ai = _ref.read(aiServiceProvider);
      if (ai == null) throw StateError('No model is chosen in Settings.');
      await withGenerationProgress(
        (phase, _, _) {
          if (cancel.isCancelled) return;
          _update(
            same,
            (job) => job.phase == phase ? job : job._with(phase: phase),
          );
        },
        () => _ref
            .read(bookDetailsServiceProvider)
            .translate(
              bookId,
              ai,
              targetLanguage: _ref.read(targetLanguageProvider),
              cancelToken: cancel,
              parts: {asked.part},
              announce: !state.any(
                (job) =>
                    job.bookId == bookId &&
                    job.stage == BookDetailsStage.waiting,
              ),
            ),
      );
      if (!mounted || cancel.isCancelled) return;
      state = [
        for (final job in state)
          if (!same(job)) job,
      ];
      // The chapter list shows the titles it read when it loaded.
      _ref.read(bookStructureRevisionProvider.notifier).state++;
    } catch (e, st) {
      if (cancel.isCancelled) return;
      AppLogger().w(
        'Could not translate ${asked.part.name} of $bookId',
        error: e,
        stackTrace: st,
      );
      _update(
        same,
        (job) => job._with(
          stage: BookDetailsStage.failed,
          error: e is StateError ? e.message : '$e',
        ),
      );
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void _update(
    bool Function(BookDetailsJob) which,
    BookDetailsJob Function(BookDetailsJob) change,
  ) {
    if (!mounted) return;
    var changed = false;
    final next = [
      for (final job in state)
        if (which(job)) change(job) else job,
    ];
    for (var i = 0; i < next.length; i++) {
      changed |= !identical(next[i], state[i]);
    }
    if (changed) state = next;
  }
}
