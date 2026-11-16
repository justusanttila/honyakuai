import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';
import '../review_providers.dart';
import 'review_status.dart';

/// Whether a batch has something for the reviewer to look at.
bool needsAttention(ReviewBatch b) =>
    b.status == ReviewStatus.failed ||
    b.status == ReviewStatus.needsReview ||
    b.issues.isNotEmpty;

/// The book's batches with their status, to pick one to review.
class BatchListPanel extends ConsumerWidget {
  const BatchListPanel({
    super.key,
    required this.bookId,
    required this.batches,
  });

  final String bookId;
  final List<ReviewBatch> batches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedReviewBatchProvider(bookId));
    final onlyAttention = ref.watch(reviewNeedsAttentionOnlyProvider);
    final shown = onlyAttention
        ? batches.where(needsAttention).toList()
        : batches;
    final translated = batches.where((b) => b.row.isTranslated).length;
    final attention = batches.where(needsAttention).length;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            '$translated of ${batches.length} translated',
            style: theme.textTheme.titleSmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All'),
                selected: !onlyAttention,
                onSelected: (_) =>
                    ref.read(reviewNeedsAttentionOnlyProvider.notifier).state =
                        false,
              ),
              ChoiceChip(
                label: Text('Needs attention ($attention)'),
                selected: onlyAttention,
                onSelected: (_) =>
                    ref.read(reviewNeedsAttentionOnlyProvider.notifier).state =
                        true,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: Text(
                    onlyAttention
                        ? 'Nothing needs attention.'
                        : 'No batches yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final b = shown[i];
                    final style = reviewStatusStyle(context, b);
                    final errors = b.issues
                        .where((x) => x.severity == IssueSeverity.error)
                        .length;
                    return ListTile(
                      dense: true,
                      selected: b.batchIndex == selected,
                      leading: Icon(style.icon, color: style.color, size: 20),
                      title: Text(
                        b.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          style.label,
                          if (b.issues.isNotEmpty)
                            '${b.issues.length} issue${b.issues.length == 1 ? '' : 's'}'
                                '${errors > 0 ? ' ($errors error${errors == 1 ? '' : 's'})' : ''}',
                        ].join(' · '),
                      ),
                      onTap: () =>
                          ref
                              .read(
                                selectedReviewBatchProvider(bookId).notifier,
                              )
                              .state = b
                              .batchIndex,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
