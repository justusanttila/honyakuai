import 'dart:math';

import '../text/chapter_headings.dart';
import '../text/plain_text_lines.dart';
import '../text/text_book.dart';
import 'pdf_text.dart';

/// Puts the characters of a PDF's pages together into paragraphs and
/// headings.
///
/// Text set in columns from right to left, as Japanese novels are, is laid
/// on its side first: along a line is then always [_Glyph.start] to
/// [_Glyph.end], and from line to line always [_Glyph.across].
class PdfLayout {
  PdfLayout(this.pdf);

  final PdfText pdf;

  /// The paragraphs and headings, without page numbers and running titles.
  List<BookLine> lines() {
    final pages = [for (final page in pdf.pages) _linesOf(page)];
    final body = _commonest([
      for (final page in pages)
        for (final line in page) (value: line.size, weight: line.glyphs.length),
    ], step: 0.25);
    if (body == null) return const [];
    final pictures = [
      for (final (i, page) in pdf.pages.indexed)
        _placed(page, vertical: pages[i].firstOrNull?.vertical ?? false),
    ];
    _dropPageFurniture(pages, body);
    for (final page in pages) {
      _attachInitials(page, body);
      _attachReadings(page, body);
    }
    return _Paragraphs(pages, pictures, pdf.outline, body).build();
  }

  /// The pictures of [page], measured like its lines and in their order.
  static List<_Picture> _placed(PdfPageText page, {required bool vertical}) => [
    for (final p in page.pictures)
      vertical
          ? _Picture(
              p.picture.path,
              start: p.top,
              end: p.bottom,
              from: page.width - p.right,
              to: page.width - p.left,
            )
          : _Picture(
              p.picture.path,
              start: p.left,
              end: p.right,
              from: p.top,
              to: p.bottom,
            ),
  ]..sort((a, b) => a.across.compareTo(b.across));

  /// The lines printed on [page], in reading order.
  static List<_Line> _linesOf(PdfPageText page) {
    final chars = [
      for (final c in page.chars)
        if (c.width > 0 && c.height > 0 && c.code >= 0x20 || c.code == 2) c,
    ];
    final vertical = _isVertical(chars);
    if (vertical) {
      _dropAcross(chars);
    } else {
      // A mark or a notice printed up the side of the page.
      chars.removeWhere((c) => c.isTurned);
    }
    final lines = <_Line>[];
    _Line? line;
    PdfChar? last;
    for (final c in chars) {
      final glyph = _Glyph(c, sideways: vertical, pageWidth: page.width);
      final previous = last;
      last = c;
      if (line != null && previous != null) {
        final before = line.glyphs.last;
        final size = max(before.size, glyph.size);
        final sameLine =
            (before.across - glyph.across).abs() < size * 0.45 &&
            glyph.start > before.start - size * 0.1 &&
            glyph.start - before.end <
                size * (before.char.isSpace || glyph.char.isSpace ? 3 : 1.5);
        // A small character over or after a large one is a line of its own
        // (a reading, a note's number), as is a large one after small ones.
        final sameSize =
            min(before.size, glyph.size) > size * 0.7 ||
            glyph.char.isSpace ||
            before.char.isSpace;
        if (sameLine && sameSize) {
          line.glyphs.add(glyph);
          continue;
        }
      }
      line = _Line([glyph], page: page, vertical: vertical);
      lines.add(line);
    }
    lines.removeWhere((l) => l.glyphs.every((g) => g.char.isSpace));
    return _joined(lines);
  }

  /// Takes what stands above and below the columns of [chars] off them:
  /// page numbers and running titles, set across the page.
  static void _dropAcross(List<PdfChar> chars) {
    var top = double.infinity;
    var bottom = 0.0;
    var run = 1;
    for (var i = 1; i <= chars.length; i++) {
      final goesOn =
          i < chars.length &&
          (chars[i - 1].middleX - chars[i].middleX).abs() <
              chars[i].width * 0.3 &&
          chars[i].top > chars[i - 1].top;
      if (goesOn) {
        run++;
        continue;
      }
      if (run >= 4) {
        top = min(top, chars[i - run].top);
        bottom = max(bottom, chars[i - 1].bottom);
      }
      run = 1;
    }
    if (bottom == 0) return;
    chars.removeWhere((c) => c.bottom < top || c.top > bottom);
  }

