/// Stray JSON punctuation some models leave at the end of a page.
///
/// A translated page reaches the app as a string inside the model's tool
/// call (or inside JSON written as text). Some models, or the provider's
/// parser for their tool-call format, close the call badly and the closing
/// `}` (sometimes with `"`, `]` or `,`) ends up inside the last page's
/// string. The page then ends in "…he said.}" and the brace shows at the
/// end of the chapter. This is not tied to one model, so every answer goes
/// through [strip].
abstract final class JsonDebris {
  /// Whitespace and the JSON punctuation that can trail a page.
  static final RegExp _tail = RegExp(r'[\s"\]},]+$');

  /// [page] without a trailing run of JSON punctuation that holds a `}`.
  ///
  /// Only a run with a closing brace counts: prose can end in `"` or `]`
  /// ("[Skill acquired]") but never in `}`. Quotes and brackets in the run
  /// that close one the paragraph opened are kept, so "\"Hello.\"}" keeps
  /// its closing quote. Nothing is removed when the Japanese [source] page
  /// itself ends in a brace.
  static String strip(String page, {String source = ''}) {
    final match = _tail.firstMatch(page);
    if (match == null) return page;
    final tail = match.group(0)!;
    final brace = tail.indexOf('}');
    if (brace < 0) return page;
    final trimmedSource = source.trimRight();
    if (trimmedSource.endsWith('}') || trimmedSource.endsWith('｝')) {
      return page;
    }

    final out = StringBuffer(page.substring(0, match.start));
    var quotes = _count(out.toString(), '"');
    var openBrackets =
        _count(out.toString(), '[') - _count(out.toString(), ']');
    // Only what comes before the first brace can belong to the text.
    for (final char in tail.substring(0, brace).split('')) {
      if (char == '"' && quotes.isOdd) {
        out.write(char);
        quotes++;
      } else if (char == ']' && openBrackets > 0) {
        out.write(char);
        openBrackets--;
      }
    }
    return out.toString();
  }

  static int _count(String text, String char) {
    var n = 0;
    for (var i = 0; i < text.length; i++) {
      if (text[i] == char) n++;
    }
    return n;
  }
}
