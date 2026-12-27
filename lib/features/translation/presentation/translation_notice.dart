import 'providers/translation_state.dart';
import 'providers/translation_state_provider.dart';

/// What the notification says when a translation run ended while nobody was
/// looking, or null when there is nothing to say.
///
/// A run HonyakuAI began by itself ([automatic]) ends quietly when all went
/// well or the user stopped it. One that failed or was paused says so, as the
/// user has to do something about it.
({String title, String message})? translationNotice(
  TranslationState state,
  TranslationRunStats? stats, {
  required bool automatic,
}) {
  return state.maybeWhen(
    completed: (totalBatches, _) {
      final failed = stats?.failures.length ?? 0;
      if (automatic && failed == 0 && stats?.haltReason == null) return null;
      return (
        title: stats?.haltReason != null
            ? 'Translation paused'
            : stats?.wasStopped == true
            ? 'Translation stopped'
            : failed > 0
            ? 'Translation finished with errors'
            : 'Translation finished',
        message: stats == null
            ? '$totalBatches batches translated.'
            : '${stats.bookTitle == null ? '' : '${stats.bookTitle}: '}'
                  '${stats.completedBatches} of ${stats.totalBatches} '
                  'batches translated'
                  '${failed > 0 ? ', $failed failed: '
                            '${stats.failures.first.message}' : '.'}',
      );
    },
    error: (message, _) => (title: 'Translation failed', message: message),
    orElse: () => null,
  );
}
