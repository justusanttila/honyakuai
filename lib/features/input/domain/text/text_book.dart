import '../../../translation/data/models/translatable_chapter.dart';
import '../book_input_parser.dart';
import '../syosetu_html_parser.dart';
import 'chapter_headings.dart';

/// A paragraph of a book read from a file that only holds lines of text.
class BookLine {
  BookLine(
    this.text, {
    String? html,
    this.gapBefore = false,
    this.blankBefore = false,
    this.blankAfter = false,
    this.level,
    this.picture,
  }) : html = html ?? escape(text);

  /// The picture kept at [path], on a line of its own.
  BookLine.picture(String path) : this('', picture: path);

  /// The path of the picture this line is, if it is one.
  final String? picture;

  /// Its words, without any marks.
  String text;

  /// Its words as a chapter's HTML holds them.
  String html;

  /// Whether a break between scenes comes before it.
  bool gapBefore;

  /// Whether there is space between it and the lines around it.
  bool blankBefore;
  bool blankAfter;

  bool get alone => blankBefore && blankAfter;

  /// 1 to 6 for a heading, null for text.
  int? level;

  static String escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

/// A chapter being put together.
class _Part {
  _Part(this.title);
  String? title;
  final List<BookLine> lines = [];
}

/// Makes a book of [lines]: finds its chapters, and its title and author
/// where the text says them.
///
/// Headings the file marks (`BookLine.level`) count first. A text that
/// marks none is searched for lines that read as headings, and one without
/// any is one chapter, or, when that would be too long to work with,
/// several numbered ones. The book is called [title] when the file names
/// it, else what its first lines say, else [fallbackTitle].
BookParseResult bookOfLines(
  List<BookLine> lines, {
  required String fallbackTitle,
  String? title,
  String? author,
}) {
  final book = lines
      .where((l) => l.picture != null || l.text.trim().isNotEmpty)
      .toList();
  // Pictures before the text don't hide its title; they go back to the
  // start of the first chapter.
  final before = book.takeWhile((l) => l.picture != null).toList();
  book.removeRange(0, before.length);
  if (book.every((l) => l.level == null)) _markHeadings(book);

  // One heading of the highest level above all others is the book's title.
  final levels = {for (final l in book) ?l.level}.toList()..sort();
  if (levels.length > 1 &&
      book.where((l) => l.level == levels.first).length == 1 &&
      book.indexWhere((l) => l.level != null) ==
          book.indexWhere((l) => l.level == levels.first) &&
      book.indexWhere((l) => l.level != null) == 0) {
    title ??= book.first.text;
    book.removeAt(0);
    levels.removeAt(0);
  }

  // Chapters begin at the highest level there are several of; what is
  // under it stays in the text as a heading.
  final splitAt = levels.firstWhere(
    (level) => book.where((l) => l.level == level).length > 1,
    orElse: () => levels.isEmpty ? 0 : levels.last,
  );
  var parts = [_Part(null)];
  for (final line in book) {
    if (line.level != null && line.level! <= splitAt) {
      parts.add(_Part(line.text));
    } else {
      parts.last.lines.add(line);
    }
  }
  parts = _withoutContents(parts);

  final front = parts.first;
  if (front.title == null &&
      parts.length > 1 &&
      front.lines.where((l) => l.picture == null).length <= 2) {
    // A line or two before the first chapter: the title and who wrote it.
    if (front.lines.every((l) => !ChapterHeadings.looksLikeText(l.text))) {
      final names = [
        for (final l in front.lines)
          if (l.picture == null) l.text.trim(),
      ];
      if (title == null && names.isNotEmpty) title = names.removeAt(0);
      if (author == null && names.isNotEmpty) {
        author = authorOf(names.removeAt(0));
      }
      if (names.isEmpty) {
        before.addAll(front.lines.where((l) => l.picture != null));
        parts.removeAt(0);
      }
    }
  }
  if (parts.first.title == null && parts.first.lines.isEmpty) {
    parts.removeAt(0);
  }
  if (parts.isNotEmpty) parts.first.lines.insertAll(0, before);

  final bookTitle = (title ?? '').trim().isEmpty ? fallbackTitle : title!;
  if (parts.length == 1 && parts.single.title == null) {
    parts = _inPieces(parts.single);
  }
  return BookParseResult(
    title: bookTitle.trim(),
    author: (author ?? '').trim().isEmpty ? 'Unknown Author' : author!.trim(),
    chapters: [
      for (final (i, part) in parts.indexed)
        TranslatableChapter(
          id: 'chapter_$i',
          title: part.title?.trim() ?? bookTitle.trim(),
          htmlContent: _htmlOf(part.lines),
          htmlPrefix: '',
          htmlSuffix: '',
          imageRefs: [for (final line in part.lines) ?line.picture],
          originalFilename: 'chapter_$i.xhtml',
          pageType: 'chapter',
          sourceHref: 'chapter_$i.xhtml',
        ),
    ],
  );
}

/// The name in a line such as `by Jane Doe`, `作者：…` or `*Jane Doe*`.
String authorOf(String line) => line
    .replaceFirst(
      RegExp(
        r'^(?:by\s+|(?:author|作者|著者|作|著|저자|지은이)\s*[:：]\s*)',
        caseSensitive: false,
      ),
      '',
    )
    .replaceFirst(RegExp(r'\s*[　 ]著$'), '')
    .trim();

String _htmlOf(List<BookLine> lines) {
  final out = StringBuffer();
  var pictures = 0;
  for (final (i, line) in lines.indexed) {
    if (line.picture != null) {
      out.write('<p>{{IMG:${pictures++}}}</p>');
      continue;
    }
    if (line.gapBefore && i > 0) out.write(SyosetuHtmlParser.sceneGapHtml);
    final tag = line.level == null ? 'p' : 'h${line.level}';
    out.write('<$tag>${line.html}</$tag>');
  }
  return out.toString();
}

/// Marks the lines of an unmarked text that read as headings.
void _markHeadings(List<BookLine> lines) {
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final text = line.text.trim();
    final besideHeading =
        i > 0 && lines[i - 1].level != null ||
        i + 1 < lines.length &&
            ChapterHeadings.isLikely(lines[i + 1].text.trim());
    if (ChapterHeadings.isCertain(text) ||
        ChapterHeadings.isLikely(text) &&
            (line.alone ||
                besideHeading ||
                line.blankBefore && ChapterHeadings.isBareNumber(text))) {
      final title = ChapterHeadings.marked.firstMatch(text)?.group(1) ?? text;
      line
        ..level = 1
        ..text = title.replaceAllMapped(
          RegExp(r'([ \t　])[ \t　]+'),
          (m) => m[1]!,
        );
    }
  }
  if (lines.any((l) => l.level != null)) {
    // `Chapter 1` with its name on the line below.
    for (var i = 0; i + 1 < lines.length; i++) {
      final next = lines[i + 1];
      if (lines[i].level != null &&
          next.level == null &&
          next.blankAfter &&
          ChapterHeadings.isBareNumber(lines[i].text) &&
          next.text.length <= 60 &&
          !ChapterHeadings.looksLikeText(next.text) &&
          i + 2 < lines.length &&
          lines[i + 2].level == null) {
        lines[i].text = '${lines[i].text} ${next.text.trim()}';
        lines.removeAt(i + 1);
      }
    }
    return;
  }
  // Chapters that have only a number: lines counting up from 1.
  final counted = <BookLine>[];
  var bare = true;
  var last = 0;
  for (final line in lines) {
    if (!line.alone) continue;
    final found = ChapterHeadings.numberOf(line.text.trim());
    if (found == null) continue;
    if (found.number != last + 1 && !(found.number == 1 && last > 1)) continue;
    last = found.number;
    bare = bare && found.bare;
    counted.add(line);
  }
  if (counted.length < (bare ? 2 : 3)) return;
  for (final line in counted) {
    line.level = 1;
  }
}

