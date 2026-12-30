import 'package:material_ui/material_ui.dart';
import 'dart:async';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import '../../../../core/providers/project_provider.dart';
import '../providers/translation_state_provider.dart';
import 'translation_queue_panel.dart';
import '../providers/translation_state.dart';
import '../../../ai/domain/services/ai_service.dart';

class ProgressIndicatorWidget extends HookConsumerWidget {
  const ProgressIndicatorWidget({
    super.key,
    this.bottomGap = 0,
    this.compact = false,
  });

  /// A low card for a running translation, for the panel pinned under a
  /// phone's chapter list, which should not need scrolling.
  final bool compact;

  /// Space below the card, left out when there is no card to show, so an
  /// idle panel leaves no gap above what follows it.
  final double bottomGap;

  Widget _spaced(Widget card) => bottomGap == 0
      ? card
      : Padding(padding: EdgeInsets.only(bottom: bottomGap), child: card);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTranslating = ref.watch(isTranslatingProvider);
    final translationState = ref.watch(translationStateProvider);
    final runStats = ref.watch(lastTranslationRunStatsProvider);
    final activity = ref.watch(generationActivityProvider);

    // Elapsed time counts from the run's own start, so it carries on where
    // it was after leaving and reopening the page. The timer only redraws.
    final run = ref.watch(activeRunProvider);
    final startedAt = run?.startedAt;
    final tick = useState(0);
    useEffect(() {
      if (!isTranslating || startedAt == null) {
        return null;
      }
      final timer = Timer.periodic(const Duration(seconds: 1), (_) {
        tick.value++;
      });
      return timer.cancel;
    }, [isTranslating, startedAt]);
    final elapsed = startedAt == null
        ? Duration.zero
        : DateTime.now().difference(startedAt);

    // A run of another book shows as a short note here; its full panel is
    // with its own book. A finished run's result shows only with its book.
    final viewedBookId = ref.watch(currentBookIdProvider);
    final lastRunBookId = ref.watch(lastRunBookIdProvider);
    if (run != null && run.bookId != viewedBookId) {
      return _spaced(_OtherBookRunCard(run: run, state: translationState));
    }
    if (run == null && lastRunBookId != null && lastRunBookId != viewedBookId) {
      return const SizedBox.shrink();
    }

    final content = translationState.when(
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
              compact
              ? _CompactRunCard(
                  current: current,
                  total: total,
                  currentChapter: currentChapter,
                  progressPercent: progressPercent,
                  elapsed: _formatDuration(elapsed),
                  activity: activity,
                )
              : Card(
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
              if (activity != null) ...[
                const SizedBox(height: 12),
                _ActivityLine(activity: activity),
              ],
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
                      Text(_formatDuration(elapsed)),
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
        final failures = runStats?.failures ?? const <BatchFailure>[];
        if (failures.isNotEmpty) {
          return _FailedRunCard(
            stopped: isStopped,
            stats: runStats!,
            formatDuration: _formatDuration,
            formatCount: _formatCount,
            onRetry: runStats.epubPath == null
                ? null
                : () => ref
                      .read(translationStateProvider.notifier)
                      .retryFailedBatches(),
          );
        }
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
                  Expanded(
                    child: Text(
                      isStopped
                          ? 'Translation Stopped'
                          : 'Translation Completed',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                  ),
                  _CloseReportButton(color: textColor),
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
              if (runStats != null && runStats.writtenTokens > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Thinking: ${_formatCount(runStats.thinkingTokens)}',
                        style: TextStyle(color: textColor),
                      ),
                      Text(
                        'Writing: ${_formatCount(runStats.writingTokens)}',
                        style: TextStyle(color: textColor),
                      ),
                    ],
                  ),
                ),
              if (runStats?.cost?.text case final cost?)
                Text('Cost: $cost', style: TextStyle(color: textColor)),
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
                  Expanded(
                    child: Text(
                      'Translation Error',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                  _CloseReportButton(color: colors.onErrorContainer),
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
    return content is SizedBox && content.child == null
        ? content
        : _spaced(content);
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

/// The running translation in a few lines: how far, which chapter, how
/// long, and what the model is doing.
class _CompactRunCard extends StatelessWidget {
  const _CompactRunCard({
    required this.current,
    required this.total,
    required this.currentChapter,
    required this.progressPercent,
    required this.elapsed,
    required this.activity,
  });

  final int current;
  final int total;
  final String currentChapter;
  final double progressPercent;
  final String elapsed;
  final GenerationActivity? activity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      key: const Key('compact-run-card'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Translating · $current of $total batches · '
                    '${progressPercent.floor()}%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  elapsed,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progressPercent / 100, minHeight: 6),
            const SizedBox(height: 6),
            Text(
              currentChapter,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            if (activity != null) ...[
              const SizedBox(height: 4),
              _ActivityLine(activity: activity!, oneLine: true),
            ],
          ],
        ),
      ),
    );
  }
}

