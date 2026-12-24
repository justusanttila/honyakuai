/// What a PDF says of its text: characters and where each one is printed.
/// A PDF knows no lines, paragraphs or chapters; `PdfLayout` finds them.
class PdfText {
  const PdfText({
    required this.pages,
    this.outline = const [],
    this.title,
    this.author,
  });

  final List<PdfPageText> pages;

  /// The bookmarks a reading app lists as contents.
  final List<PdfBookmark> outline;

  final String? title;
  final String? author;
}

class PdfPageText {
  const PdfPageText({
    required this.width,
    required this.height,
    required this.chars,
  });

  final double width;
  final double height;

  /// In the order the file prints them.
  final List<PdfChar> chars;
}

/// A character in the box it is printed in, measured from the page's top
/// left corner.
class PdfChar {
  const PdfChar(
    this.code, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.isItalic = false,
    this.isTurned = false,
  });

  final int code;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final bool isItalic;

  /// Whether it stands on its side, as a Latin word in a column does.
  final bool isTurned;

  double get width => right - left;
  double get height => bottom - top;
  double get middleX => (left + right) / 2;
  double get middleY => (top + bottom) / 2;
  bool get isSpace => code == 0x20 || code == 0xA0 || code == 0x09;
}

class PdfBookmark {
  const PdfBookmark(this.title, {required this.page, required this.level});

  final String title;

  /// Counted from 0.
  final int page;

  /// 1 for the outermost.
  final int level;
}
