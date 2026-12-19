import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../translation/domain/queue/translation_queue.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../../translation/presentation/widgets/translation_queue_panel.dart';

/// Where a book stands in the translation queue, on its book page: how many
/// books go before it, whether the queue is paused, or why its queued run
/// failed. The running translation itself shows in the bar at the bottom
/// of the app, so nothing shows here while this book is the one running.
class BookQueueCard extends ConsumerWidget {
  const BookQueueCard({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(translationQueueProvider);
    final runningBook = ref.watch(activeRunProvider.select((r) => r?.bookId));
    final status = bookQueueStatus(
      queue,
      bookId: bookId,
      runningBookId: runningBook,
    );
    if (status == null) return const SizedBox.shrink();
    final controller = ref.read(translationQueueProvider.notifier);
    final theme = Theme.of(context);
    final failed = status.item.status == QueueItemStatus.failed;
    final note = status.item.message;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        key: const Key('book-queue'),
        margin: EdgeInsets.zero,
        color: failed
            ? theme.colorScheme.errorContainer
            : theme.colorScheme.surfaceContainerHigh,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  failed
                      ? Icons.error_outline
                      : queue.paused
                      ? Icons.pause_circle_outline
                      : Icons.queue_outlined,
                  size: 20,
                  color: failed
                      ? theme.colorScheme.onErrorContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(status.headline, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(
                      status.item.scope,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (note != null && note.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        note,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: failed
                              ? theme.colorScheme.onErrorContainer
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (failed)
                    TextButton(
                      onPressed: () => controller.retry(status.item.id),
                      child: const Text('Retry'),
                    )
                  else if (queue.paused)
                    TextButton(
                      onPressed: controller.resume,
                      child: const Text('Resume'),
                    ),
                  TextButton(
                    onPressed: () => showTranslationQueue(context),
                    child: const Text('Show queue'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the book page says about [bookId]'s place in [queue].
class BookQueueStatus {
  const BookQueueStatus({required this.item, required this.headline});

  /// The book's waiting item nearest the front, or its failed one.
  final QueueItem item;

  /// Such as "In the queue: 2 books before it".
  final String headline;
}

/// Where [bookId] stands in [queue], or null when it waits for nothing:
/// not queued, running now, or only done. A waiting item counts the books
/// that go before it, the running one ([runningBookId]) included, so the
/// page can say how long it has to wait. A failed item shows only while
/// the book has nothing waiting.
BookQueueStatus? bookQueueStatus(
  TranslationQueueState queue, {
  required String bookId,
  String? runningBookId,
}) {
  if (runningBookId == bookId) return null;
  var ahead = runningBookId == null ? 0 : 1;
  for (final item in queue.items) {
    if (!item.isWaiting) continue;
    if (item.bookId != bookId) {
      ahead++;
      continue;
    }
    final before = ahead == 0
        ? null
        : ahead == 1
        ? '1 book before it'
        : '$ahead books before it';
    final String headline;
    if (queue.paused) {
      headline = before == null
          ? 'Queue paused: this book is next'
          : 'Queue paused: $before';
    } else {
      headline = before == null
          ? 'In the queue: starting'
          : 'In the queue: $before';
    }
    return BookQueueStatus(item: item, headline: headline);
  }
  final failed = queue.items
      .where((i) => i.bookId == bookId && i.status == QueueItemStatus.failed)
      .lastOrNull;
  if (failed != null) {
    return BookQueueStatus(item: failed, headline: 'Queued translation failed');
  }
  return null;
}
