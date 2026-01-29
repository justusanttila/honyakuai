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

    // Calculate cost synchronously from the selected batches
    final selectedChapters =
        selectedBatches.expand((batch) => batch.chapters).toList();
    final totalChars = selectedChapters.fold<int>(
        0, (sum, chapter) => sum + chapter.htmlContent.length);
    final chapterCount = selectedChapters.length;
    final (cost, tokens) = CostEstimator.estimateCost(
      model: selectedModel,
      totalChars: totalChars,
      chapterCount: chapterCount,
    );

    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.calculate,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Text(
                  'Cost Estimate',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStat(
                  context,
                  'Batches',
                  selectedBatches.length.toString(),
                  Icons.book,
                ),
                _buildStat(
                  context,
                  'Est. Tokens',
                  _formatNumber(tokens),
                  Icons.token,
                ),
                _buildStat(
                  context,
                  'Est. Cost',
                  CostEstimator.formatCost(cost),
                  Icons.attach_money,
                ),
              ],
            ),
            Text(
              'Model: $selectedModel',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSecondaryContainer
                        .withAlpha((0.7 * 255).round()),
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(
      BuildContext context, String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(
          icon,
          size: 32,
          color: Theme.of(context).colorScheme.onSecondaryContainer,
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
        ),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSecondaryContainer
                    .withAlpha((0.7 * 255).round()),
              ),
        ),
      ],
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
