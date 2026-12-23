/// Finds a word or phrase in a translation and puts another in its place,
/// leaving the rest of the text exactly as it is.
class TextReplacement {
  TextReplacement({
    required this.find,
    required this.replace,
    this.matchCase = true,
    this.wholeWords = true,
  }) : _pattern = _patternFor(find, matchCase, wholeWords);

  final String find;
  final String replace;
  final bool matchCase;

  /// Whether "Yuki" leaves "Yukiko" alone. Scripts written without spaces
  /// have no ends of words to go by, so there it changes nothing.
  final bool wholeWords;

  final RegExp _pattern;

  static final _spaced = RegExp(
    r'[\p{Script=Latin}\p{Script=Cyrillic}\p{Script=Greek}\p{N}]',
    unicode: true,
  );
  static const _inWord =
      r'[\p{Script=Latin}\p{Script=Cyrillic}\p{Script=Greek}\p{N}\p{M}]';

  static RegExp _patternFor(String find, bool matchCase, bool wholeWords) {
    if (find.trim().isEmpty) throw ArgumentError('find is empty.');
    final first = String.fromCharCode(find.runes.first);
    final last = String.fromCharCode(find.runes.last);
    final before = wholeWords && _spaced.hasMatch(first) ? '(?<!$_inWord)' : '';
    final after = wholeWords && _spaced.hasMatch(last) ? '(?!$_inWord)' : '';
    // A picture's mark is found first and kept: the 2 in {{IMG:2}} is no
    // word of the text.
    return RegExp(
      '(\\{\\{IMG:\\d+\\}\\})|$before${RegExp.escape(find)}$after',
      caseSensitive: matchCase,
      unicode: true,
    );
  }

  /// How many places in [text] it changes.
  int countIn(String text) =>
      _pattern.allMatches(text).where((m) => m.group(1) == null).length;

  String applyTo(String text) =>
      text.replaceAllMapped(_pattern, (m) => m.group(1) ?? replace);
}
