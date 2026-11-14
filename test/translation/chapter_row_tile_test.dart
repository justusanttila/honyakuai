import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';

void main() {
  testWidgets('a long chapter title wraps instead of being cut', (tester) async {
    const title = 'Chapter 12: The night the hero finally learned what the '
        'old swordsman had meant all along, and why he never came back';
    final selection = ValueNotifier<Set<int>>({});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChapterRowTile(
          item: ChapterSelectionDisplayItem(
            isBatchLevel: false,
            label: title,
            chapterIndices: const [12],
          ),
          translatedChapters: const {},
          translatedBatches: const {},
          failedBatches: const {},
          selectedChapters: selection,
          selectedMetadata: ValueNotifier(false),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    final text = tester.widget<Text>(find.text(title));
    expect(text.maxLines, isNull);
    expect(text.overflow, isNot(TextOverflow.ellipsis));

    // More than one line tall.
    expect(tester.getSize(find.text(title)).height, greaterThan(30));

    await tester.tap(find.text(title));
    expect(selection.value, {12});
  });
}
