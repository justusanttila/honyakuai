import 'package:material_ui/material_ui.dart';

import 'chapter_row_tile.dart';
import 'chapter_run_marks.dart';
import 'chapter_selection_display_utils.dart';

/// The chapter list, as a sliver for a [CustomScrollView].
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

  /// Each row's chapter number ("12", "12–15"), in [items]' order.
  final List<String?>? numbers;

  /// Rows being translated or waiting to be.
  final ChapterRunMarks runMarks;

  /// Whether some of the metadata is translated, so it can be reset though
  /// the rest still waits.
  final bool metadataStarted;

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
    this.numbers,
    this.runMarks = ChapterRunMarks.none,
    this.metadataStarted = false,
  });

  /// A lazy sliver: only the rows on screen are built, so books of a
  /// thousand chapters open and update without a pause.
  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return ChapterRowTile(
          item: item,
          number: numbers?[index],
          runMarks: runMarks,
          metadataStarted: metadataStarted,
          translatedChapters: translatedChapters,
          translatedBatches: translatedBatches,
          failedBatches: failedBatches,
          selectedChapters: selectedChapters,
          selectedMetadata: selectedMetadata,
          onReset: item.isMetadata
              ? onResetMetadata
              : (item.isBatchLevel
                    ? () => onResetBatch(item)
                    : () => onResetChapter(item, item.chapterIndices.first)),
          onEditTitle: onEditTitle == null || item.isMetadata
              ? null
              : () => onEditTitle!(item),
        );
      },
    );
  }
}
