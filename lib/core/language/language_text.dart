import 'language_profile.dart';

/// Text measurements and searches that depend on the language: counting
/// letters, finding source text left in a translation, and finding a
/// glossary term as a word of its own.
abstract final class LanguageText {
  /// Letters of [language]'s script in [text].
  static int sourceLetters(LanguageProfile language, String text) {
    var count = 0;
    for (final rune in text.runes) {
      if (language.script.hasLetter(rune)) count++;
    }
    return count;
  }

  /// Letters of the translation in [text]: when the two languages have
  /// scripts of their own, letters not of the source script (so text left
  /// untranslated does not count); otherwise every letter.
  static int translatedLetters(LanguagePair pair, String text) {
    var count = 0;
    for (final rune in text.runes) {
      final script = scriptOfLetter(rune);
      if (script == WritingScript.other) continue;
      if (pair.scriptsDiffer && pair.source.script.hasLetter(rune)) continue;
      count++;
    }
    return count;
  }

  static final RegExp _japaneseRun = RegExp(
    r'[　-〿぀-ヿｦ-ﾟ㐀-䶿一-鿿]+',
  );

  /// Runs of source-language text in [translation]: words the model left
  /// untranslated. Empty when the two languages share a script, since
  /// nothing then tells them apart.
  static List<String> leftoverSpans(LanguagePair pair, String translation) {
    if (!pair.scriptsDiffer) return const [];
    final script = pair.source.script;
    if (script == WritingScript.japanese) {
      return _japaneseRun
          .allMatches(translation)
          .map((m) => m.group(0)!)
          // Lone punctuation such as 「 is fixed elsewhere; flag words.
          .where((span) => span.runes.any(script.hasLetter))
          .toList();
    }
    final spans = <String>[];
    final runes = translation.runes.toList();
    var i = 0;
    while (i < runes.length) {
      if (!script.hasLetter(runes[i])) {
        i++;
        continue;
      }
      final start = i;
      var end = i + 1;
      // Spaces and marks inside a run of source words belong to it.
      var j = end;
      while (j < runes.length) {
        if (script.hasLetter(runes[j])) {
          end = j + 1;
          j++;
        } else if (scriptOfLetter(runes[j]) == WritingScript.other &&
            !_isLineBreak(runes[j])) {
          j++;
        } else {
          break;
        }
      }
      spans.add(String.fromCharCodes(runes.sublist(start, end)));
      i = end;
    }
    return spans;
  }

  static bool _isLineBreak(int rune) => rune == 0x0a || rune == 0x0d;

  /// Kanji that follow a Japanese name without making it a different word:
  /// honorifics, plurals, family and title suffixes.
  static const _nameSuffixKanji = '様殿君氏達家嬢姫卿王妃兄姉公隊組';

  /// Hiragana that make the kanji before them a verb or an adjective (歩く,
  /// 光る), and not what follows a name (歩くん, 光って, 光みたい).
  static final _okurigana = RegExp(
    'く(?!ん|ら)|[きけこ](?!と|ど|そ|れ|の)|[るれろりむめうえぶべびつ]|'
    'み(?!たい|んな)|い(?!る|な|ま|わ)|っ(?!て|ぽ|ち)|か(?=な[いかけく]|れ|せ)',
  );

  /// [text] with full-width letters, digits and marks as plain ones, since
  /// 副委員長Ｂ and 副委員長B are one name. The length stays the same.
  static String foldWidth(String text) {
    // A paragraph is searched for every term of the glossary in turn, so the
    // last one is kept.
    if (identical(text, _lastText) || identical(text, _lastFolded)) {
      return _lastFolded;
    }
    if (!text.contains(_fullWidth)) return text;
    final folded = text.replaceAllMapped(
      _fullWidth,
      (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xfee0),
    );
    _lastText = text;
    return _lastFolded = folded;
  }

  static final _fullWidth = RegExp('[\uff01-\uff5e]');
  static String _lastText = '';
  static String _lastFolded = '';

  /// Letters that carry on the word before them: ー and the small kana.
  static const _carriesOn = 'ーァィゥェォッャュョヮ';

  /// Whether [text] uses [term] in a way worth telling the translator about.
  ///
  /// Looser than [containsTerm]: the glossary is a hint, so a term is found
  /// inside a compound too (オーク in オークジェネラル, 討伐 in 大討伐). Only
  /// katakana need care, as short words turn up inside unrelated ones (ティー
  /// in パーティー, ゴブ in ゴブリン): there a term counts at the start of a
  /// longer word from three letters, and at its end from four.
  static bool hintsAtTerm(String text, String term) {
    text = foldWidth(text);
    term = foldWidth(term);
    if (term.isEmpty) return false;
    if (term.runes.any((r) => _japaneseScriptOf(r) != _JaScript.katakana)) {
      return text.contains(term);
    }
    bool katakanaAt(int i) =>
        i >= 0 &&
        i < text.length &&
        _japaneseScriptOf(text.codeUnitAt(i)) == _JaScript.katakana;
    for (
      var at = text.indexOf(term);
      at >= 0;
      at = text.indexOf(term, at + 1)
    ) {
      final end = at + term.length;
      final before = katakanaAt(at - 1);
      final after = katakanaAt(end);
      if (after && _carriesOn.contains(text[end])) continue;
      if (!before && !after) return true;
      if (!before && term.length >= 3) return true;
      if (!after && term.length >= 4) return true;
    }
    return false;
  }

