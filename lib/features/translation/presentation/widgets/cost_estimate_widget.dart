import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/chapter_status_provider.dart';

/// How much translation the selected chapters ask for: the tokens the model
/// is expected to write for what is untranslated in them. Thinking comes on
/// top and depends on the model.
class CostEstimateWidget extends ConsumerWidget {
  const CostEstimateWidget({
    super.key,
    required this.bookId,
    required this.selectedChapters,
    this.bookDetails = false,
  });

  final String bookId;
  final Set<int> selectedChapters;

  /// Whether the book's title, synopsis and chapter titles are chosen too.
  final bool bookDetails;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final measure = ref.watch(batchMeasureProvider(bookId)).value;
    final chapters = ref.watch(bookChaptersProvider(bookId)).value;
    int? tokens;
    if (measure != null && chapters != null) {
      tokens = 0;
      for (final chapter in chapters) {
        if (!selectedChapters.contains(chapter.chapterIndex)) continue;
        tokens =
            tokens! +
            measure.answerTokens(
              characters: chapter.untranslatedLength,
              paragraphs: chapter.untranslated,
            );
      }
    }
    final count = selectedChapters.length;

    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          [
            if (count > 0)
              tokens == null
                  ? 'Estimating…'
                  : '~${formatTokens(tokens)} tokens of translation',
            if (count > 0) '$count ${count == 1 ? 'chapter' : 'chapters'}',
            if (bookDetails) 'book details',
          ].join(' · '),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

/// 1234 as "1.2K" and 1234567 as "1.2M".
String formatTokens(int number) {
  if (number >= 1000000) {
    return '${(number / 1000000).toStringAsFixed(1)}M';
  } else if (number >= 1000) {
    return '${(number / 1000).toStringAsFixed(1)}K';
  }
  return number.toString();
}