  /// Whether [chars] run down the page: Japanese or Chinese characters each
  /// below the one before.
  static bool _isVertical(List<PdfChar> chars) {
    var down = 0;
    var along = 0;
    for (var i = 1; i < chars.length; i++) {
      final a = chars[i - 1];
      final b = chars[i];
      if (a.code < 0x2E80 || b.code < 0x2E80) continue;
      if ((a.middleX - b.middleX).abs() < a.width * 0.3 && b.top > a.top) {
        down++;
      }
      if ((a.middleY - b.middleY).abs() < a.height * 0.3 && b.left > a.left) {
        along++;
      }
    }
    return down > along;
  }

  /// [pieces] with those on one line put together: a line is printed in
  /// several pieces where its font changes or a reading comes between.
  static List<_Line> _joined(List<_Line> pieces) {
    var lines = pieces;
    int before;
    // Two pieces far apart meet once the one between them is in place.
    do {
      before = lines.length;
      lines = _joinedOnce(lines);
    } while (lines.length < before);
    return _inReadingOrder(lines);
  }

  static List<_Line> _joinedOnce(List<_Line> pieces) {
    final lines = <_Line>[];
    for (final piece in pieces) {
      final line = lines.where((l) => _belongTogether(l, piece)).firstOrNull;
      if (line == null) {
        lines.add(piece);
      } else {
        line.glyphs
          ..addAll(piece.glyphs)
          ..sort((a, b) => a.start.compareTo(b.start));
      }
    }
    return lines;
  }

