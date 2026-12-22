import 'package:material_ui/material_ui.dart';

import 'chapter_row_tile.dart';
import 'chapter_run_marks.dart';
import 'chapter_selection_display_utils.dart';

/// The chapter list, as a sliver for a [CustomScrollView].
class ChapterListView extends StatelessWidget {
  const ChapterListView({
    super.key,
    required this.items,
    required this.metadataTranslated,
    required this.failedChapters,
    required this.selectedChapters,
    required this.selectedMetadata,
    required this.onReset,
    this.onEditTitle,
    this.numbers,
    this.runMarks = ChapterRunMarks.none,
    this.metadataStarted = false,
  });

  final List<ChapterListItem> items;

  /// Whether all of the book's details are translated.
  final bool metadataTranslated;

  /// Chapters that failed in the latest run.
  final Set<int> failedChapters;
  final ValueNotifier<Set<int>> selectedChapters;
  final ValueNotifier<bool> selectedMetadata;

  /// Deletes the translation of a row.
  final void Function(ChapterListItem item) onReset;
  final void Function(ChapterListItem item)? onEditTitle;

  /// Each row's chapter number, in [items]' order.
  final List<String?>? numbers;

  /// Rows being translated or waiting to be.
  final ChapterRunMarks runMarks;

  /// Whether some of the metadata is translated, so it can be reset though
  /// the rest still waits.
  final bool metadataStarted;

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
          metadataTranslated: metadataTranslated,
          metadataStarted: metadataStarted,
          failedChapters: failedChapters,
          selectedChapters: selectedChapters,
          selectedMetadata: selectedMetadata,
          onReset: () => onReset(item),
          onEditTitle: onEditTitle == null || item.isMetadata
              ? null
              : () => onEditTitle!(item),
        );
      },
    );
  }
}
