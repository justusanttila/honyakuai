import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../domain/services/cost_estimator.dart';
import '../../../../core/providers/settings_provider.dart';

class CostEstimateWidget extends HookConsumerWidget {
  final String epubPath;
  final Set<int> selectedChapters;
  
  const CostEstimateWidget({
    super.key,
    required this.epubPath,
    required this.selectedChapters,
  });
  
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedModel = ref.watch(selectedModelProvider);
    
    // TODO: Calculate actual cost based on EPUB content
    // For now, use placeholder estimation
    final estimatedChars = selectedChapters.length * 5000; // ~5k chars per chapter
    final (cost, tokens) = CostEstimator.estimateCost(
      model: selectedModel,
      totalChars: estimatedChars,
      chapterCount: selectedChapters.length,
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
                  'Chapters',
                  selectedChapters.length.toString(),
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
            
            const SizedBox(height: 8),
            Text(
              'Model: $selectedModel',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSecondaryContainer.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildStat(BuildContext context, String label, String value, IconData icon) {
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
            color: Theme.of(context).colorScheme.onSecondaryContainer.withOpacity(0.7),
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
