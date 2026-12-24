import 'dart:math';

import 'text_book.dart';

/// The paragraphs of plain text [text].
///
/// Most text files have a paragraph to a line. Older ones break every line
/// at a fixed width; those lines are put together again. Blank lines are
/// spacing, and more of them than the text has elsewhere are a break
/// between scenes.
List<BookLine> plainTextLines(String text) {
  final rows = _unwrapped(text.replaceAll(_ruleRow, '\n\n\n\n').split('\n'));
  final gap = _blankRowsOfABreak(rows);
  final lines = <BookLine>[];
  var blank = 1;
  for (final (i, row) in rows.indexed) {
    if (row.trim().isEmpty) {
      blank++;
      continue;
    }
    final before = blank > 0;
    final after = i + 1 >= rows.length || rows[i + 1].trim().isEmpty;
    lines.add(
      BookLine(
        row,
        html: rubyHtml(
          BookLine.escape(row).replaceAllMapped(
            underscored,
            (m) => m[1]!.length == 1 ? '*${m[2]}*' : '**${m[2]}**',
          ),
        ),
        gapBefore: lines.isNotEmpty && blank >= gap,
        blankBefore: before,
        blankAfter: after,
      ),
    );
    blank = 0;
  }
  return lines;
}

/// A row of dashes, alone or after a heading: only decoration.
final _ruleRow = RegExp(r'[ \t]*[-=_─━―]{5,}[ \t]*(?:\n|$)');

/// How many blank lines in a row are a break between scenes in [rows]. A
/// book that hardly has any uses a single one.
int _blankRowsOfABreak(List<String> rows) {
  final runs = <int>[];
  var paragraphs = 0;
  var blank = 0;
  for (final row in rows) {
    if (row.trim().isEmpty) {
      blank++;
      continue;
    }
    if (paragraphs > 0) runs.add(blank);
    paragraphs++;
    blank = 0;
  }
  if (runs.length < 10) return 2;
  final spaced = runs.where((n) => n > 0).length;
  if (spaced < runs.length * 0.15) return 1;
  runs.sort();
  return max(2, runs[runs.length ~/ 2] + 1);
}

final _wide = RegExp(r'[\u1100-\u11ff\u2e80-\ud7ff\uf900-\ufaff\uff00-\uff60]');

/// How wide [text] is in a fixed-width font.
int _widthOf(String text) => text.length + _wide.allMatches(text).length;

/// [rows] with the lines that were broken at a fixed width put together. A
/// text put together from several files may have some parts broken and
/// others not, so it is looked at some hundred lines at a time.
List<String> _unwrapped(List<String> rows) {
  const some = 300;
  final out = <String>[];
  for (var start = 0; start < rows.length;) {
    var end = min(rows.length, start + some);
    while (end < rows.length && rows[end - 1].trim().isNotEmpty) {
      end++;
    }
    if (rows.length - end < some ~/ 2) end = rows.length;
    out.addAll(_unwrappedPart(rows.sublist(start, end)));
    start = end;
  }
  return out;
}

List<String> _unwrappedPart(List<String> rows) {
  final widths = [
    for (final row in rows)
      if (row.trim().isNotEmpty) _widthOf(row),
  ]..sort();
  if (widths.length < 10) return rows;
  final limit = widths[(widths.length * 0.98).floor()];
  if (limit > 100 || limit < 30) return rows;

  // A line was broken when the next line's first word had no room on it.
  bool isBroken(int i) {
    if (i + 1 >= rows.length) return false;
    final row = rows[i].trimRight();
    final next = rows[i + 1];
    if (row.trim().isEmpty || next.trim().isEmpty) return false;
    // An indent begins a paragraph.
    if (next.startsWith(RegExp(r'[\s　]')) &&
        !row.startsWith(RegExp(r'[\s　]'))) {
      return false;
    }
    if (next.startsWith('　') || next.startsWith('  ')) return false;
    final word = _wide.hasMatch(next[0]) ? next[0] : next.split(' ').first;
    // Punctuation may not begin a line, so a full one can be a little
    // short.
    return _widthOf(row) + _widthOf(word) + 4 >= limit;
  }

  var broken = 0;
  var followed = 0;
  for (var i = 0; i + 1 < rows.length; i++) {
    if (rows[i].trim().isEmpty || rows[i + 1].trim().isEmpty) continue;
    followed++;
    if (isBroken(i)) broken++;
  }
  if (followed < 5 || broken < followed * 0.5) return rows;

  final out = <String>[];
  var joining = false;
  for (var i = 0; i < rows.length; i++) {
    final row = rows[i].trimRight();
    if (joining) {
      out.last = joinLines(out.last, row.trimLeft());
    } else {
      out.add(row);
    }
    joining = isBroken(i);
  }
  return out;
}

/// [first] with [next] after it, as one text: a space between words, none
/// between Japanese or Chinese characters.
String joinLines(String first, String next) {
  if (first.isEmpty || next.isEmpty) return '$first$next';
  final tight =
      _tight.hasMatch(first[first.length - 1]) || _tight.hasMatch(next[0]);
  return tight ? '$first$next' : '$first $next';
}

final _tight = RegExp(
  r'[\u2e80-\ua4cf\uf900-\ufaff\ufe30-\ufe4f\uff00-\uffef]',
);

/// `_italics_` and `__bold__`, which plain text files write too.
final underscored = RegExp(
  r'(?<![\p{L}\p{N}_\\])(_{1,2})(?=[^\s_])(.+?)(?<=[^\s_])\1(?![\p{L}\p{N}_])',
  unicode: true,
);

const _kanji = r'\u3400-\u9fff\uf900-\ufaff々〆ヶ〇';
const _kana = r'\u3041-\u309f\u30a0-\u30ff';

final _emphasis = RegExp(r'《《([^《》\n]+)》》');
final _markedRuby = RegExp(r'[｜|]([^｜|《》\n]{1,30})《([^《》\n]{1,30})》');
final _kanjiRuby = RegExp('([$_kanji]+)《([$_kana]{1,20})》');

/// [html] with the readings that Japanese text files write after a word,
/// `漢字《かんじ》` or `｜word《reading》`, put over it as ruby tags. Other
/// words in 《 》 stay: skill names and book titles are written so.
String rubyHtml(String html) {
  if (!html.contains('《')) return html;
  String ruby(Match m) => '<ruby>${m[1]}<rt>${m[2]}</rt></ruby>';
  return html
      .replaceAllMapped(_emphasis, (m) => '<em>${m[1]}</em>')
      .replaceAllMapped(_markedRuby, ruby)
      .replaceAllMapped(_kanjiRuby, ruby);
}

/// [text] without the readings [rubyHtml] puts over words.
String withoutRuby(String text) => text
    .replaceAllMapped(_emphasis, (m) => m[1]!)
    .replaceAllMapped(_markedRuby, (m) => m[1]!)
    .replaceAllMapped(_kanjiRuby, (m) => m[1]!);