  static List<_Line> _inReadingOrder(List<_Line> lines) {
    // A page in one column is read from the top whatever order it was
    // printed in; in two, the order of printing is the best there is.
    var beside = 0;
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].across < lines[i - 1].across - lines[i].size * 3) beside++;
    }
    final columns =
        lines.length > 10 &&
        beside == 1 &&
        lines.where((a) => lines.any((b) => _areBeside(a, b))).length >
            lines.length * 0.5;
    if (!columns) lines.sort((a, b) => a.across.compareTo(b.across));
    return lines;
  }

  /// Whether [piece] goes on [line]: in a gap in it, or close to an end.
  static bool _belongTogether(_Line line, _Line piece) {
    final size = max(line.size, piece.size);
    if ((line.across - piece.across).abs() > size * 0.4 ||
        min(line.size, piece.size) < size * 0.7) {
      return false;
    }
    // Between words a justified line can have wide gaps.
    bool isNear(_Line a, _Line b) {
      final spaced = a.glyphs.last.char.isSpace || b.glyphs.first.char.isSpace;
      return b.start - a.end <= size * (spaced ? 3 : 1.5);
    }

    if (!isNear(line, piece) || !isNear(piece, line)) return false;
    bool overlap(_Glyph a, _Glyph b) =>
        a.start < b.end - size * 0.3 && a.end > b.start + size * 0.3;
    return !line._solid.any((g) => piece._solid.any((h) => overlap(g, h)));
  }

  static bool _areBeside(_Line a, _Line b) =>
      a != b &&
      (a.across - b.across).abs() < a.size * 0.5 &&
      (a.end < b.start || b.end < a.start);

  /// Takes page numbers and running titles off [pages]: what stands apart
  /// at the top or bottom of a page and counts the pages, or comes again at
  /// the same place on others.
  static void _dropPageFurniture(List<List<_Line>> pages, double body) {
    // The first or last row of a page: a title and a page number at its two
    // ends are lines of their own.
    List<_Line> rowOf(List<_Line> page, {required bool top}) {
      final edge = top ? page.first : page.last;
      return [
        for (final line in page)
          if ((line.across - edge.across).abs() < edge.size * 0.4) line,
      ]..sort((a, b) => a.start.compareTo(b.start));
    }

    String textOf(List<_Line> row) =>
        row.map((l) => l.text).join().replaceAll(RegExp(r'[\s\uFFFD]+'), '');

    // The number a page would have if it were the first one's place in the
    // file, so page numbers all give the same and chapter numbers don't.
    int? offsetOf(String text, int page) {
      final number = _numberOf(text);
      return number == null ? null : number - page;
    }

    String keyOf(String text, List<_Line> row) =>
        '${text.replaceAll(RegExp(r'[\d０-９]+'), '#')}'
        '@${row.first.across ~/ 6}';

    bool standsApart(List<_Line> page, List<_Line> row, {required bool top}) {
      final rest = page.where((l) => !row.contains(l)).toList();
      if (rest.length < 2) return true;
      if ((row.first.size - body).abs() > body * 0.06) return true;
      final steps = [
        for (var i = 1; i < rest.length; i++)
          rest[i].across - rest[i - 1].across,
      ]..sort();
      final step = top
          ? rest.first.across - row.first.across
          : row.first.across - rest.last.across;
      return step > steps[steps.length ~/ 2] * 1.25;
    }

    // Twice, for a title over a line of its own.
    for (var round = 0; round < 2; round++) {
      final offsets = <int, int>{};
      final keys = <String, int>{};
      void count<K>(Map<K, int> counts, K key) =>
          counts.update(key, (n) => n + 1, ifAbsent: () => 1);
      for (final (index, page) in pages.indexed) {
        if (page.isEmpty) continue;
        for (final top in const [true, false]) {
          final row = rowOf(page, top: top);
          final text = textOf(row);
          if (offsetOf(text, index) case final offset?) count(offsets, offset);
          count(keys, keyOf(text, row));
        }
      }
      final often = min(3, pages.length);
      for (final (index, page) in pages.indexed) {
        for (final top in const [true, false]) {
          if (page.isEmpty) continue;
          final row = rowOf(page, top: top);
          final text = textOf(row);
          final offset = offsetOf(text, index);
          final repeats = offset != null
              ? (offsets[offset] ?? 0) >= often
              : text.length < 80 && (keys[keyOf(text, row)] ?? 0) >= 3;
          if (repeats && standsApart(page, row, top: top)) {
            page.removeWhere(row.contains);
          }
        }
      }
    }
  }

  static final _pageNumber = RegExp(
    r'^[-–—~・\s\[]*(?:page|seite|p\.|s\.)?\s*(\d{1,4}|[０-９]{1,4}|[ivxl]{1,7})'
    r'(?:\s*(?:/|of|von|sur|de)\s*\d{1,4})?[-–—~・\s\]]*$',
    caseSensitive: false,
  );

  static int? _numberOf(String text) {
    final number = _pageNumber.firstMatch(text)?.group(1);
    return number == null
        ? null
        : ChapterHeadings.numberOf(number.toUpperCase())?.number;
  }

  /// Puts the large letter a chapter begins with into the line it stands
  /// before.
  static void _attachInitials(List<_Line> page, double body) {
    final initials = page
        .where((l) => l.size > body * 1.6 && l.text.trim().length <= 3)
        .toList();
    for (final initial in initials) {
      final beside = page
          .where(
            (l) =>
                l.size < initial.size * 0.7 &&
                (l.across - initial.across).abs() < initial.size * 0.6 &&
                l.start > initial.end - body * 0.3 &&
                l.start < initial.end + body * 1.5,
          )
          .toList();
      // Beside one line it could be a number before a title.
      if (beside.length < 2) continue;
      page.remove(initial);
      beside.first.initial = initial.text.trim();
      for (final line in beside.skip(1)) {
        line.goesOn = true;
      }
    }
  }

  /// Puts each reading printed beside a line (furigana) into the line,
  /// after the word it belongs to.
  static void _attachReadings(List<_Line> page, double body) {
    final small = page
        .where((l) => l.size < body * 0.68 && l.text.trim().length <= 24)
        .toList();
    for (final reading in small) {
      final line = page
          .where(
            (l) =>
                l.size > reading.size * 1.5 &&
                l.across > reading.across &&
                l.across - reading.across < l.size * 1.35 &&
                l.start < reading.end &&
                l.end > reading.start,
          )
          .fold<_Line?>(
            null,
            (best, l) => best == null || l.across < best.across ? l : best,
          );
      if (line == null) {
        // Left over from a word on another page.
        if (_onlyKana.hasMatch(reading.text)) page.remove(reading);
        continue;
      }
      page.remove(reading);
      for (final word in reading.words()) {
        _attach(word, line);
      }
    }
  }

  static final _kanji = RegExp(r'[\u3400-\u9fff\uf900-\ufaff々〆ヶ〇]');
  static final _onlyKana = RegExp(r'^[\u3040-\u30ff]+$');
  static final _isReading = RegExp(r'[\u3040-\u30ffA-Za-z・\u3400-\u9fff]');

  /// Puts the reading [word] over the characters of [line] it is centred
  /// on.
  static void _attach(List<_Glyph> word, _Line line) {
    final text = String.fromCharCodes([for (final g in word) g.char.code]);
    if (!_isReading.hasMatch(text)) return;
    final start = word.first.start;
    final end = word.last.end;
    final glyphs = line.glyphs;
    bool isKanji(int i) =>
        i >= 0 &&
        i < glyphs.length &&
        glyphs[i].reading == null &&
        _kanji.hasMatch(glyphs[i].text);
    ({int from, int to, double off})? best;
    for (var from = 0; from < glyphs.length; from++) {
      if (glyphs[from].end < start - line.size * 3) continue;
      if (glyphs[from].start > end) break;
      for (var to = from; to < glyphs.length && to < from + 12; to++) {
        final glyph = glyphs[to];
        if (!isKanji(to)) break;
        final width = glyph.end - glyphs[from].start;
        // Readings are centred on their word; of two words that fit, the
        // one as long as the reading.
        final aside = ((glyphs[from].start + glyph.end) / 2 - (start + end) / 2)
            .abs();
        // A whole run of kanji with the reading at its middle is the word,
        // however short the reading is.
        final whole =
            !isKanji(from - 1) &&
            !isKanji(to + 1) &&
            to - from <= text.length &&
            aside < line.size * 0.3;
        final off = aside + (whole ? 0 : (width - (end - start)).abs() * 0.3);
        if (best == null || off < best.off - 0.01) {
          best = (from: from, to: to, off: off);
        }
      }
    }
    if (best == null || best.off > line.size * 1.5) {
      // Over kana or letters: exactly those under it.
      final under = [
        for (final (i, g) in glyphs.indexed)
          if (g.middle > start && g.middle < end && g.reading == null) i,
      ];
      if (under.isEmpty) return;
      best = (from: under.first, to: under.last, off: 0);
    }
    glyphs[best.from].reading = (length: best.to - best.from + 1, text: text);
  }

  /// The commonest of [values], which are the same when within [step].
  static double? _commonest(
    Iterable<({double value, int weight})> values, {
    required double step,
  }) {
    final counts = <int, int>{};
    for (final v in values) {
      counts.update(
        (v.value / step).round(),
        (n) => n + v.weight,
        ifAbsent: () => v.weight,
      );
    }
    if (counts.isEmpty) return null;
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key *
        step;
  }
}

