import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/top_page.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../domain/queue/translation_queue.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state_provider.dart';

/// The narrowest window that keeps the queue open at its side instead of
/// in a sheet.
const queueDockMinWidth = 1000.0;

/// Whether the queue is open at the side of a wide window. It stays open
/// across pages until closed.
final queueDockedProvider = StateProvider<bool>((ref) => false);

/// Shows the queue: at the side of a wide window, where it stays while
/// moving around the app (shown again, it closes), or in a bottom sheet.
Future<void> showTranslationQueue(BuildContext context) {
  if (MediaQuery.sizeOf(context).width >= queueDockMinWidth) {
    final docked = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(queueDockedProvider.notifier);
    docked.state = !docked.state;
    return Future.value();
  }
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
Future<void> goToBook(BuildContext context, String bookId) =>
    BookRoutes.openWork(context, bookId);

/// The queued books in order: drag to reorder, remove, retry the failed,
/// and pause or resume the queue.
class TranslationQueuePanel extends ConsumerWidget {
  const TranslationQueuePanel({
    super.key,
    this.scrollController,
    this.onClose,
    this.onOpenBook,
  });

  final ScrollController? scrollController;

  /// Shows a close button, for the queue open at a window's side.
  final VoidCallback? onClose;

  /// Opens a queued book; by default through this panel's own navigator.
  final void Function(String bookId)? onOpenBook;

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
          ? 'Translating the last queued book. Nothing is queued after it.'
          : 'Translating; $waiting more waiting.';
    } else if (waiting == 0) {
      status = translating
          ? 'Nothing is queued after the current translation.'
          : 'All queued books have run.';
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
                    Text(
                      'Translation queue',
                      style: theme.textTheme.titleMedium,
                    ),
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
              if (onClose != null)
                IconButton(
                  key: const Key('queue-dock-close'),
                  tooltip: 'Close the queue',
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'Queued books are translated one at a time, each with its own '
            'series\' glossary. Chapters that are already translated are '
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
                  onReorderItem: controller.move,
                  itemBuilder: (context, i) {
                    final item = queue.items[i];
                    return _QueueTile(
                      key: ValueKey(item.id),
                      item: item,
                      index: i,
                      onRemove: () => controller.remove(item.id),
                      onRetry: () => controller.retry(item.id),
                      onOpen: () => onOpenBook != null
                          ? onOpenBook!(item.bookId)
                          : goToBook(context, item.bookId),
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

/// One line about the queue for the Translate tab's run panel: how many
/// books wait, Pause or Resume, and a button that shows the whole queue.
/// Shows nothing while the queue is empty.
class TranslationQueueLine extends ConsumerWidget {
  const TranslationQueueLine({super.key});

  /// Keeps the line low, as it sits in the phone's run panel.
  static final _lineButton = TextButton.styleFrom(
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(translationQueueProvider);
    if (queue.items.isEmpty) return const SizedBox.shrink();
    final translating = ref.watch(isTranslatingProvider);
    final controller = ref.read(translationQueueProvider.notifier);
    final theme = Theme.of(context);
    final waiting = queue.waiting.length;
    final books = '$waiting book${waiting == 1 ? '' : 's'}';
    final String text;
    if (waiting == 0) {
      // A translation started by hand is not in the queue, so "all have
      // run" would read as if nothing were going on.
      text = queue.running != null || translating
          ? 'Queue: nothing after this run'
          : 'Queue: all books have run';
    } else if (queue.paused) {
      text = 'Queue paused: $books waiting';
    } else {
      text = 'Queue: $books waiting';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            queue.paused && waiting > 0
                ? Icons.pause_circle_outline
                : Icons.queue_outlined,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (waiting > 0 && queue.paused)
            TextButton(
              style: _lineButton,
              onPressed: controller.resume,
              child: const Text('Resume'),
            ),
          TextButton(
            style: _lineButton,
            onPressed: () => showTranslationQueue(context),
            child: const Text('Show queue'),
          ),
        ],
      ),
    );
  }
}

/// Puts the queue at the right side of a wide window while it is open
/// ([queueDockedProvider]), beside every page. Wraps the app's navigator,
/// so it stays while pages come and go.
class QueueDockHost extends ConsumerWidget {
  const QueueDockHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<String?>(
      valueListenable: appTopPage.topPage,
      builder: (context, topPage, _) => _build(context, ref, topPage),
    );
  }

  Widget _build(BuildContext context, WidgetRef ref, String? topPage) {
    final media = MediaQuery.of(context);
    // The reader keeps the whole window to itself.
    final reading = topPage?.startsWith(BookRoutes.read('')) ?? false;
    final docked =
        !reading &&
        ref.watch(queueDockedProvider) &&
        media.size.width >= queueDockMinWidth;
    // The tree keeps its shape either way, so the navigator is never
    // rebuilt from scratch.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MediaQuery(
            data: docked ? media.removePadding(removeRight: true) : media,
            child: child,
          ),
        ),
        if (docked) ...[
          const VerticalDivider(width: 1),
          SizedBox(
            width: 360,
            child: MediaQuery(
              data: media.removePadding(removeLeft: true),
              child: const _QueueDock(),
            ),
          ),
        ],
      ],
    );
  }
}

/// The docked queue in an overlay of its own (dragging to reorder and
/// tooltips need one; the app's is inside the navigator).
class _QueueDock extends StatefulWidget {
  const _QueueDock();

  @override
  State<_QueueDock> createState() => _QueueDockState();
}

class _QueueDockState extends State<_QueueDock> {
  late final _entry = OverlayEntry(
    builder: (context) => Consumer(
      builder: (context, ref, _) => Material(
        key: const Key('queue-dock'),
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: SafeArea(
          left: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TranslationQueuePanel(
              onClose: () =>
                  ref.read(queueDockedProvider.notifier).state = false,
              onOpenBook: (bookId) {
                final context = appNavigatorKey.currentContext;
                if (context != null) goToBook(context, bookId);
              },
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}
