import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/reader_document.dart';
import 'reader_typography.dart';

/// One thing on a page.
sealed class PageItem {
  const PageItem(this.block, this.gapBefore);

  /// Index of the block in its chapter.
  final int block;

  /// Space above the item.
  final double gapBefore;
}

/// The part [start]..[end] of a text block.
class TextSlice extends PageItem {
  const TextSlice(
    super.block,
    super.gapBefore,
    this.start,
    this.end,
    this.height,
  );

  final int start;
  final int end;
  final double height;
}

class ImageSlot extends PageItem {
  const ImageSlot(super.block, super.gapBefore, this.size);

  final Size size;
}

class ReaderPageLayout {
  const ReaderPageLayout(this.items, {this.centered = false});

  final List<PageItem> items;

  /// A page holding one picture, drawn in the middle.
  final bool centered;

  /// Where the page starts: the block and the offset into its text.
  (int, int) get anchor => switch (items.firstOrNull) {
    TextSlice(:final block, :final start) => (block, start),
    ImageSlot(:final block) => (block, 0),
    null => (0, 0),
  };

  /// Whether the page shows [offset] of [block].
  bool contains(int block, int offset) {
    for (final item in items) {
      if (item.block != block) continue;
      if (item is ImageSlot) return true;
      if (item is TextSlice && offset >= item.start && offset < item.end) {
        return true;
      }
    }
    return false;
  }
}

/// Splits a chapter into pages of [pageSize], measuring text with the same
/// styles the pages are painted with.
class ReaderPaginator {
  ReaderPaginator({
    required this.typography,
    required this.pageSize,
    required this.imageSize,
  });

  final ReaderTypography typography;

  /// The area text goes in, without margins.
  final Size pageSize;

  /// The size in pixels of a loaded picture, or null if it failed.
  final Size? Function(ReaderImageRef ref) imageSize;

  double get _width => pageSize.width;
  double get _height => pageSize.height;

  List<ReaderPageLayout> paginate(ReaderChapter chapter) {
    final pages = <ReaderPageLayout>[];
    var items = <PageItem>[];
    var used = 0.0;

    void newPage({bool centered = false}) {
      if (items.isEmpty) return;
      pages.add(ReaderPageLayout(items, centered: centered));
      items = [];
      used = 0;
    }

    double gapFor(int index) {
      if (items.isEmpty) return 0;
      final previous = chapter.blocks[index - 1];
      if (previous is ReaderTextBlock &&
          previous.kind == TextBlockKind.chapterTitle) {
        return typography.afterTitle;
      }
      if (previous is ReaderSceneGap) return typography.sceneGap;
      return typography.gapBefore(chapter.blocks[index]);
    }

    for (var i = 0; i < chapter.blocks.length; i++) {
      final block = chapter.blocks[i];
      switch (block) {
        // Placed as the space above the block after it.
        case ReaderSceneGap():
          continue;
        case ReaderImageBlock():
          final natural = imageSize(block.image);
          if (natural == null || natural.isEmpty) continue;
          if (block.fullPage) {
            newPage();
            items.add(ImageSlot(i, 0, _fit(natural, _width, _height)));
            newPage(centered: true);
            continue;
          }
          var gap = gapFor(i);
          var size = _fit(natural, _width, _height * 0.95);
          final room = _height - used - gap;
          if (size.height > room) {
            final shrunk = _fit(natural, _width, room);
            // Shrink a little to stay on this page; otherwise move on.
            if (room > _height * 0.4 && shrunk.height >= size.height * 0.75) {
              size = shrunk;
            } else {
              newPage();
              gap = 0;
            }
          }
          items.add(ImageSlot(i, gap, size));
          used += gap + size.height;

        case ReaderTextBlock():
          _placeText(
            chapter,
            i,
            block,
            () => items,
            () => used,
            (v) => used = v,
            gapFor,
            newPage,
          );
      }
    }
    newPage();
    if (pages.isEmpty) pages.add(const ReaderPageLayout([]));
    return pages;
  }