/// A character as part of a line.
class _Glyph {
  _Glyph(this.char, {required bool sideways, required double pageWidth})
    : start = sideways ? char.top : char.left,
      end = sideways ? char.bottom : char.right,
      across = sideways ? pageWidth - char.middleX : char.middleY,
      size = sideways ? min(char.width, char.height) : char.height;

  final PdfChar char;
  final double start;
  final double end;
  final double across;
  final double size;

  /// The reading over this character and those after it, [length] in all.
  ({int length, String text})? reading;

  double get middle => (start + end) / 2;
  String get text => String.fromCharCode(char.code);
}

class _Line {
  _Line(this.glyphs, {required this.page, required this.vertical});

  final List<_Glyph> glyphs;
  final PdfPageText page;
  final bool vertical;

  late final double size = _median([for (final g in glyphs) g.size]);
  late final double across = _median([for (final g in glyphs) g.across]);

  /// The large letter before its first word.
  String? initial;

  /// Whether it is set in only because that letter is beside it.
  bool goesOn = false;

  double get start => _solid.first.start;
  double get end => _solid.last.end;

  /// Its characters without the spaces around them, which a wide space at
  /// the start of a Japanese paragraph is one of.
  List<_Glyph> get _solid {
    if (_solidOf != glyphs.length) {
      _solidOf = glyphs.length;
      _cached = _withoutBlanks();
    }
    return _cached;
  }

