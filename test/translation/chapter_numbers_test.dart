import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';

ChapterSelectionDisplayItem _row(List<int> chapters) =>
    ChapterSelectionDisplayItem(
      isBatchLevel: chapters.length > 1,
      label: 'row',
      chapterIndices: chapters,
    );

void main() {
  final items = [
    ChapterSelectionDisplayItem(
      isBatchLevel: false,
      isMetadata: true,
      label: 'Book Metadata',
      chapterIndices: const [],
    ),
    _row([0]),
    _row([1, 2, 3]),
    _row([4]),
    _row([5]),
  ];

  test('rows are numbered by their place in the book', () {
    final numbers = chapterNumbersOf(items);
    expect(numbers.first, isNull);
    expect(chapterNumberLabel(numbers[1], 0), '1');
    expect(chapterNumberLabel(numbers[2], 0), '2–4');
    expect(chapterNumberLabel(numbers[4], 0), '6');
    // A web novel imported from chapter 101 on.
    expect(chapterNumberLabel(numbers[1], 100), '101');
    expect(chapterNumberLabel(numbers[2], 100), '102–104');
  });

  test('a range selects the untranslated chapters between both ends', () {
    expect(untranslatedChaptersBetween(items, {2}, 2, 5), {1, 3, 4});
    expect(untranslatedChaptersBetween(items, const {}, 3, null), {2, 3, 4, 5});
    expect(untranslatedChaptersBetween(items, const {}, 4, 4), {3});
    expect(untranslatedChaptersFrom(items, {5}, 5), {4});
  });
}
