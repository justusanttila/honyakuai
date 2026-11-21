/// Lines of a page that belong to one paragraph.
///
/// Web novels sometimes break a sentence over two lines, so that a line
/// stops in the middle of a sentence ("…隣の皆女の") and the next line goes
/// on with it ("子とは友人みたいだ。"). Every line is a paragraph to the
/// model, so such a sentence would be translated in two halves. The
/// translating model may join such paragraphs itself (`⟦12+13⟧`, see
/// `ParagraphMarkers`), and a person can join two in Review. Joins made by
/// hand are remembered in the page's HTML ([read], [write]) and applied
/// here before the page goes to the model again.
abstract final class ParagraphJoins {
  static final RegExp _comment = RegExp(
    r'\s*<!--\s*honyakuai-join:\s*([\d,\s]*)-->',
  );

  /// The line breaks joined by hand in page [html]: each number is the
  /// line (counted from 0 among the page's lines with text, as converted,
  /// before any joining) that runs on into the next one.
  static Set<int> read(String html) {
    final match = _comment.firstMatch(html);
    if (match == null) return const {};
    return {
      for (final part in match.group(1)!.split(','))
        if (int.tryParse(part.trim()) case final n?) n,
    };
  }

  /// [html] remembering [joins] (see [read]) in a comment at its end,
  /// which the reader and exports ignore.
  static String write(String html, Set<int> joins) {
    final without = html.replaceAll(_comment, '');
    if (joins.isEmpty) return without;
    final sorted = joins.toList()..sort();
    return '$without<!-- honyakuai-join:${sorted.join(',')} -->';
  }

  static String _trim(String s) =>
      s.replaceAll(RegExp(r'^[\s\u3000]+|[\s\u3000]+$'), '');

  /// [a] and [b] as one line of Japanese.
  static String joinSource(String a, String b) {
    final x = a.trimRight();
    final y = _trim(b);
    final space =
        RegExp(r'[A-Za-z0-9.,!?]$').hasMatch(x) &&
        RegExp(r'^[A-Za-z0-9]').hasMatch(y);
    return space ? '$x $y' : '$x$y';
  }

  /// [a] and [b] as one line of English.
  static String joinTranslation(String? a, String? b) {
    final x = a?.trim() ?? '';
    final y = b?.trim() ?? '';
    if (x.isEmpty) return y;
    if (y.isEmpty) return x;
    return '$x $y';
  }

  /// Which of [markdown]'s lines with text make up each paragraph once
  /// the lines in [manual] are joined with the next one: by their number
  /// among the lines with text.
  static List<List<int>> groups(String markdown, {Set<int> manual = const {}}) {
    final result = <List<int>>[];
    var content = -1;
    for (final line in markdown.split('\n')) {
      if (line.trim().isEmpty) continue;
      content++;
      if (result.isNotEmpty && manual.contains(content - 1)) {
        result.last.add(content);
      } else {
        result.add([content]);
      }
    }
    return result;
  }

  /// [markdown] with the lines of each paragraph (see [groups]) joined
  /// into one. Blank lines between paragraphs are kept.
  static String apply(String markdown, {Set<int> manual = const {}}) {
    if (manual.isEmpty) return markdown;
    final grouped = groups(markdown, manual: manual);
    if (grouped.every((g) => g.length == 1)) return markdown;
    final lines = markdown.split('\n');
    final joined = {for (final g in grouped) ...g.skip(1)};
    final out = <String>[];
    var content = -1;
    // Blank lines seen since the last line with text.
    final pendingBlank = <String>[];
    String? merged;
    for (final line in lines) {
      if (line.trim().isEmpty) {
        pendingBlank.add(line);
        continue;
      }
      content++;
      if (joined.contains(content)) {
        // Part of the paragraph before: the blank lines between go.
        pendingBlank.clear();
        merged = joinSource(merged!, line);
        out[out.length - 1] = merged;
        continue;
      }
      out.addAll(pendingBlank);
      pendingBlank.clear();
      merged = line;
      out.add(line);
    }
    out.addAll(pendingBlank);
    return out.join('\n');
  }
}