  var _solidOf = -1;
  List<_Glyph> _cached = const [];

  List<_Glyph> _withoutBlanks() {
    bool isBlank(_Glyph g) => g.char.isSpace || g.char.code == 0x3000;
    var from = 0;
    var to = glyphs.length;
    while (from < to - 1 && isBlank(glyphs[from])) {
      from++;
    }
    while (to > from + 1 && isBlank(glyphs[to - 1])) {
      to--;
    }
    return glyphs.sublist(from, to);
  }

  late final String text = _write(marks: false);

  /// Its text with italics and readings marked.
  String get marked => _write(marks: true);

  bool get isItalic => _solid.every((g) => g.char.isItalic || g.char.isSpace);

  String _write({required bool marks}) {
    final out = StringBuffer(initial ?? '');
    final glyphs = _solid;
    var italic = false;
    for (var i = 0; i < glyphs.length; i++) {
      final g = glyphs[i];
      final before = i == 0 ? null : glyphs[i - 1];
      var gap = before == null ? 0.0 : g.start - before.end;
      if (i > 1 && before!.char.isItalic && !g.char.isItalic) {
        // Slanted letters reach over the ones after them, as far as over
        // each other.
        gap += max(0, glyphs[i - 2].end - before.start);
      }
      final space =
          before != null &&
          !before.char.isSpace &&
          !g.char.isSpace &&
          // Japanese is set without spaces, but one is seen as one.
          gap > (g.char.code >= 0x2E80 ? g.size * 0.8 : g.size * 0.16);
      if (marks && !g.char.isSpace && g.char.isItalic != italic) {
        if (italic) {
          out.write(_italicEnd);
          if (space) out.write(' ');
        } else {
          if (space) out.write(' ');
          out.write(_italicStart);
        }
        italic = !italic;
      } else if (space) {
        out.write(' ');
      }
      final reading = g.reading;
      if (marks && reading != null) {
        final word = glyphs.skip(i).take(reading.length).map((g) => g.text);
        out.write('｜${word.join()}《${reading.text}》');
        i += min(reading.length, glyphs.length - i) - 1;
        continue;
      }
      out.write(switch (g.char.code) {
        2 || 0xAD => '-',
        0xA0 || 9 => ' ',
        // Letters some fonts print as one.
        0xFB00 => 'ff',
        0xFB01 => 'fi',
        0xFB02 => 'fl',
        0xFB03 => 'ffi',
        0xFB04 => 'ffl',
        _ => g.text,
      });
    }
    if (italic) out.write(_italicEnd);
    // The space after a word in italics is often in italics too.
    return out
        .toString()
        .replaceAll(' $_italicEnd', '$_italicEnd ')
        .replaceAll('$_italicStart ', ' $_italicStart')
        .replaceAll(RegExp(' {2,}'), ' ');
  }

  static const _italicStart = '\x01';
  static const _italicEnd = '\x02';

  /// Its characters in runs without a gap, each the reading of a word.
  List<List<_Glyph>> words() {
    final out = <List<_Glyph>>[];
    for (final g in glyphs) {
      if (g.char.isSpace) continue;
      if (out.isNotEmpty && g.start - out.last.last.end < g.size * 0.6) {
        out.last.add(g);
      } else {
        out.add([g]);
      }
    }
    return out;
  }

  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    return sorted[sorted.length ~/ 2];
  }
}

/// A picture on a page: from [start] to [end] along the lines beside it,
/// and over those between [from] and [to].
class _Picture {
  const _Picture(
    this.path, {
    required this.start,
    required this.end,
    required this.from,
    required this.to,
  });

  final String path;
  final double start;
  final double end;
  final double from;
  final double to;

