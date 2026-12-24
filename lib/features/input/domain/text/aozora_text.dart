import 'plain_text_lines.dart';
import 'text_book.dart';

/// Texts in the format of Aozora Bunko, the library of Japanese classics:
/// title and author on the first lines, readings in 《 》, and everything
/// about the layout in notes such as `［＃「一」は中見出し］`.
abstract final class AozoraText {
  static bool isOne(String text) =>
      text.contains('［＃') || text.contains('【テキスト中に現れる記号について】');

  static final _rule = RegExp(r'^-{10,}\s*$');
  static final _note = RegExp(r'［＃[^］]*］');
  static final _heading = RegExp(r'［＃「([^」]+)」は(大|中|小)見出し］');
  static final _headingLine = RegExp(r'［＃(大|中|小)見出し］(.*?)［＃');
  static final _dots = RegExp(r'［＃「([^」]+)」に(?:白ゴマ|丸|白丸|黒三角|)?傍[点線]］');
  static final _character = RegExp(r'※［＃[^］]*?U\+([0-9A-Fa-f]{4,5})[^］]*］');
  static final _noted = RegExp('([^\x04]+)\x04([^\x04]+)\x04');
  static final _pageBreak = RegExp(r'［＃(?:改ページ|改丁|改段|改見開き)］');

  /// The book's lines, with its title and author.
  static ({List<BookLine> lines, String? title, String? author}) read(
    String text,
  ) {
    final rows = text.split('\n');

    // The title block ends at the first blank line.
    final head = rows
        .take(12)
        .skipWhile((r) => r.trim().isEmpty)
        .takeWhile((r) => r.trim().isNotEmpty && !_rule.hasMatch(r))
        .map((r) => withoutRuby(r.replaceAll(_note, '')).trim())
        .toList();
    final hasHead = head.length >= 2 && head.length <= 6;
    var start = 0;
    if (hasHead) {
      start = rows.indexWhere((r) => r.trim().isNotEmpty) + head.length;
    }
    // The explanation of the marks stands between two rules.
    final open = rows.indexWhere(_rule.hasMatch);
    if (open >= 0 && open < 30) {
      final close = rows.indexWhere(_rule.hasMatch, open + 1);
      if (close > open && close < open + 40) start = close + 1;
    }
    // After the text: which edition it is from and who typed it in.
    var end = rows.lastIndexWhere((r) => r.startsWith('底本：'));
    if (end < start) end = rows.length;

    final cleaned = [for (final row in rows.sublist(start, end)) _line(row)];
    final lines = plainTextLines(cleaned.join('\n'));
    // Headings kept a mark through the reading of paragraphs.
    for (final line in lines) {
      final level = '\x01\x02\x03'.indexOf(line.text[0]) + 1;
      if (level == 0) continue;
      line
        ..level = level
        ..text = withoutRuby(line.text.substring(1)).trim()
        ..html = line.html.substring(1).trim();
    }
    return (
      lines: lines,
      title: hasHead ? head.first : null,
      author: hasHead ? head.last : null,
    );
  }

  static String _line(String row) {
    if (_pageBreak.hasMatch(row)) return '';
    final size =
        _heading.firstMatch(row)?.group(2) ??
        _headingLine.firstMatch(row)?.group(1);
    var text = row
        .replaceAllMapped(
          _character,
          (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)),
        )
        .replaceAllMapped(_dots, (m) => '\x04${m[1]}\x04');
    // Emphasis dots are noted after the word they are on.
    if (text.contains('\x04')) {
      text = text.replaceAllMapped(
        _noted,
        (m) => m[1]!.endsWith(m[2]!)
            ? '${m[1]!.substring(0, m[1]!.length - m[2]!.length)}'
                  '《《${m[2]}》》'
            : m[1]!,
      );
    }
    text = text.replaceAll(_note, '');
    if (size == null || text.trim().isEmpty) return text;
    final mark = switch (size) {
      '大' => '\x01',
      '中' => '\x02',
      _ => '\x03',
    };
    return '$mark${text.trim()}';
  }
}
