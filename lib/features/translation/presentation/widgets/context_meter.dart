import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../review/domain/editor_chat.dart';
import '../../domain/session/context_pruning.dart';
import '../../domain/session/context_usage.dart';
import '../../domain/session/translation_context_settings.dart';
import '../providers/novel_search.dart';

/// How full the book's Assistant conversation is; null while it is empty.
final assistantContextUsageProvider = StreamProvider.autoDispose
    .family<ContextUsage?, String>((ref, bookId) {
      final limit = ref.watch(
        translationContextSettingsProvider.select((s) => s.contextLength),
      );
      return ref
          .watch(databaseProvider)
          .aiSessionsDao
          .watchActiveState(bookId, EditorChat.kind)
          .map(
            (row) => row == null
                ? null
                : ContextUsage.fromChatState(
                    row.state,
                    limit: limit,
                    messageChars: row.messageChars,
                  ),
          );
    });

/// The colour of a meter at [share] of the context: calm until it is
/// nearly full.
Color contextMeterColor(ColorScheme colors, double share) => share >= 0.9
    ? colors.error
    : share >= 0.75
    ? colors.tertiary
    : colors.primary;

/// A small ring that fills as a conversation uses its context.
class ContextRing extends StatelessWidget {
  const ContextRing({super.key, required this.share, this.size = 20});

  final double share;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        value: share <= 0 ? 0.0 : share.clamp(0.03, 1.0),
        strokeWidth: size / 7,
        strokeCap: StrokeCap.round,
        color: contextMeterColor(colors, share),
        backgroundColor: colors.outlineVariant.withValues(alpha: 0.6),
      ),
    );
  }
}

/// "45k of 128k (35%)".
String contextUsageLabel(ContextUsage usage) =>
    '${formatTokens(usage.used)} of ${formatTokens(usage.limit)} '
    '(${(usage.share * 100).round()}%)';

/// The Assistant tab's meter, in its Discuss/Edit bar. Taps open the
/// details. Shows nothing while the conversation is empty.
class AssistantContextMeterButton extends ConsumerWidget {
  const AssistantContextMeterButton({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(assistantContextUsageProvider(bookId)).valueOrNull;
    if (usage == null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('context-meter'),
      visualDensity: VisualDensity.compact,
      tooltip: 'Context: ${contextUsageLabel(usage)}',
      icon: ContextRing(share: usage.share),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => AssistantContextSheet(bookId: bookId),
      ),
    );
  }
}

/// The details behind the Assistant's meter.
class AssistantContextSheet extends ConsumerWidget {
  const AssistantContextSheet({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limit = ref.watch(
      translationContextSettingsProvider.select((s) => s.contextLength),
    );
    final assistant = ref
        .watch(assistantContextUsageProvider(bookId))
        .valueOrNull;
    return _Sheet(
      children: [
        _UsageSection(
          title: 'Assistant',
          usage: assistant,
          empty: 'No conversation yet.',
          details: assistant == null
              ? const []
              : [
                  'When it gets too long, the model stops seeing the oldest '
                      'messages; the chat on screen keeps them. New '
                      'conversation starts empty.'
                      '${assistant.dropped > 0 ? ' ${assistant.dropped} '
                                'left out so far.' : ''}',
                  ..._cacheAndSource(assistant),
                ],
        ),
        const SizedBox(height: 16),
        _Footnote('Context length in Settings: ${formatTokens(limit)} tokens.'),
      ],
    );
  }
}

/// The context length Find a novel is measured against: the one in
/// Settings, or the default where settings cannot be read.
final _searchContextLength = Provider.autoDispose<int>((ref) {
  try {
    return ref.watch(
      translationContextSettingsProvider.select((s) => s.contextLength),
    );
  } catch (_) {
    return defaultContextLength;
  }
});

/// Find a novel's top bar meter; nothing before the first message.
class NovelSearchContextMeterButton extends ConsumerWidget {
  const NovelSearchContextMeterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(novelSearchProvider);
    final usage = search.contextUsage(ref.watch(_searchContextLength));
    if (usage == null) return const SizedBox.shrink();
    return IconButton(
      key: const Key('context-meter'),
      tooltip: 'Context: ${contextUsageLabel(usage)}',
      icon: ContextRing(share: usage.share),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => const NovelSearchContextSheet(),
      ),
    );
  }
}

class NovelSearchContextSheet extends ConsumerWidget {
  const NovelSearchContextSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(novelSearchProvider);
    final usage = search.contextUsage(ref.watch(_searchContextLength));
    return _Sheet(
      children: [
        _UsageSection(
          title: 'This search',
          usage: usage,
          empty: 'No conversation yet.',
          details: usage == null
              ? const []
              : [
                  if (usage.remembered > 0)
                    '${usage.remembered} '
                        '${usage.remembered == 1 ? 'message' : 'messages'} '
                        'so far. Earlier results are shortened as you go.',
                  'A long search costs more per message and the model may '
                      'lose track of early details. New search (+) starts '
                      'empty and keeps this one saved.',
                  ..._cacheAndSource(usage),
                ],
        ),
        const SizedBox(height: 16),
        _Footnote(
          'Measured against the context length in Settings '
          '(${formatTokens(ref.watch(_searchContextLength))} tokens).',
        ),
      ],
    );
  }
}

List<String> _cacheAndSource(ContextUsage usage) => [
  if (usage.cacheRead > 0)
    'Last request: ${(usage.cachedShare * 100).round()}% read from the '
        'prompt cache.',
  usage.reported
      ? 'Counted by the provider.'
      : 'Estimated from the text; the provider gave no count.',
];

class _Sheet extends StatelessWidget {
  const _Sheet({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Context', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _UsageSection extends StatelessWidget {
  const _UsageSection({
    required this.title,
    required this.usage,
    required this.empty,
    required this.details,
  });

  final String title;
  final ContextUsage? usage;
  final String empty;
  final List<String> details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final u = usage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            if (u != null)
              Text(contextUsageLabel(u), style: theme.textTheme.bodyMedium),
          ],
        ),
        const SizedBox(height: 8),
        if (u == null)
          Text(empty, style: muted)
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: u.share,
              minHeight: 6,
              color: contextMeterColor(colors, u.share),
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 10),
          for (final line in details)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(line, style: muted),
            ),
        ],
      ],
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