  double get across => (from + to) / 2;
}

/// Joins the lines of all pages into paragraphs.
class _Paragraphs {
  _Paragraphs(this.pages, this.pictures, this.outline, this.body);

  final List<List<_Line>> pages;

  /// The pictures of each page.
  final List<List<_Picture>> pictures;
  final List<PdfBookmark> outline;

  /// The size of the book's text.
  final double body;

  late final double _pitch = _linePitch();
  late final Set<String> _words = {
    for (final page in pages)
      for (final line in page)
        for (final word in line.text.split(
          RegExp(r'[^\p{L}-]+', unicode: true),
        ))
          if (word.isNotEmpty) word.toLowerCase(),
  };

  final _out = <BookLine>[];

  List<BookLine> build() {
    final spaced = _areParagraphsSpaced();
    final chapters = _chaptersByPage();
    final notes = <BookLine>[];
    // Pictures wait for the end of the paragraph they are printed in.
    final waiting = <BookLine>[];
    _Line? last;
    // The paragraph being put together, with its marks.
    StringBuffer? open;
    var gap = false;
    int? level;

    void close() {
      if (open != null) {
        _out.add(_paragraph(open.toString(), gapBefore: gap, level: level));
        gap = false;
      }
      open = null;
      _out
        ..addAll(waiting)
        ..addAll(notes);
      waiting.clear();
      notes.clear();
    }

    for (final (index, page) in pages.indexed) {
      final onPage = [...pictures[index]];
      if (page.isEmpty) {
        waiting.addAll([for (final p in onPage) BookLine.picture(p.path)]);
        continue;
      }
      final edges = _edgesOf(page);
      final marks = chapters[index] ?? const <PdfBookmark>[];
      var firstOnPage = true;
      final foot = _notesOn(page);
      // A chapter whose name isn't printed where it begins.
      for (final mark in marks) {
        if (page.any((l) => _names(mark, l))) continue;
        close();
        _out.add(BookLine(mark.title, level: mark.level));
        last = null;
      }
      PdfBookmark? named;
      for (final (i, line) in page.indexed) {
        if (foot != null && i >= foot) break;
        var besidePicture = false;
        while (onPage.isNotEmpty && onPage.first.across < line.across) {
          waiting.add(BookLine.picture(onPage.removeAt(0).path));
          besidePicture = true;
        }
        final mark = marks.where((m) => _names(m, line)).firstOrNull;
        if (mark != null) {
          // The heading's words are the bookmark's, however many lines it
          // is printed on.
          if (mark != named) {
            close();
            _out.add(BookLine(mark.title, level: mark.level));
          }
          named = mark;
          last = null;
          firstOnPage = false;
          continue;
        }
        final heading = _useOutline ? null : _levelOf(line);
        final text = line.marked;
        final before = last;
        last = line;
        if (open == null || before == null) {
          close();
          open = StringBuffer(text);
          level = heading;
          firstOnPage = false;
          continue;
        }
        final step = firstOnPage ? null : line.across - before.across;
        firstOnPage = false;
        final sameHeading =
            heading != null &&
            heading == level &&
            step != null &&
            step < line.size * 1.9 &&
            (line.size - before.size).abs() < 0.5;
        if (heading != level || heading != null) {
          if (sameHeading) {
            _append(open!, text);
            continue;
          }
          close();
          open = StringBuffer(text);
          level = heading;
          continue;
        }
        final after = i + 1 < page.length ? page[i + 1] : null;
        if (_isNewParagraph(before, line, after, step, (
          start: _edgesBeside(pictures[index], line, edges).start,
          end: _edgesBeside(pictures[index], before, edges).end,
        ))) {
          close();
          open = StringBuffer(text);
          if (step != null &&
              !besidePicture &&
              step > _pitch * (spaced ? 2.4 : 1.7)) {
            gap = true;
          }
        } else {
          _append(open!, text);
        }
      }
      waiting.addAll([for (final p in onPage) BookLine.picture(p.path)]);
      if (foot != null) notes.addAll(_notes(page.sublist(foot)));
    }
    close();
    return _out;
  }

