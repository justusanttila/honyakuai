import 'package:material_ui/material_ui.dart';

import 'chapter_row_tile.dart';
import 'chapter_run_marks.dart';
import 'chapter_selection_display_utils.dart';

/// The chapter list, as a sliver for a [CustomScrollView].
class ChapterListView extends StatelessWidget {
  const ChapterListView({
    super.key,
    required this.items,
    required this.failedChapters,
    required this.selectedChapters,
    required this.onReset,
    this.onEditTitle,
    this.onSuggestedTitle,
    this.numbers,
    this.runMarks = ChapterRunMarks.none,
  });

  final List<ChapterListItem> items;

  /// Chapters that failed in the latest run.
  final Set<int> failedChapters;
  final ValueNotifier<Set<int>> selectedChapters;

  /// Deletes the translation of a row.
  final void Function(ChapterListItem item) onReset;
  final void Function(ChapterListItem item)? onEditTitle;

  /// Shows the title suggested for a chapter beside the one it has.
  final void Function(ChapterListItem item)? onSuggestedTitle;

  /// Each row's chapter number, in [items]' order.
  final List<String?>? numbers;

  /// Rows being translated or waiting to be.
  final ChapterRunMarks runMarks;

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
          failedChapters: failedChapters,
          selectedChapters: selectedChapters,
          onReset: () => onReset(item),
          onEditTitle: onEditTitle == null ? null : () => onEditTitle!(item),
          onSuggestedTitle: onSuggestedTitle == null
              ? null
              : () => onSuggestedTitle!(item),
        );
      },
    );
  }
}
