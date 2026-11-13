import 'package:flutter/material.dart';
import 'dart:async';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../providers/translation_state_provider.dart';
import '../providers/translation_state.dart';

class ProgressIndicatorWidget extends HookConsumerWidget {
  const ProgressIndicatorWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTranslating = ref.watch(isTranslatingProvider);
    final translationState = ref.watch(translationStateProvider);
    final runStats = ref.watch(lastTranslationRunStatsProvider);

    // Independent rolling timer – ticks every second while translating
    final elapsed = useState(Duration.zero);
    useEffect(() {
      if (!isTranslating) {
        return null;
      }
      final start = DateTime.now();
      final timer = Timer.periodic(const Duration(seconds: 1), (_) {
        elapsed.value = DateTime.now().difference(start);
      });
      return timer.cancel;
    }, [isTranslating]);

    return translationState.when(
      idle: () => const SizedBox.shrink(),
      loading: (message) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text(message),
            ],
          ),
        ),
      ),
      translating:
          (current, total, currentChapter, progressPercent, elapsedTime) =>
              Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Translation in Progress',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: progressPercent / 100,
                minHeight: 8,
              ),
              const SizedBox(height: 8),
              Text(
                '$current of $total batches completed (${progressPercent.toStringAsFixed(1)}%)',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Current Chapter:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(currentChapter),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text(
                        'Elapsed Time:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(_formatDuration(elapsed.value)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      paused: (current, total, lastChapter, elapsedTime) =>
          const SizedBox.shrink(),
      completed: (totalBatches, totalTime) {
        final isStopped = runStats?.wasStopped ?? false;
        final dark = Theme.of(context).brightness == Brightness.dark;
        final Color bgColor;
        final Color borderColor;
        final Color iconColor;
        if (dark) {
          bgColor =
              isStopped ? const Color(0xFF2B1F1A) : const Color(0xFF14231A);
          borderColor =
              isStopped ? const Color(0xFF7A4A2D) : const Color(0xFF2F7A4A);
          iconColor =
              isStopped ? const Color(0xFFFFB86C) : const Color(0xFF7EE787);
        } else {
          bgColor =
              isStopped ? const Color(0xFFFFF4E5) : const Color(0xFFEAF6EC);
          borderColor =
              isStopped ? const Color(0xFFE0A46E) : const Color(0xFF7CC08F);
          iconColor =
              isStopped ? const Color(0xFFB45309) : const Color(0xFF1E7B3C);
        }
        final textColor =
            dark ? const Color(0xFFF9FAFB) : const Color(0xFF1F2328);

        return Card(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor, width: 1.2),
          ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isStopped ? Icons.stop_circle : Icons.check_circle,
                    color: iconColor,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isStopped ? 'Translation Stopped' : 'Translation Completed',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Batches translated: '
                '${runStats?.completedBatches ?? totalBatches}'
                '/${runStats?.totalBatches ?? totalBatches}',
                style: TextStyle(color: textColor),
              ),
              Text(
                'Total time: ${_formatDuration(runStats?.duration ?? totalTime)}',
                style: TextStyle(color: textColor),
              ),
              const SizedBox(height: 8),
              Text(
                'Tokens sent: ${_formatCount(runStats?.sentTokens ?? 0)}',
                style: TextStyle(color: textColor),
              ),
              Text(
                'Tokens received: ${_formatCount(runStats?.receivedTokens ?? 0)}',
                style: TextStyle(color: textColor),
              ),
            ],
          ),
        ),
      );
      },
      error: (message, details) {
        final colors = Theme.of(context).colorScheme;
        return Card(
        color: colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.error, color: colors.error),
                  const SizedBox(width: 8),
                  Text(
                    'Translation Error',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors.onErrorContainer,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                message,
                style: TextStyle(color: colors.onErrorContainer),
              ),
              if (details != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Text(
                      details,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      },
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours}h ${minutes}m ${seconds}s';
    } else if (minutes > 0) {
      return '${minutes}m ${seconds}s';
    } else {
      return '${seconds}s';
    }
  }

  String _formatCount(int value) {
    final raw = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final reverseIndex = raw.length - i;
      buf.write(raw[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buf.write(',');
      }
    }
    return buf.toString();
  }
}
