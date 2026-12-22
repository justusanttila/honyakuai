import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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
  test('the original of an untranslated paragraph is gray', () {
    final typography = ReaderTypography(
      const ReaderSettings(),
      ReaderColors.light,
      TextScaler.noScaling,
    );
    Color? colorOf({required bool untranslated}) => typography
        .styleFor(
          ReaderTextBlock(StyledText.plain('あ'), untranslated: untranslated),
        )
        .color;
    expect(colorOf(untranslated: true), ReaderColors.light.muted);
    expect(colorOf(untranslated: false), ReaderColors.light.text);
  });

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

  testWidgets('a page cut short never runs past the bottom, with real text', (
    tester,
  ) async {
    // The test font breaks lines too simply to show this; the bundled
    // reading font does.
    await tester.runAsync(() async {
      final loader = FontLoader(merriweather);
      for (final file in ['Regular', 'Italic', 'Bold', 'BoldItalic']) {
        final bytes = File(
          'assets/fonts/merriweather/Merriweather-$file.ttf',
        ).readAsBytesSync();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
      await loader.load();
    });

    // Laid out whole, this paragraph breaks before the dash, after
    // "knight"; the part cut off before the dash, laid out alone, needs a
    // third line. Measured from the whole, the page's last line was cut.
    const paragraph =
        'Hm? sword Aldric’s she Yes! Yes! (sigh) she quietly Yes! know… '
        'knight— Hm? don’t dungeon she Lord';
    final typography = ReaderTypography(
      const ReaderSettings(fontSize: 18, lineHeight: 1.6),
      ReaderColors.light,
      const TextScaler.linear(1.1),
    );
    const width = 343.4;
    for (var height = 120.0; height < 400; height += 7.3) {
      final chapter = ReaderChapter(
        key: 'c',
        title: 'T',
        blocks: [
          for (var i = 0; i < 6; i++)
            ReaderTextBlock(
              StyledText.plain(paragraph),
              ref: ParagraphRef(1, i + 1),
            ),
        ],
      );
      final pages = ReaderPaginator(
        typography: typography,
        pageSize: Size(width, height),
        imageSize: (_) => null,
      ).paginate(chapter);
      for (final page in pages) {
        var drawn = 0.0;
        for (final item in page.items.cast<TextSlice>()) {
          final block = chapter.blocks[item.block] as ReaderTextBlock;
          final painter = TextPainter(
            text: TextSpan(
              style: typography.body,
              children: [
                typography.span(block, block.text.slice(item.start, item.end)),
              ],
            ),
            textAlign: typography.alignFor(block),
            textDirection: TextDirection.ltr,
            textScaler: typography.textScaler,
          )..layout(maxWidth: width);
          expect(painter.height, closeTo(item.height, 0.01));
          drawn += item.gapBefore + painter.height;
          painter.dispose();
        }
        expect(drawn, lessThanOrEqualTo(height + 0.5), reason: 'h=$height');
      }
    }
  });

  testWidgets('a scene break is a wider gap, and none at the top of a page', (
    tester,
  ) async {
    final typography = ReaderTypography(
      ReaderSettings(fontSize: 16, font: ReaderFont.system),
      ReaderColors.light,
      TextScaler.noScaling,
    );
    final line = StyledText.plain('A short line.');
    final chapter = ReaderChapter(
      key: 'c1',
      title: 'One',
      blocks: [
        ReaderTextBlock(line),
        ReaderTextBlock(line),
        const ReaderSceneGap(),
        ReaderTextBlock(line),
      ],
    );
    ReaderPaginator paginator(double height) => ReaderPaginator(
      typography: typography,
      pageSize: Size(320, height),
      imageSize: (_) => null,
    );

    final page = paginator(480).paginate(chapter).single;
    expect([for (final item in page.items) item.block], [0, 1, 3]);
    expect(page.items[1].gapBefore, typography.paragraphGap);
    expect(page.items[2].gapBefore, typography.sceneGap);
    expect(typography.sceneGap, greaterThan(typography.paragraphGap * 2));

    // A page that holds two lines: the third starts the next page flush.
    final lineHeight = (page.items[0] as TextSlice).height;
    final pages = paginator(
      lineHeight * 2 + typography.paragraphGap + 1,
    ).paginate(chapter);
    expect(pages, hasLength(2));
    expect(pages[1].items.single.block, 3);
    expect(pages[1].items.single.gapBefore, 0);
  });
}