/// One line saying what the model is doing for the running batch.
class _ActivityLine extends HookWidget {
  const _ActivityLine({required this.activity, this.oneLine = false});

  final GenerationActivity activity;

  /// Cuts the text to one line instead of wrapping.
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    // Ticks so the seconds keep counting while nothing new arrives.
    final tick = useState(0);
    useEffect(() {
      final timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => tick.value++,
      );
      return timer.cancel;
    }, const []);
    final seconds = DateTime.now().difference(activity.since).inSeconds;
    final colors = Theme.of(context).colorScheme;
    final (IconData icon, String text) = switch (activity.phase) {
      GenerationPhase.waiting => (
        Icons.hourglass_top,
        'Waiting for the model… ${seconds}s'
            '${seconds >= 20 ? ' (it may be thinking without showing it)' : ''}',
      ),
      GenerationPhase.thinking => (
        Icons.psychology_outlined,
        'Thinking… ${seconds}s',
      ),
      GenerationPhase.writing => (
        Icons.edit_note,
        activity.characters > 0
            ? 'Writing… ${formatCharacters(activity.characters)} characters'
            : 'Writing…',
      ),
    };
    return Row(
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: oneLine ? 1 : null,
            overflow: oneLine ? TextOverflow.ellipsis : null,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

/// 1234 as "1.2k", for progress text.
String formatCharacters(int value) => value < 1000
    ? '$value'
    : '${(value / 1000).toStringAsFixed(value < 10000 ? 1 : 0)}k';

/// The end of a run in which batches failed: says so, and why each failed.
/// Closes a finished run's report card.
class _CloseReportButton extends ConsumerWidget {
  const _CloseReportButton({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      icon: const Icon(Icons.close),
      color: color,
      tooltip: 'Close',
      visualDensity: VisualDensity.compact,
      onPressed: () =>
          ref.read(translationStateProvider.notifier).dismissReport(),
    );
  }
}

class _FailedRunCard extends StatelessWidget {
  const _FailedRunCard({
    required this.stopped,
    required this.stats,
    required this.formatDuration,
    required this.formatCount,
    this.onRetry,
  });

  final VoidCallback? onRetry;
  final bool stopped;
  final TranslationRunStats stats;
  final String Function(Duration) formatDuration;
  final String Function(int) formatCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final failures = stats.failures;
    final allFailed = stats.completedBatches == 0;
    final halt = stats.haltReason;
    final title = halt != null
        ? 'Translation paused'
        : stopped
        ? 'Translation stopped with errors'
        : allFailed
        ? 'Translation failed'
        : 'Finished with errors';
    final text = TextStyle(color: colors.onErrorContainer);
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
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
                _CloseReportButton(color: colors.onErrorContainer),
              ],
            ),
            const SizedBox(height: 12),
            if (halt != null) ...[
              Text(halt, style: text),
              const SizedBox(height: 8),
            ],
            Text(
              '${failures.length} '
              '${failures.length == 1 ? 'batch' : 'batches'} failed, '
              '${stats.completedBatches} of ${stats.totalBatches} translated'
              '${stats.unfinished.isEmpty ? '' : ', ${stats.unfinished.length} not started'}.',
              style: text,
            ),
            const SizedBox(height: 8),
            for (final failure in failures)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: SelectableText.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${failure.label}\n',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextSpan(text: failure.message),
                      ],
                    ),
                    style: TextStyle(fontSize: 13, color: colors.onSurface),
                  ),
                ),
              ),
            Text(
              'Total time: ${formatDuration(stats.duration)} · '
              'Tokens sent: ${formatCount(stats.sentTokens)} · '
              'received: ${formatCount(stats.receivedTokens)}'
              '${stats.writtenTokens > 0 ? ' (thinking ${formatCount(stats.thinkingTokens)}, writing ${formatCount(stats.writingTokens)})' : ''}'
              '${stats.cost?.text == null ? '' : ' · Cost: ${stats.cost!.text}'}',
              style: text,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(
                  stats.unfinished.isNotEmpty
                      ? 'Continue (${failures.length + stats.unfinished.length} batches)'
                      : failures.length == 1
                      ? 'Retry failed batch'
                      : 'Retry ${failures.length} failed batches',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Says that another book is being translated, and opens it.
class _OtherBookRunCard extends ConsumerWidget {
  const _OtherBookRunCard({required this.run, required this.state});

  final ActiveRun run;
  final TranslationState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final percent = state.maybeWhen(
      translating: (_, _, _, percent, _) => percent,
      orElse: () => null,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    percent == null
                        ? 'Preparing ${run.title ?? 'another book'}…'
                        : 'Translating ${run.title ?? 'another book'} '
                              '(${percent.floor()}%)',
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton(
                  onPressed: () => goToBook(context, run.bookId),
                  child: const Text('Open'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: percent == null ? null : percent / 100,
            ),
          ],
        ),
      ),
    );
  }
}
