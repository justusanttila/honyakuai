/// Lines of the original that belong to one paragraph.
///
/// Web novels sometimes break a sentence over two lines, so that a line
/// stops in the middle of a sentence ("…隣の皆女の") and the next line goes
/// on with it ("子とは友人みたいだ。"). Every line is a paragraph to the
/// model, so such a sentence would be translated in two halves. The
/// translating model may join such paragraphs itself (`⟦12+13⟧`, see
/// `ParagraphMarkers`), and a person can join two in Review. The lines stay
/// rows of their own, marked as joined to the one above; this puts their
/// text together.
abstract final class ParagraphJoins {
  static final RegExp _comment = RegExp(
    r'\s*<!--\s*honyakuai-join:\s*([\d,\s]*)-->',
  );

  /// The line breaks joined by hand in page [html] of a book stored by an
  /// older version, which kept them in a comment: each number is the line
  /// (counted from 0 among the page's lines with text, as converted, before
  /// any joining) that runs on into the next one.
  static Set<int> read(String html) {
    final match = _comment.firstMatch(html);
    if (match == null) return const {};
    return {
      for (final part in match.group(1)!.split(',')) ?int.tryParse(part.trim()),
    };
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
}
