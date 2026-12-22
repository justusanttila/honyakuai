import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../ai/domain/services/ai_service.dart';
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

/// One book whose details are being translated, or wait to be.
class BookDetailsJob {
  const BookDetailsJob({
    required this.bookId,
    required this.title,
    this.stage = BookDetailsStage.waiting,
    this.phase,
    this.error,
  });

  final String bookId;
  final String title;
  final BookDetailsStage stage;

  /// What the model is doing, once it was asked.
  final GenerationPhase? phase;
  final String? error;

  bool get busy => stage != BookDetailsStage.failed;

  /// What it is doing, in a few words.
  String get activity => switch ((stage, phase)) {
    (BookDetailsStage.failed, _) => 'Not translated',
    (BookDetailsStage.waiting, _) => 'Waiting for another book\'s details',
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
    stage: stage ?? this.stage,
    phase: phase ?? this.phase,
    error: error ?? this.error,
  );
}

/// The book details being translated, in the order they were asked for.
/// They run apart from the book page, one book at a time, so leaving the
/// page and coming back shows the same work instead of offering to start it
/// again.
final bookDetailsJobsProvider =
    StateNotifierProvider<BookDetailsJobs, List<BookDetailsJob>>(
      BookDetailsJobs.new,
    );

/// Book [bookId]'s place in [bookDetailsJobsProvider], or null.
final bookDetailsJobProvider = Provider.family<BookDetailsJob?, String>(
  (ref, bookId) => ref
      .watch(bookDetailsJobsProvider)
      .where((job) => job.bookId == bookId)
      .firstOrNull,
);

class BookDetailsJobs extends StateNotifier<List<BookDetailsJob>> {
  BookDetailsJobs(this._ref) : super(const []);

  final Ref _ref;
  Future<void>? _working;
  CancelToken? _cancel;

  /// Translates the details of book [bookId], after those asked for
  /// before. Returns false when that is going on already.
  bool start(String bookId, {required String title}) {
    if (state.any((job) => job.bookId == bookId && job.busy)) return false;
    state = [
      for (final job in state)
        if (job.bookId != bookId) job,
      BookDetailsJob(bookId: bookId, title: title),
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
    while (mounted) {
      final next = state
          .where((job) => job.stage == BookDetailsStage.waiting)
          .firstOrNull;
      if (next == null) return;
      await _run(next.bookId);
    }
  }

  Future<void> _run(String bookId) async {
    final cancel = _cancel = CancelToken();
    _update(bookId, (job) => job._with(stage: BookDetailsStage.running));
    try {
      final ai = _ref.read(aiServiceProvider);
      if (ai == null) throw StateError('No model is chosen in Settings.');
      await withGenerationProgress(
        (phase, _, _) {
          if (cancel.isCancelled) return;
          _update(
            bookId,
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
            ),
      );
      if (!mounted || cancel.isCancelled) return;
      state = [
        for (final job in state)
          if (job.bookId != bookId) job,
      ];
      // The chapter list shows the titles it read when it loaded.
      _ref.read(bookStructureRevisionProvider.notifier).state++;
    } catch (e, st) {
      if (cancel.isCancelled) return;
      AppLogger().w(
        'Could not translate the details of $bookId',
        error: e,
        stackTrace: st,
      );
      _update(
        bookId,
        (job) => job._with(
          stage: BookDetailsStage.failed,
          error: e is StateError ? e.message : '$e',
        ),
      );
    } finally {
      if (identical(_cancel, cancel)) _cancel = null;
    }
  }

  void _update(String bookId, BookDetailsJob Function(BookDetailsJob) change) {
    if (!mounted) return;
    var changed = false;
    final next = [
      for (final job in state)
        if (job.bookId == bookId) change(job) else job,
    ];
    for (var i = 0; i < next.length; i++) {
      changed |= !identical(next[i], state[i]);
    }
    if (changed) state = next;
  }
}
