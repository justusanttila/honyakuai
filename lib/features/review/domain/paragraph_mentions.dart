import '../../paragraphs/domain/chapter_text.dart';

/// Paragraphs of one chapter named in a chat, from number [from] to [to].
typedef ParagraphSpan = ({int chapterIndex, int from, int to});

/// The paragraphs an answer of the assistant names (`c12.3`, `c12.4–c12.8`),
/// made into links so a tap can show them.
abstract final class ParagraphMentions {
  static const _scheme = 'paragraph:';

  /// What is left as written: code blocks, links and web addresses, and code
  /// that isn't just a paragraph's name.
  static const _kept =
      r'```[\s\S]*?(?:```|$)|!?\[[^\]\n]*\]\([^)\n]*\)|https?://\S+';

  static const _name = r'c(\d+)\.(\d+)(?:(?:\s?[–—-]\s?c(\d+)\.|[–—-])(\d+))?';

  static final _mention = RegExp(
    '($_kept)|`$_name`|(`[^`\\n]*`)|(?<![\\w/.])$_name(?![\\w/]|\\.\\d)',
    caseSensitive: false,
  );

  /// [markdown] with every paragraph it names as a link.
  static String link(String markdown) => markdown.replaceAllMapped(_mention, (
    m,
  ) {
    final text = m.group(0)!;
    if (m.group(1) != null || m.group(6) != null) return text;
    final at = m.group(2) != null ? 2 : 7;
    final chapter = int.parse(m.group(at)!);
    final from = int.parse(m.group(at + 1)!);
    final endChapter = m.group(at + 2);
    final to = int.parse(m.group(at + 3) ?? '$from');
    // Numbers that make no stretch of one chapter name only the first.
    final whole =
        (endChapter == null || int.parse(endChapter) == chapter) && to >= from;
    return '[$text]($_scheme$chapter.$from-${whole ? to : from})';
  });

  static final _target = RegExp('^$_scheme(\\d+)\\.(\\d+)-(\\d+)\$');

  /// The paragraphs a link made by [link] leads to, or null for another.
  static ParagraphSpan? target(String? href) {
    final m = _target.firstMatch(href ?? '');
    if (m == null) return null;
    return (
      chapterIndex: int.parse(m.group(1)!) - 1,
      from: int.parse(m.group(2)!),
      to: int.parse(m.group(3)!),
    );
  }

  /// The paragraph [alias] names, or null when it names none.
  static ParagraphSpan? of(String alias) {
    final at = ChapterText.parseAlias(alias);
    if (at == null) return null;
    return (chapterIndex: at.chapterIndex, from: at.number, to: at.number);
  }
}
