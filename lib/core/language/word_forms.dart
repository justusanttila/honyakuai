/// Recognizes forms of one English word: "subjugated" for "subjugation".
///
/// It works from endings, not a dictionary, so it takes a few unrelated
/// words for forms of each other and misses irregular ones (fight, fought).
abstract final class WordForms {
  static final _words = RegExp(r"[A-Za-z]+");

  /// Letters two forms must have in common before their endings.
  static const _minStem = 4;

  static const _endings = {
    '', 'e', 's', 'es', 'ed', 'd', 'ing', 'ings', //
    'er', 'ers', 'or', 'ors', 'r', 'rs',
    'ion', 'ions', 'ation', 'ations', 'ive',
    'y', 'ies', 'ied', 'ly', 'ily', 'al', 'ally', 'ic', 'ment', 'ments',
    'ance', 'ence', 'ful', 'less', 'an', 'en',
  };

  static bool same(String a, String b) {
    a = a.toLowerCase();
    b = b.toLowerCase();
    if (a == b) return true;
    final shorter = a.length < b.length ? a.length : b.length;
    var common = 0;
    while (common < shorter && a[common] == b[common]) {
      common++;
    }
    for (var stem = common; stem >= _minStem; stem--) {
      if (_isEnding(a, stem) && _isEnding(b, stem)) return true;
    }
    return false;
  }

  /// Whether [word] is its first [stem] letters and an ending, with the last
  /// letter doubled in between or not (trapping).
  static bool _isEnding(String word, int stem) {
    final rest = word.substring(stem);
    return _endings.contains(rest) ||
        (rest.length > 2 &&
            rest[0] == word[stem - 1] &&
            _endings.contains(rest.substring(1)));
  }

  /// Whether [text] has a form of every word of [term], in any order. For a
  /// capitalized word only forms in lower case count: "Subjugation" may be
  /// "subjugated", but "Maries" is not "Marie" spelled right.
  static bool contains(String text, String term) {
    final wanted = _words.allMatches(term).map((m) => m[0]!).toList();
    if (wanted.isEmpty) return false;
    final found = {for (final m in _words.allMatches(text)) m[0]!};
    return wanted.every((word) {
      final name = _isCapital(word);
      return found.any(
        (other) => !(name && _isCapital(other)) && same(word, other),
      );
    });
  }

  static bool _isCapital(String word) => word[0] != word[0].toLowerCase();
}
