import 'package:flutter/material.dart';

import 'chapter_row_tile.dart';
import 'chapter_selection_display_utils.dart';

class ChapterListView extends StatelessWidget {
  final List<ChapterSelectionDisplayItem> items;
  final Set<int> translatedChapters;
  final Set<int> translatedBatches;
  final Set<int> failedBatches;
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;
  final void Function(ChapterSelectionDisplayItem item) onResetBatch;
  final void Function(ChapterSelectionDisplayItem item, int chapterIndex)
      onResetChapter;
  final VoidCallback onResetMetadata;
  final void Function(ChapterSelectionDisplayItem item)? onEditTitle;

  const ChapterListView({
    super.key,
    required this.items,
    required this.translatedChapters,
    required this.translatedBatches,
    required this.failedBatches,
    required this.selectedChapters,
    required this.selectedMetadata,
    required this.onResetBatch,
    required this.onResetChapter,
    required this.onResetMetadata,
    this.onEditTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...items.map((item) {
          return ChapterRowTile(
            item: item,
            translatedChapters: translatedChapters,
            translatedBatches: translatedBatches,
            failedBatches: failedBatches,
            selectedChapters: selectedChapters,
            selectedMetadata: selectedMetadata,
            onReset: item.isMetadata
                ? onResetMetadata
                : (item.isBatchLevel
                    ? () => onResetBatch(item)
                    : () =>
                        onResetChapter(item, item.chapterIndices.first)),
            onEditTitle: onEditTitle == null || item.isMetadata
                ? null
                : () => onEditTitle!(item),
          );
        }),
      ],
    );
  }
}
