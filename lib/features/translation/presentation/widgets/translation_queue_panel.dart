import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../projects/presentation/project_controller.dart';
import '../../../review/presentation/review_providers.dart'
    show mainTabRequestProvider;
import '../../domain/queue/translation_queue.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state_provider.dart';

/// Shows the queue in a bottom sheet.
Future<void> showTranslationQueue(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.95,
      builder: (context, scroll) =>
          TranslationQueuePanel(scrollController: scroll),
    ),
  );
}

/// Opens [bookId] with its project on the Translate tab.
Future<void> goToBook(WidgetRef ref, String bookId) async {
  final shown = await ref.read(projectControllerProvider).showBook(bookId);
  if (shown) ref.read(mainTabRequestProvider.notifier).state = 0;
}

/// The queued books in order: drag to reorder, remove, retry the failed,
/// and pause or resume the queue.
class TranslationQueuePanel extends ConsumerWidget {
  const TranslationQueuePanel({super.key, this.scrollController});

  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(translationQueueProvider);
    final controller = ref.read(translationQueueProvider.notifier);
    final translating = ref.watch(isTranslatingProvider);
    final theme = Theme.of(context);
    final waiting = queue.waiting.length;

    final String status;
    if (queue.items.isEmpty) {
      status = 'Nothing queued.';
    } else if (queue.running != null) {
      status = waiting == 0
          ? 'Translating the last queued book.'
          : 'Translating; $waiting more waiting.';
    } else if (waiting == 0) {
      status = 'All queued books have run.';
    } else if (queue.paused) {
      status = 'Paused, $waiting waiting.';
    } else if (translating) {
      status = '$waiting waiting for the current translation to finish.';
    } else {
      status = '$waiting waiting.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Translation queue', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(status, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (queue.hasFinished)
                TextButton(
                  onPressed: controller.clearFinished,
                  child: const Text('Clear finished'),
                ),
              if (waiting > 0 && queue.paused)
                FilledButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                  onPressed: controller.resume,
                )
              else if (waiting > 0 || queue.running != null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.pause),
                  label: const Text('Pause'),
                  onPressed: controller.pause,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'Queued books are translated one at a time, each with its own '
            'project\'s glossary. Chapters that are already translated are '
            'skipped. Pause lets the current book finish first.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: queue.items.isEmpty
              ? ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'Choose chapters on the Translate tab and press "Add to '
                      'queue" while a translation runs, or use "Queue '
                      'untranslated chapters" in a book\'s menu.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                )
              : ReorderableListView.builder(
                  scrollController: scrollController,
                  buildDefaultDragHandles: false,
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: queue.items.length,
                  onReorder: controller.move,
                  itemBuilder: (context, i) {
                    final item = queue.items[i];
                    return _QueueTile(
                      key: ValueKey(item.id),
                      item: item,
                      index: i,
                      onRemove: () => controller.remove(item.id),
                      onRetry: () => controller.retry(item.id),
                      onOpen: () {
                        Navigator.of(context).maybePop();
                        goToBook(ref, item.bookId);
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({
    super.key,
    required this.item,
    required this.index,
    required this.onRemove,
    required this.onRetry,
    required this.onOpen,
  });

  final QueueItem item;
  final int index;
  final VoidCallback onRemove;
  final VoidCallback onRetry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Widget leading = switch (item.status) {
      QueueItemStatus.running => const SizedBox.square(
        dimension: 24,
        child: Padding(
          padding: EdgeInsets.all(3),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      QueueItemStatus.done => Icon(
        Icons.check_circle,
        color: theme.colorScheme.primary,
      ),
      QueueItemStatus.failed => Icon(
        Icons.error,
        color: theme.colorScheme.error,
      ),
      QueueItemStatus.waiting => const Icon(Icons.schedule),
    };
    final project = item.projectName;
    return ListTile(
      leading: leading,
      onTap: onOpen,
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [?project, item.scope].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (item.message != null)
            Text(
              item.message!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: item.status == QueueItemStatus.failed
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.status == QueueItemStatus.failed)
            IconButton(
              tooltip: 'Try again',
              icon: const Icon(Icons.refresh),
              onPressed: onRetry,
            ),
          IconButton(
            tooltip: item.isRunning ? 'Stop and remove' : 'Remove',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(Icons.drag_handle),
            ),
          ),
        ],
      ),
    );
  }
}
