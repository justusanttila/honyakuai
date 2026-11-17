import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/project_provider.dart';
import '../providers/translation_queue_provider.dart';
import '../providers/translation_state.dart';
import '../providers/translation_state_provider.dart';
import 'translation_queue_panel.dart';

/// A thin bar that shows the running translation while another book is
/// open, and takes you back to it. In the library it also shows a paused
/// queue, to resume it.
class ActiveRunBar extends ConsumerWidget {
  const ActiveRunBar({super.key, required this.onBookScreen});

  /// Shown over a book's tabs. There the Translate tab's run panel shows
  /// the open book's run and the queue, so the bar only shows another
  /// book's run.
  final bool onBookScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeRunProvider);
    final openBookId = ref.watch(currentBookIdProvider);
    final queue = ref.watch(translationQueueProvider);
    final theme = Theme.of(context);
    final waiting = queue.waiting.length;

    if (run == null) {
      if (onBookScreen || waiting == 0 || !queue.paused) {
        return const SizedBox.shrink();
      }
      return _Bar(
        color: theme.colorScheme.surfaceContainerHigh,
        onTap: () => showTranslationQueue(context),
        icon: const Icon(Icons.pause_circle_outline, size: 20),
        text: 'Queue paused: $waiting book${waiting == 1 ? '' : 's'} waiting',
        action: TextButton(
          onPressed: ref.read(translationQueueProvider.notifier).resume,
          child: const Text('Resume'),
        ),
      );
    }

    if (onBookScreen && run.bookId == openBookId) {
      return const SizedBox.shrink();
    }

    final state = ref.watch(translationStateProvider);
    final percent = state.maybeWhen(
      translating: (_, _, _, percent, _) => percent,
      orElse: () => null,
    );
    final title = run.title ?? 'a book';
    final text = StringBuffer(
      percent == null
          ? 'Preparing $title…'
          : 'Translating $title · ${percent.floor()}%',
    );
    if (waiting > 0) text.write(' · $waiting queued');

    return _Bar(
      color: theme.colorScheme.secondaryContainer,
      progress: percent == null ? null : percent / 100,
      onTap: () => goToBook(context, run.bookId),
      icon: const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      text: text.toString(),
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (queue.items.isNotEmpty)
            IconButton(
              tooltip: 'Queue',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.queue_outlined, size: 20),
              onPressed: () => showTranslationQueue(context),
            ),
          TextButton(
            onPressed: () => goToBook(context, run.bookId),
            child: const Text('Open'),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.color,
    required this.onTap,
    required this.icon,
    required this.text,
    required this.action,
    this.progress,
  });

  final Color color;
  final VoidCallback onTap;
  final Widget icon;
  final String text;
  final Widget action;

  /// The run's share done, or null to show none.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  action,
                ],
              ),
            ),
            if (progress != null)
              LinearProgressIndicator(value: progress, minHeight: 2),
          ],
        ),
      ),
    );
  }
}
