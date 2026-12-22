/// HTML tags a model writes around its translation though it was sent, and
/// asked for, Markdown.
///
/// A page is stored as Markdown and its angle brackets are the novel's own
/// text (skill names in <>), so a `<p>` the model adds would show on the
/// page as it is. Only tags that can't be a novel's text are taken out, and
/// none that the source has itself.
abstract final class HtmlDebris {
  static final RegExp _breaks = RegExp(
    r'(?:<|&lt;)\s*/?\s*(?:p|br|div)(?:\s+[a-z-]+\s*=[^<>\n]*?)?\s*/?\s*(?:>|&gt;)',
  );

  static final RegExp _italic = RegExp(r'<(em|i)>([^<>\n]+)</\1>');
  static final RegExp _bold = RegExp(r'<(strong|b)>([^<>\n]+)</\1>');

  /// [text] without the tags. A paragraph or line break tag becomes a line
  /// break, and emphasis becomes Markdown's.
  static String strip(String text, {String source = ''}) {
    if (!text.contains('<') && !text.contains('&lt;')) return text;
    if (_breaks.hasMatch(source)) return text;
    return text
        .replaceAll(_breaks, '\n')
        .replaceAllMapped(_bold, (m) => '**${m[2]}**')
        .replaceAllMapped(_italic, (m) => '*${m[2]}*');
  }

  /// [strip] for one paragraph, which stays one line.
  static String stripLine(String line, {String source = ''}) {
    final stripped = strip(line, source: source);
    if (identical(stripped, line)) return line;
    return [
      for (final part in stripped.split('\n'))
        if (part.trim().isNotEmpty) part.trim(),
    ].join(' ');
  }
}
