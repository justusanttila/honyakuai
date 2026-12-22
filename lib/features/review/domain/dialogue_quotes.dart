/// Puts back the quotation marks a model leaves off when it rewrites a line
/// of dialogue.
///
/// Models often return the words of a line without the marks around them.
/// The reader would then see speech as narration, so a line that was wholly
/// in quotes stays so.
abstract final class DialogueQuotes {
  static const _pairs = {'"': '"', '“': '”', '«': '»', '「': '」', '『': '』'};
  static final _double = RegExp('["“”„]');
  static final _cjk = RegExp(r'[\u3040-\u30ff\u3400-\u9fff]');
  static final _sourceQuote = RegExp('^[\\s　]*["“‘\'«„「『（(《〈]');

  /// [after], the new text of a paragraph that read [before], with its
  /// quotes back when it lost them.
  ///
  /// Nothing changes when [source] is not a line of dialogue, or when
  /// taking the quotes off is the whole edit: then it was meant.
  static String restore({
    required String source,
    required String before,
    required String after,
  }) {
    final old = before.trim();
    final line = after.trim();
    if (old.length < 3 || line.isEmpty) return after;
    var open = old[0];
    var close = _pairs[open];
    if (close == null || !old.endsWith(close)) return after;
    final words = old.substring(1, old.length - 1);
    // "Yes," she said. "No." has narration between its quotes.
    if (words.contains(open) || words.contains(close)) return after;
    if (line == words.trim()) return after;
    if (source.trim().isNotEmpty && !_sourceQuote.hasMatch(source)) {
      return after;
    }
    // The line was left in the source language and is translated now.
    if ((open == '「' || open == '『') && !_cjk.hasMatch(line)) {
      open = close = '"';
    }

    final isDouble = open == '"' || open == '“';
    final marks = isDouble
        ? _double.allMatches(line).length
        : open.allMatches(line).length + close.allMatches(line).length;
    if (marks == 0) return '$open$line$close';
    if (marks > 1) return after;
    // One mark is left, at one end.
    if (line.startsWith(open) || (isDouble && line.startsWith(_double))) {
      return '$line${isDouble ? (line[0] == '“' ? '”' : '"') : close}';
    }
    if (line.endsWith(close) ||
        (isDouble && line.contains(_double, line.length - 1))) {
      return '${isDouble ? (line[line.length - 1] == '”' ? '“' : '"') : open}$line';
    }
    return after;
  }
}
