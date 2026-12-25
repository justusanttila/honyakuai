import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';
import '../review_providers.dart';
import 'review_status.dart';

/// Whether a chapter has something for the reviewer to look at.
bool needsAttention(ReviewChapter c) =>
    c.status == ReviewStatus.failed ||
    c.status == ReviewStatus.needsReview ||
    c.issues.isNotEmpty;

/// The book's chapters with their status, to pick one to review.
class ChapterListPanel extends ConsumerWidget {
  const ChapterListPanel({
    super.key,
    required this.bookId,
    required this.chapters,
  });

  final String bookId;
  final List<ReviewChapter> chapters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedReviewChapterProvider(bookId));
    final onlyAttention = ref.watch(reviewNeedsAttentionOnlyProvider);
    final shown = onlyAttention
        ? chapters.where(needsAttention).toList()
        : chapters;
    final translated = chapters.where((c) => c.isTranslated).length;
    final attention = chapters.where(needsAttention).length;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            '$translated of ${chapters.length} chapters translated',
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
                        : 'No chapters yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final c = shown[i];
                    final style = reviewStatusStyle(context, c);
                    final errors = c.issues
                        .where((x) => x.severity == IssueSeverity.error)
                        .length;
                    return ListTile(
                      dense: true,
                      selected: c.chapterIndex == selected,
                      leading: Icon(style.icon, color: style.color, size: 20),
                      title: Text(
                        c.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          style.label,
                          if (c.issues.isNotEmpty)
                            '${c.issues.length} issue${c.issues.length == 1 ? '' : 's'}'
                                '${errors > 0 ? ' ($errors error${errors == 1 ? '' : 's'})' : ''}',
                          if (c.suggestedTitle != null) 'suggested title',
                        ].join(' · '),
                      ),
                      onTap: () =>
                          ref
                              .read(
                                selectedReviewChapterProvider(bookId).notifier,
                              )
                              .state = c
                              .chapterIndex,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