  /// Whether [term] appears in [text] as a word of its own in
  /// [language], not as part of a longer word.
  ///
  /// - Japanese: a katakana term must not have katakana right before or
  ///   after it (リン is not in リンゴ), and a kanji term must not have
  ///   kanji around it, except for suffixes such as 様 or 達. A single kanji
  ///   is not found where hiragana make it a verb (歩 in 歩く). Hiragana and
  ///   other edges are not checked, since hiragana particles follow names.
  ///   This misses a name written right after another kanji word (山田太郎
  ///   for a term 太郎), which is the price of not flagging every compound.
  /// - Korean: the term must not follow another Hangul letter; particles
  ///   after it (는, 이, 에게) are fine.
  /// - Other languages written without spaces (Chinese, Thai): anywhere.
  /// - Languages with spaces: a whole word, ignoring case.
  ///
  /// Full-width and plain letters count as the same ([foldWidth]).
  static bool containsTerm(LanguageProfile language, String text, String term) {
    if (term.isEmpty) return false;
    text = foldWidth(text);
    term = foldWidth(term);
    final script = language.script;
    if (script == WritingScript.japanese) return _containsJapanese(text, term);
    if (script.unspaced) return text.contains(term);
    final haystack = script == WritingScript.hangul ? text : text.toLowerCase();
    final needle = script == WritingScript.hangul ? term : term.toLowerCase();
    var from = 0;
    while (true) {
      final at = haystack.indexOf(needle, from);
      if (at < 0) return false;
      from = at + 1;
      final before = at == 0 ? null : _runeBefore(haystack, at);
      final end = at + needle.length;
      final after = end >= haystack.length ? null : _runeAt(haystack, end);
      final joinedBefore =
          before != null && scriptOfLetter(before) != WritingScript.other;
      final joinedAfter =
          script != WritingScript.hangul &&
          after != null &&
          scriptOfLetter(after) != WritingScript.other;
      if (!joinedBefore && !joinedAfter) return true;
    }
  }

  static bool _containsJapanese(String text, String term) {
    final first = _japaneseScriptOf(term.runes.first);
    final last = _japaneseScriptOf(term.runes.last);
    var from = 0;
    while (true) {
      final at = text.indexOf(term, from);
      if (at < 0) return false;
      from = at + 1;
      final before = at == 0 ? null : _runeBefore(text, at);
      final end = at + term.length;
      final after = end >= text.length ? null : _runeAt(text, end);
      final joinedBefore =
          before != null &&
          first != _JaScript.other &&
          _japaneseScriptOf(before) == first;
      final joinedAfter =
          after != null &&
          last != _JaScript.other &&
          _japaneseScriptOf(after) == last &&
          !(last == _JaScript.kanji &&
              _nameSuffixKanji.contains(String.fromCharCode(after)));
      final conjugated =
          last == _JaScript.kanji &&
          term.runes.length == 1 &&
          _okurigana.matchAsPrefix(text, end) != null;
      if (!joinedBefore && !joinedAfter && !conjugated) return true;
    }
  }

  static int _runeBefore(String text, int index) {
    final unit = text.codeUnitAt(index - 1);
    if (index >= 2 && unit >= 0xdc00 && unit <= 0xdfff) {
      return text.substring(index - 2, index).runes.first;
    }
    return unit;
  }

  static int _runeAt(String text, int index) {
    final unit = text.codeUnitAt(index);
    if (unit >= 0xd800 && unit <= 0xdbff && index + 1 < text.length) {
      return text.substring(index, index + 2).runes.first;
    }
    return unit;
  }

  static _JaScript _japaneseScriptOf(int rune) {
    if ((rune >= 0x30a1 && rune <= 0x30fa) ||
        rune == 0x30fc ||
        (rune >= 0xff66 && rune <= 0xff9f) ||
        (rune >= 0x31f0 && rune <= 0x31ff)) {
      return _JaScript.katakana;
    }
    if ((rune >= 0x4e00 && rune <= 0x9fff) ||
        (rune >= 0x3400 && rune <= 0x4dbf) ||
        (rune >= 0x20000 && rune <= 0x2ffff) ||
        rune == 0x3005) {
      return _JaScript.kanji;
    }
    return _JaScript.other;
  }
}

enum _JaScript { katakana, kanji, other }