  void _placeText(
    ReaderChapter chapter,
    int index,
    ReaderTextBlock block,
    List<PageItem> Function() items,
    double Function() used,
    void Function(double) setUsed,
    double Function(int) gapFor,
    void Function() newPage,
  ) {
    final style = typography.styleFor(block);
    final align = typography.alignFor(block);
    final lineHeight =
        typography.textScaler.scale(style.fontSize!) * (style.height ?? 1.2);
    var start = 0;
    final text = block.text;

    while (start < text.length) {
      final gap = gapFor(index);
      final painter = TextPainter(
        // Wrapped the way a Text widget under [ReaderTypography.body] as
        // the default style wraps it, so both break lines alike.
        text: TextSpan(
          style: typography.body,
          children: [typography.span(block, text.slice(start, text.length))],
        ),
        textAlign: align,
        textDirection: TextDirection.ltr,
        textScaler: typography.textScaler,
      )..layout(maxWidth: _width);
      try {
        final room = _height - used() - gap;
        final isHeading =
            block.kind == TextBlockKind.heading ||
            block.kind == TextBlockKind.chapterTitle;
        // Keep a heading with at least two lines of what follows it.
        final needed = isHeading
            ? painter.height + lineHeight * 2
            : painter.height;
        if (needed <= room || (isHeading && items().isEmpty)) {
          items().add(
            TextSlice(index, gap, start, text.length, painter.height),
          );
          setUsed(used() + gap + painter.height);
          return;
        }

        final lines = painter.computeLineMetrics();
        var fit = 0;
        for (final line in lines) {
          if (line.baseline + line.descent <= room + 0.5) {
            fit++;
          } else {
            break;
          }
        }
        final pageEmpty = items().isEmpty;
        // Move a heading whole, and don't leave one lonely line of a
        // longer paragraph at the bottom of a page.
        if (!pageEmpty &&
            (isHeading || fit == 0 || (fit == 1 && lines.length > 2))) {
          newPage();
          continue;
        }
        if (pageEmpty) fit = math.max(fit, 1);
        if (fit >= lines.length) {
          items().add(
            TextSlice(index, gap, start, text.length, painter.height),
          );
          setUsed(used() + gap + painter.height);
          return;
        }
        // The part that stays on this page is drawn as text of its own,
        // and text cut short can break into lines differently from the
        // whole (a break before a dash, say, may no longer be taken), so
        // measure that part alone and give back lines until it fits.
        // Trusting the whole paragraph's lines let a page's last line run
        // under its bottom edge.
        var cut = 0;
        var height = 0.0;
        while (true) {
          final next = lines[fit];
          cut = painter
              .getPositionForOffset(Offset(0, next.baseline - next.ascent + 1))
              .offset;
          if (cut <= 0) break;
          height = _measure(block, text.slice(start, start + cut), align);
          if (height <= room + 0.5 || fit == 1) break;
          fit--;
        }
        if (cut <= 0) {
          // Nothing could be split off; place it all to avoid a loop.
          items().add(
            TextSlice(index, gap, start, text.length, painter.height),
          );
          setUsed(used() + gap + painter.height);
          newPage();
          return;
        }
        if (!pageEmpty &&
            (height > room + 0.5 || (fit == 1 && lines.length > 2))) {
          newPage();
          continue;
        }
        items().add(TextSlice(index, gap, start, start + cut, height));
        setUsed(used() + gap + height);
        newPage();
        start += cut;
        // A new page starts with the next word, not with a space.
        while (start < text.length && text.plain[start] == ' ') {
          start++;
        }
      } finally {
        painter.dispose();
      }
    }
  }

  /// The height of [text] of [block] laid out on its own, as a page
  /// draws it.
  double _measure(ReaderTextBlock block, StyledText text, TextAlign align) {
    final painter = TextPainter(
      text: TextSpan(
        style: typography.body,
        children: [typography.span(block, text)],
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      textScaler: typography.textScaler,
    )..layout(maxWidth: _width);
    try {
      return painter.height;
    } finally {
      painter.dispose();
    }
  }

  static Size _fit(Size natural, double maxWidth, double maxHeight) {
    var scale = math.min(maxWidth / natural.width, maxHeight / natural.height);
    // Small pictures such as decorations or glyphs stay small.
    if (natural.width < 160 && natural.height < 160) {
      scale = math.min(scale, 1.0);
    }
    return Size(natural.width * scale, natural.height * scale);
  }
}
