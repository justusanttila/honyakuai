import 'plain_text_lines.dart';
import 'text_book.dart';

/// The paragraphs and headings of a book written in Markdown. The marks
/// for italics, bold and links stay, as the app keeps its texts in
/// Markdown too.
({List<BookLine> lines, String? title, String? author}) markdownLines(
  String text,
) {
  String? title;
  String? author;
  final front = _frontMatter.firstMatch(text);
  if (front != null) {
    title = _field(front.group(1)!, 'title');
    author = _field(front.group(1)!, 'author');
    text = text.substring(front.end);
  }
  text = text
      .replaceAll(_comment, '')
      .replaceAll(_picture, '')
      // `Title` over a row of = or -.
      .replaceAllMapped(
        _underlined,
        (m) => '${m[2]![0] == '=' ? '#' : '##'} ${m[1]}\n',
      );

  final rows = <String>[];
  for (final row in text.split('\n')) {
    final bare = row.replaceFirst(_quote, '');
    if (_rule.hasMatch(bare)) {
      rows.addAll(['', _breakMark, '']);
    } else if (_heading.hasMatch(bare)) {
      rows.addAll(['', bare.trim(), '']);
    } else if (!_fence.hasMatch(bare)) {
      // Two spaces or a backslash at the end break a line.
      rows.add(bare.replaceFirst(RegExp(r'\\$'), ''));
    }
  }

  final lines = <BookLine>[];
  var gap = false;
  for (final line in plainTextLines(
    // How many blank lines there are means nothing in Markdown.
    rows.join('\n').replaceAll(RegExp(r'\n\s*\n'), '\n\n'),
  )) {
    if (line.text.trim() == _breakMark) {
      gap = true;
      continue;
    }
    final heading = _heading.firstMatch(line.text.trim());
    if (heading != null) {
      final name = _plain(heading.group(2)!);
      if (name.isEmpty) continue;
      line
        ..level = heading.group(1)!.length
        ..text = name
        ..html = BookLine.escape(name);
    } else {
      line
        ..html = rubyHtml(_inline(line.text))
        ..text = _plain(line.text);
    }
    line.gapBefore = line.gapBefore || gap;
    gap = false;
    if (line.text.trim().isNotEmpty) lines.add(line);
  }
  return (lines: lines, title: title, author: author);
}

const _breakMark = '\x01';

final _frontMatter = RegExp(r'^\s*---\n([\s\S]*?)\n(?:---|\.\.\.)\n');
final _comment = RegExp(r'<!--[\s\S]*?-->');
final _picture = RegExp(r'!\[[^\]]*\](?:\([^)]*\)|\[[^\]]*\])');
final _underlined = RegExp(
  r'(?<=^|\n\n)([^\n#>\-=*]\S*[^\n]*)\n(={3,}|-{3,})[ \t]*(?:\n|$)',
);
final _quote = RegExp(r'^ {0,3}(?:> ?)+');
final _rule = RegExp(r'^\s*(?:(?:\*\s*){3,}|(?:-\s*){3,}|(?:_\s*){3,})$');
final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*$');
final _fence = RegExp(r'^\s*(?:```|~~~)');

String? _field(String yaml, String name) {
  final value = RegExp(
    '^$name\\s*:\\s*(.+)\$',
    multiLine: true,
    caseSensitive: false,
  ).firstMatch(yaml)?.group(1)?.trim();
  if (value == null) return null;
  return RegExp(r'''^(["'])(.*)\1$''').firstMatch(value)?.group(2) ?? value;
}

final _tags = RegExp(
  r'&lt;(/?(?:ruby|rt|rp|rb|em|i|b|strong|sup|sub)|br\s*/?)&gt;',
);
final _escaped = RegExp(r'\\([\\`_{}\[\]()#+\-.!~>|])');
final _entity = RegExp(r'&amp;(#\d+|#x[0-9a-fA-F]+|[a-zA-Z]+);');

/// [text] as HTML that keeps its Markdown, with the kinds of mark the app
/// doesn't use written the way it does.
String _inline(String text) => BookLine.escape(text)
    .replaceAllMapped(_tags, (m) => '<${m[1]}>')
    .replaceAllMapped(_entity, (m) => '&${m[1]};')
    .replaceAllMapped(
      underscored,
      (m) => m[1]!.length == 1 ? '*${m[2]}*' : '**${m[2]}**',
    )
    .replaceAllMapped(_escaped, (m) => m[1]!);

/// The words of [text] alone.
String _plain(String text) => withoutRuby(text)
    .replaceAll(RegExp(r'<rt>.*?</rt>|<rp>.*?</rp>|</?[a-zA-Z][^>]*>'), '')
    .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
    .replaceAllMapped(underscored, (m) => m[2]!)
    .replaceAll(RegExp(r'(?<!\\)\*+'), '')
    .replaceAllMapped(RegExp(r'\\([\\`*_{}\[\]()#+\-.!~>|])'), (m) => m[1]!)
    .trim();