  /// [edges] for [line], which is shorter where it runs beside one of
  /// [beside].
  ({double start, double end}) _edgesBeside(
    List<_Picture> beside,
    _Line line,
    ({double start, double end}) edges,
  ) {
    var (:start, :end) = edges;
    for (final picture in beside) {
      if (line.across < picture.from - line.size ||
          line.across > picture.to + line.size) {
        continue;
      }
      if (picture.start > line.end - 1) {
        end = min(end, picture.start - line.size);
      } else if (picture.end < line.start + 1) {
        start = max(start, line.start - line.size * 0.5);
      }
    }
    return (start: start, end: end);
  }

  /// Where lines start and end on [page].
  ({double start, double end}) _edgesOf(List<_Line> page) {
    final lines = page.where((l) => (l.size - body).abs() < body * 0.1);
    final all = lines.isEmpty ? page : lines.toList();
    final start = PdfLayout._commonest([
      for (final l in all) (value: l.start, weight: 1),
    ], step: body * 0.25)!;
    final ends = [for (final l in all) l.end]..sort();
    return (start: start, end: ends[(ends.length * 0.9).floor()]);
  }

  /// How far lines of a paragraph are apart.
  double _linePitch() =>
      PdfLayout._commonest([
        for (final page in pages)
          for (var i = 1; i < page.length; i++)
            if ((page[i].size - body).abs() < body * 0.1)
              (value: page[i].across - page[i - 1].across, weight: 1),
      ], step: 0.5) ??
      body * 1.5;

  /// Whether the book puts space between its paragraphs.
  bool _areParagraphsSpaced() {
    var spaced = 0;
    var all = 0;
    for (final page in pages) {
      for (var i = 1; i < page.length; i++) {
        all++;
        if (page[i].across - page[i - 1].across > _pitch * 1.25) spaced++;
      }
    }
    return spaced > all * 0.08;
  }

  bool _isNewParagraph(
    _Line before,
    _Line line,
    _Line? after,
    double? step,
    ({double start, double end}) edges,
  ) {
    if (line.goesOn) return false;
    if (step != null && step > _pitch * 1.3) return true;
    // A wide space at its start is an indent.
    if (line.glyphs.first.char.code == 0x3000) return true;
    final wide = _isWide(line.text) && _isWide(before.text);
    final em = line.size * (wide ? 1 : 0.8);
    final indent = line.start - edges.start;
    if (indent > em * 0.6) {
      // Set in from the edge, unless the lines around are too (a letter, a
      // verse).
      final around = [before, ?after];
      if (around.any((l) => line.start - l.start > em * 0.6)) return true;
    }
    // The line before ended early, with room for what follows.
    final room = edges.end - before.end;
    final word = line.text.split(' ').first;
    final needed = wide
        ? em * 1.9
        : (line.end - line.start) /
                  max(1, line.text.length) *
                  (word.length + 1) +
              em * 0.8;
    if (step != null && room > needed) return true;
    if (step == null && room > needed && _endsSentence(before.text)) {
      return true;
    }
    return wide &&
        RegExp('^[「『（〈“]').hasMatch(line.text) &&
        RegExp('[。」』）！？…―]\$').hasMatch(before.text);
  }

  static bool _endsSentence(String text) =>
      RegExp(r'''[.!?。！？…:"”’»」』)）]\s*$''').hasMatch(text);

  static bool _isWide(String text) =>
      RegExp(r'[\u2e80-\ua4cf]').allMatches(text).length > text.length * 0.4;

  static final _brokenWord = RegExp(
    r'([\p{L}-]*\p{L})[-\u2010]$',
    unicode: true,
  );

