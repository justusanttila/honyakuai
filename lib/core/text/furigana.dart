/// Readings written over the original's words, kept in its text as
/// `{野中|のなか}`.
///
/// The book's ruby tags become this at import. Everything that looks for
/// words in the original (search, the glossary, the checks) reads the text
/// without them ([strip]); the reader can draw them over the words
/// ([toRuby]), and the translating model gets them where they tell it
/// something ([forModel]).
abstract final class Furigana {
  static final RegExp _pair = RegExp(r'\{([^{}|\n]+)\|([^{}|\n]+)\}');
  static final RegExp _hiragana = RegExp(r'^[\u3041-\u309fー・\s　]+$');
  static final RegExp _kanji = RegExp(r'[\u3400-\u9fff\uf900-\ufaff々〆]');

  /// Marks some novels print beside each character for emphasis, written
  /// as a reading.
  static final RegExp _dots = RegExp(r'^[・･•·﹅﹆●○◦◉丶、.．･゛]+$');

  /// [base] read as [reading], as it is kept in the text.
  static String write(String base, String reading) => '{$base|$reading}';

  static bool isEmphasis(String reading) => _dots.hasMatch(reading.trim());

  static bool has(String text) => text.contains('|') && _pair.hasMatch(text);

  /// [text] without its readings.
  static String strip(String text) => text.contains('|')
      ? text.replaceAllMapped(_pair, (m) => m.group(1)!)
      : text;

  /// Each word with a reading in [text], in order.
  static Iterable<({String base, String reading})> pairs(String text) =>
      text.contains('|')
      ? _pair
            .allMatches(text)
            .map((m) => (base: m.group(1)!, reading: m.group(2)!))
      : const [];

  /// Whether [reading] only says how [base] is pronounced. Otherwise it is
  /// another word the author put over it, such as `{宿敵|ライバル}`.
  static bool isPronunciation(String base, String reading) =>
      _hiragana.hasMatch(reading) && _kanji.hasMatch(base);

  /// [text] as the model gets it: a pronunciation only the first time the
  /// word comes ([seen] holds those given), another word every time.
  static String forModel(String text, Set<String> seen) => text.contains('|')
      ? text.replaceAllMapped(_pair, (m) {
          final base = m.group(1)!;
          return isPronunciation(base, m.group(2)!) && !seen.add(m.group(0)!)
              ? base
              : m.group(0)!;
        })
      : text;

  /// [html] with its readings as ruby tags.
  static String toRuby(String html) => html.contains('|')
      ? html.replaceAllMapped(
          _pair,
          (m) =>
              '<ruby>${m.group(1)}<rp>(</rp><rt>${m.group(2)}</rt>'
              '<rp>)</rp></ruby>',
        )
      : html;
}
