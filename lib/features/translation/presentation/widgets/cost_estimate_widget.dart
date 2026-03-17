import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/services/cost_estimator.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../data/models/translation_batch.dart';

class CostEstimateWidget extends ConsumerWidget {
  final List<TranslationBatch> selectedBatches;

  const CostEstimateWidget({
    super.key,
    required this.selectedBatches,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedModel = ref.watch(selectedModelProvider);
    final selectedChapters =
        selectedBatches.expand((batch) => batch.chapters).toList();
    final totalChars = selectedChapters.fold<int>(
        0, (sum, chapter) => sum + chapter.htmlContent.length);
    final chapterCount = selectedChapters.length;
    final (_, tokens) = CostEstimator.estimateCost(
      model: selectedModel,
      totalChars: totalChars,
      chapterCount: chapterCount,
    );

    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          'Est. ~${_formatNumber(tokens)} tokens · ${selectedBatches.length} batches · $chapterCount chapters',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
      ),
    );
  }

  String _formatNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1)}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1)}K';
    }
    return number.toString();
  }
}