  /// Adds the line [text] to the paragraph [open].
  void _append(StringBuffer open, String text) {
    final first = open.toString();
    open.clear();
    // The paragraph's end is enough to tell, and it may be long.
    final broken = _brokenWord.firstMatch(
      first.length > 60 ? first.substring(first.length - 60) : first,
    );
    final rest = RegExp(r'^\p{Ll}[\p{L}-]*', unicode: true).firstMatch(text);
    if (broken != null && rest != null) {
      final head = broken.group(1)!.toLowerCase();
      final tail = rest.group(0)!.toLowerCase();
      // A word cut at the end of the line, unless the book writes it with
      // its hyphen elsewhere.
      final keep =
          _words.contains('$head-$tail') && !_words.contains('$head$tail');
      open.write('${keep ? first : first.substring(0, first.length - 1)}$text');
      return;
    }
    open.write(joinLines(first, text));
  }

  static BookLine _paragraph(
    String marked, {
    bool gapBefore = false,
    int? level,
  }) {
    // Italics that go on over the end of a line.
    final text = marked
        .replaceAll(RegExp('\x02( ?)\x01'), r' ')
        .replaceAll('\x01\x02', '');
    final plain = withoutRuby(text.replaceAll(RegExp('[\x01\x02]'), ''));
    if (level != null) return BookLine(plain.trim(), level: level);
    return BookLine(
      plain,
      html: rubyHtml(
        BookLine.escape(text),
      ).replaceAll('\x01', '<em>').replaceAll('\x02', '</em>'),
      gapBefore: gapBefore,
      blankBefore: true,
      blankAfter: true,
    );
  }

  /// Where the notes at the foot of [page] begin: smaller lines at its end,
  /// the first with a number or a star.
  int? _notesOn(List<_Line> page) {
    var from = page.length;
    while (from > 0 && page[from - 1].size < body * 0.92) {
      from--;
    }
    if (from == 0 || from == page.length) return null;
    return RegExp(r'^\s*(?:[\[(]?\d{1,3}|[*†‡※])').hasMatch(page[from].text)
        ? from
        : null;
  }

  List<BookLine> _notes(List<_Line> lines) {
    final out = <BookLine>[];
    StringBuffer? open;
    for (final line in lines) {
      if (open != null &&
          !RegExp(
            r'^\s*(?:[\[(]\d{1,3}|\d{1,3}\s|[*†‡※])',
          ).hasMatch(line.text)) {
        _append(open, line.marked);
        continue;
      }
      if (open != null) out.add(_paragraph(open.toString()));
      open = StringBuffer(line.marked);
    }
    if (open != null) out.add(_paragraph(open.toString()));
    return out;
  }

  // ── Headings ────────────────────────────────────────────────────────────

  /// Whether the bookmarks are the book's chapters: they lead to several
  /// pages.
  late final bool _useOutline = {for (final m in outline) m.page}.length >= 2;

  Map<int, List<PdfBookmark>> _chaptersByPage() {
    final byPage = <int, List<PdfBookmark>>{};
    if (!_useOutline) return byPage;
    for (final mark in outline) {
      (byPage[mark.page] ??= []).add(mark);
    }
    return byPage;
  }

  static String _key(String text) => text.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );

  /// Whether [line] is the name of [mark]'s chapter, or a part of it.
  bool _names(PdfBookmark mark, _Line line) {
    final title = _key(mark.title);
    final text = _key(line.text);
    if (title.isEmpty || text.isEmpty) return false;
    return title == text ||
        text.length > 1 &&
            title.contains(text) &&
            (line.size > body * 1.08 || text.length > title.length * 0.4);
  }

  late final _chapterSize = _headingSize();

  int? _levelOf(_Line line) {
    final size = _chapterSize;
    return size == null || line.size < size - 0.3 ? null : 1;
  }

  /// The size chapter titles are set in: larger than the text, on several
  /// pages, with text under them.
  double? _headingSize() {
    final counts = <double, int>{};
    for (final page in pages) {
      final sizes = <double>{};
      for (final (i, line) in page.indexed) {
        if (line.size < body * 1.12 || line.text.length > 90) continue;
        final rest = page.skip(i + 1).where((l) => l.size < body * 1.12);
        if (rest.length >= 3) sizes.add((line.size * 2).round() / 2);
      }
      for (final size in sizes) {
        counts.update(size, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final several = counts.entries.where((e) => e.value >= 2);
    if (several.isEmpty) return null;
    return several.reduce((a, b) => b.value > a.value ? b : a).key;
  }
}
