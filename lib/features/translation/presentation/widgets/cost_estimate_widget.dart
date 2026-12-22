import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/translation_batch.dart';
import '../providers/chapter_status_provider.dart';

/// How much translation the selected batches ask for: the tokens the model
/// is expected to write for them, measured as batches are sized. Thinking
/// comes on top and depends on the model.
class CostEstimateWidget extends ConsumerWidget {
  const CostEstimateWidget({
    super.key,
    required this.bookId,
    required this.selectedBatches,
  });

  final String bookId;
  final List<TranslationBatch> selectedBatches;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The whole book's numbers when they are there; measuring a long novel
    // takes a while, so until then only the selected batches are measured.
    final estimates =
        ref.watch(batchEstimatesProvider(bookId)).value ??
        ref
            .watch(
              selectedBatchEstimatesProvider((
                bookId: bookId,
                batches: ([
                  for (final b in selectedBatches) b.id,
                ]..sort()).join(','),
              )),
            )
            .value;
    final chapterCount = selectedBatches.fold<int>(
      0,
      (sum, batch) => sum + batch.chapters.length,
    );
    final tokens = estimates?.total(selectedBatches.map((b) => b.id));
    final batches =
        '${selectedBatches.length} '
        '${selectedBatches.length == 1 ? 'batch' : 'batches'}';
    final chapters =
        '$chapterCount ${chapterCount == 1 ? 'chapter' : 'chapters'}';

    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          [
            tokens == null
                ? 'Estimating…'
                : '~${formatTokens(tokens)} tokens of translation',
            batches,
            chapters,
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