/// [parts] without the table of contents, whose headings have nothing
/// under them and come again later. Any other empty heading is a part's or
/// volume's, and goes before the title of its first chapter.
List<_Part> _withoutContents(List<_Part> parts) {
  String key(String title) => title
      .replaceFirst(RegExp(r'[\s.…·・]{2,}[0-9０-９]+$'), '')
      .replaceAll(RegExp(r'[\s　]'), '')
      .toLowerCase();
  final left = <String, int>{};
  for (final part in parts) {
    if (part.title case final title?) {
      left.update(key(title), (n) => n + 1, ifAbsent: () => 1);
    }
  }
  final out = <_Part>[];
  final waiting = <String>[];
  for (final part in parts) {
    final title = part.title;
    if (title == null) {
      out.add(part);
      continue;
    }
    final again = left.update(key(title), (n) => n - 1) > 0;
    if (part.lines.isEmpty) {
      if (!again) waiting.add(title);
      continue;
    }
    part.title = [...waiting, title].join(' ');
    waiting.clear();
    out.add(part);
  }
  if (waiting.isNotEmpty && out.isNotEmpty) {
    // Headings at the very end, with nothing after them.
    out.last.lines.addAll([
      for (final title in waiting) BookLine(title, gapBefore: true),
    ]);
  }
  return out;
}

/// How long a chapter made of a text without headings gets, in characters
/// that count as much as a Japanese one.
const _pieceLength = 20000;

/// [whole], or numbered pieces of it when it is long, cut at a break
/// between scenes where one is near.
List<_Part> _inPieces(_Part whole) {
  int lengthOf(BookLine line) =>
      line.text.runes.fold(0, (sum, rune) => sum + (rune < 0x1100 ? 1 : 3));
  const limit = _pieceLength * 3;
  final total = whole.lines.fold(0, (sum, l) => sum + lengthOf(l));
  if (total <= limit * 1.5) return [whole];
  final pieces = [_Part('1')];
  var length = 0;
  for (final line in whole.lines) {
    if (length >= limit || line.gapBefore && length > limit * 0.6) {
      pieces.add(_Part('${pieces.length + 1}'));
      length = 0;
    }
    pieces.last.lines.add(line);
    length += lengthOf(line);
  }
  return pieces;
}
