import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/presentation/reader_paginator.dart';
import 'package:honyakuai/features/reader/presentation/reader_settings.dart';
import 'package:honyakuai/features/reader/presentation/reader_typography.dart';

ReaderChapter longChapter() => ReaderChapter(
  key: 'c1',
  title: 'One',
  blocks: [
    ReaderTextBlock(StyledText.plain('One'), kind: TextBlockKind.chapterTitle),
    for (var i = 0; i < 30; i++)
      ReaderTextBlock(
        StyledText.plain(List.filled(12 + i % 7 * 9, 'word$i').join(' ')),
        ref: ParagraphRef(1, i + 1),
      ),
    const ReaderImageBlock(ReaderImageRef.archive('big.jpg'), fullPage: true),
    ReaderTextBlock(StyledText.plain('The end.')),
  ],
);

List<ReaderPageLayout> paginate(Size size, {double fontSize = 16}) =>
    ReaderPaginator(
      typography: ReaderTypography(
        ReaderSettings(fontSize: fontSize, font: ReaderFont.system),
        ReaderColors.light,
        TextScaler.noScaling,
      ),
      pageSize: size,
      imageSize: (_) => const Size(800, 1200),
    ).paginate(longChapter());

void main() {
  testWidgets('pages fit and cover every word once, in order', (tester) async {
    const size = Size(320, 480);
    final pages = paginate(size);
    expect(pages.length, greaterThan(3));

    final chapter = longChapter();
    final seen = <int, int>{}; // block -> next expected offset
    for (final page in pages) {
      var used = 0.0;
      for (final item in page.items) {
        used += item.gapBefore;
        if (item is TextSlice) {
          used += item.height;
          final expected = seen[item.block] ?? 0;
          final text =
              (chapter.blocks[item.block] as ReaderTextBlock).text.plain;
          // Only spaces may be skipped between slices.
          expect(text.substring(expected, item.start).trim(), isEmpty);
          seen[item.block] = item.end;
        } else if (item is ImageSlot) {
          used += item.size.height;
          expect(page.items, hasLength(1));
          expect(page.centered, isTrue);
        }
      }
      expect(used, lessThanOrEqualTo(size.height + 0.5));
    }
    for (var i = 0; i < chapter.blocks.length; i++) {
      final block = chapter.blocks[i];
      if (block is ReaderTextBlock) {
        expect(seen[i], block.text.length, reason: 'block $i');
      }
    }
  });

  testWidgets('larger text or a smaller window means more pages', (
    tester,
  ) async {
    final normal = paginate(const Size(320, 480)).length;
    expect(
      paginate(const Size(320, 480), fontSize: 24).length,
      greaterThan(normal),
    );
    expect(paginate(const Size(640, 900)).length, lessThan(normal));
  });

  testWidgets('a page knows the place it shows', (tester) async {
    final pages = paginate(const Size(320, 480));
    final (block, offset) = pages[2].anchor;
    expect(pages[2].contains(block, offset), isTrue);
    expect(pages[1].contains(block, offset), isFalse);
  });
}
