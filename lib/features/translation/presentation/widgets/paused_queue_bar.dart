import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/translation_queue_provider.dart';
import '../providers/translation_state_provider.dart';
import 'translation_queue_panel.dart';

/// A thin bar in the library while the queue is paused with books still
/// waiting, to resume it. A running translation shows in the app's bottom
/// bar instead (`RunBarHost`).
class PausedQueueBar extends ConsumerWidget {
  const PausedQueueBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = ref.watch(activeRunProvider);
    final queue = ref.watch(translationQueueProvider);
    final waiting = queue.waiting.length;
    if (run != null || waiting == 0 || !queue.paused) {
      return const SizedBox.shrink();
    }
    return _Bar(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      onTap: () => showTranslationQueue(context),
      icon: const Icon(Icons.pause_circle_outline, size: 20),
      text: 'Queue paused: $waiting book${waiting == 1 ? '' : 's'} waiting',
      action: TextButton(
        onPressed: ref.read(translationQueueProvider.notifier).resume,
        child: const Text('Resume'),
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
  });

  final Color color;
  final VoidCallback onTap;
  final Widget icon;
  final String text;
  final Widget action;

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
          ],
        ),
      ),
    );
  }
}
