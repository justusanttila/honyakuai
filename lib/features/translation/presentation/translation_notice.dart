import 'providers/translation_state.dart';
import 'providers/translation_state_provider.dart';

/// What the notification says when a translation run ended while nobody was
/// looking, or null when there is nothing to say.
///
/// A run HonyakuAI began by itself ([automatic]) ends quietly, however it
/// went: the reader's page for that chapter shows it. Only when it was paused
/// with books of the user's own waiting behind it ([othersWait]) is that worth
/// a notification, as those now wait too.
({String title, String message})? translationNotice(
  TranslationState state,
  TranslationRunStats? stats, {
  required bool automatic,
  required bool othersWait,
}) {
  final holdsOthersUp = stats?.haltReason != null && othersWait;
  if (automatic && !holdsOthersUp) return null;
  return state.maybeWhen(
    completed: (totalBatches, _) {
      final failed = stats?.failures.length ?? 0;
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
