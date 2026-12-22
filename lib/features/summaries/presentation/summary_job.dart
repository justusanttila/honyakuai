import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/language/book_languages.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';
import '../domain/summary_maker.dart';

/// How far making a book's missing summaries is.
class SummaryProgress {
  const SummaryProgress({
    this.running = false,
    this.done = 0,
    this.total = 0,
    this.problem,
  });

  final bool running;
  final int done;
  final int total;

  /// Why some are still missing after the last time, if they are.
  final String? problem;
}

/// The book's translated chapters, those with a summary, and the characters
/// of translation in the others.
final summaryCountsProvider = StreamProvider.autoDispose
    .family<({int translated, int summarized, int characters}), String>(
      (ref, bookId) =>
          ref.watch(databaseProvider).summariesDao.watchCounts(bookId),
    );

/// Makes a book's missing summaries. It goes on after Book settings is
/// closed.
final summaryJobProvider =
    StateNotifierProvider.family<SummaryJob, SummaryProgress, String>((
      ref,
      bookId,
    ) {
      // Another account's library ends it.
      ref.watch(databaseProvider);
      return SummaryJob(ref, bookId);
    });

class SummaryJob extends StateNotifier<SummaryProgress> {
  SummaryJob(this._ref, this._bookId) : super(const SummaryProgress());

  final Ref _ref;
  final String _bookId;
  CancelToken? _cancel;

  Future<void> start() async {
    final ai = _ref.read(aiServiceProvider);
    if (ai == null || state.running) return;
    final cancel = _cancel = CancelToken();
    final db = _ref.read(databaseProvider);
    final target = _ref.read(targetLanguageProvider);
    void show(SummaryProgress progress) {
      if (mounted) state = progress;
    }

    show(const SummaryProgress(running: true));
    BackgroundWork.instance.hold(this, 'Making chapter summaries');
    String? problem;
    try {
      final failed =
          await SummaryMaker(
            db: db,
            model: summaryModelFor(ai),
            languages: await languagesOfBook(db, _bookId, target),
          ).run(
            _bookId,
            cancelToken: cancel,
            onProgress: (done, total) =>
                show(SummaryProgress(running: true, done: done, total: total)),
          );
      if (failed > 0) {
        problem =
            'The model gave no summary for $failed '
            'chapter${failed == 1 ? '' : 's'}. Tap to try again.';
      }
    } on Object catch (e) {
      if (!cancel.isCancelled) {
        AppLogger().w('Could not make the summaries of $_bookId: $e');
        problem = 'Stopped: ${e is DioException ? e.message ?? e : e}';
      }
    } finally {
      BackgroundWork.instance.release(this);
      show(SummaryProgress(problem: problem));
    }
  }

  /// Stops; what is made stays.
  void stop() => _cancel?.cancel();

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
