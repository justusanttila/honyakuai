import '../../translation/domain/services/markdown_converter.dart';

/// One line of a chapter's original, as a paragraph row keeps it.
class SourceLine {
  const SourceLine(this.text, {this.gapBefore = false});

  /// Markdown, with readings as `{野中|のなか}`.
  final String text;

  /// Whether the author left a break between scenes before it.
  final bool gapBefore;

  @override
  bool operator ==(Object other) =>
      other is SourceLine && other.text == text && other.gapBefore == gapBefore;

  @override
  int get hashCode => Object.hash(text, gapBefore);

  @override
  String toString() => gapBefore ? '¶ $text' : text;
}

/// The lines of a chapter's HTML, each a paragraph: what is stored of the
/// original.
List<SourceLine> sourceLinesOf(String html) => linesOfMarkdown(
  MarkdownConverter.htmlToMarkdown(_angleBrackets(html.replaceAll('\r', ''))),
);

/// The lines with text in [markdown], with the breaks between scenes.
List<SourceLine> linesOfMarkdown(String markdown) {
  final lines = markdown.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].trim().isNotEmpty)
        SourceLine(
          // The indent of a paragraph (a wide space) is part of it.
          lines[i].trimRight().replaceFirst(RegExp(r'^[ \t]+'), ''),
          gapBefore: MarkdownConverter.gapBefore(lines, i),
        ),
  ];
}

final _doubleBrackets = RegExp(r'《\s*([^《》\n][^《》]*?)\s*》');

/// Skill names and the like in 《 》 are kept in < >, as the translation
/// writes them.
String _angleBrackets(String html) => html.replaceAllMapped(
  _doubleBrackets,
  (m) => '&lt;${m.group(1)!.trim()}&gt;',
);
