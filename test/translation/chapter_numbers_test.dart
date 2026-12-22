import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';

import '../helpers/texts.dart';

void main() {
  final items = chapterListItems([
    for (var i = 0; i < 6; i++) listedChapter(i),
  ]);

  test('rows are numbered by their place in the book', () {
    expect(chapterNumbersOf(items, 0), [null, '1', '2', '3', '4', '5', '6']);
    // A web novel imported from chapter 101 on.
    expect(chapterNumbersOf(items, 100).skip(1).take(2), ['101', '102']);
  });

  test('a range selects the untranslated chapters between both ends', () {
    expect(untranslatedChaptersBetween(items, {2}, 2, 5), {1, 3, 4});
    expect(untranslatedChaptersBetween(items, const {}, 3, null), {2, 3, 4, 5});
    expect(untranslatedChaptersBetween(items, const {}, 4, 4), {3});
  });
}
