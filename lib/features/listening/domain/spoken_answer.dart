import '../../../core/text/furigana.dart';
import '../../review/domain/paragraph_mentions.dart';

/// What the voice reads for [answer], an answer of the AI in Markdown: its
/// words without the marks, and paragraphs by chapter and number.
///
/// The voices only read English, and answers name words of the original. Such
/// a word is said by the reading the answer gives beside it, or the one in
/// [readings] (word to kana), or by its own kana. One whose sound isn't known
/// is left out, or "the Japanese" where the sentence would have a hole;
/// [language] is what the original is called.
String spokenAnswer(
  String answer, {
  Map<String, String> readings = const {},
  String language = 'Japanese',
}) {
  final words = readings.keys.where((word) => word.isNotEmpty).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final spoken = _Original(
    words.isEmpty ? null : RegExp(words.map(RegExp.escape).join('|')),
    readings,
    language,
  ).said(_withoutMarks(answer));
  return spoken
      .split('\n')
      .map(_tidy)
      .where((line) => _latin.hasMatch(line) || _digit.hasMatch(line))
      .join('\n');
}

/// The readings printed over the words of [texts], for [spokenAnswer].
Map<String, String> readingsIn(Iterable<String> texts) => {
  for (final text in texts)
    for (final (:base, :reading) in Furigana.pairs(text))
      if (Furigana.isPronunciation(base, reading)) base: reading,
};

final _digit = RegExp(r'\d');
final _latin = RegExp(r'\p{Script=Latin}', unicode: true);

String _withoutMarks(String markdown) => ParagraphMentions.link(markdown)
    .replaceAll(RegExp(r'```[^\n]*'), '')
    .replaceAllMapped(RegExp(r'!?\[([^\]\n]*)\]\(([^)\n]*)\)'), (match) {
      final span = ParagraphMentions.target(match[2]);
      if (span == null) return match[1]!;
      final (:chapterIndex, :from, :to) = span;
      final which = from == to ? 'paragraph $from' : 'paragraphs $from to $to';
      return 'chapter ${chapterIndex + 1}, $which';
    })
    .replaceAll(RegExp(r'https?://\S+'), '')
    // A line across, and the one under a table's head.
    .replaceAll(RegExp(r'^[ \t]*[-*_|: \t]{3,}$', multiLine: true), '')
    .replaceAll(
      RegExp(
        r'^[ \t]*(?:>[ \t]*)*(?:#{1,6}[ \t]+|[-*+][ \t]+)?',
        multiLine: true,
      ),
      '',
    )
    .replaceAll(RegExp(r'\*+|__+|~~|`'), '')
    // The words between a table's lines.
    .replaceAll(RegExp(r'[ \t]+\|[ \t]+'), ', ');

const _letters =
    r'\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}ー々〆';

/// Words of the original, with the readings some have as `{漢字|かな}` and the
/// marks and quotes that go with them.
final _word = RegExp(
  '(?:\\{[^{}|\\n]+\\|[^{}|\\n]+\\}|[$_letters「『〈《【〝])'
  '(?:\\{[^{}|\\n]+\\|[^{}|\\n]+\\}'
  '|[$_letters「」『』〈〉《》【】〝〟、。・！？!?〜～…‥\u3000])*',
  unicode: true,
);
final _letter = RegExp('[$_letters]', unicode: true);
final _kana = RegExp(r'^[\u3041-\u30ffー\s\u3000]+$');
final _notKana = RegExp(r'[^\u3041-\u3096\u30a1-\u30faー]+');

/// Brackets right after a word, or on their own.
final _brackets = RegExp(r'[ \t]*[(（]([^()（）\n]*)[)）]');
final _parts = RegExp(r'\s*[,;/=／、，；:：·・—–]\s*');

/// Before a word that is left out, these need something to follow.
final _needsWord = RegExp(
  r'(?:^|[.!?:,;(]|\b(?:from|of|with|to|by|as|like|than|for|on|in|at|is|was|'
  r'and|or|but|says?|said|uses?|used|using|means?|reads?|writes?|wrote|has|'
  r'had|have|that|where|while|when|because|so|if|here|calls?|chose|chooses))'
  "[\\s\"'“‘]*\$",
  caseSensitive: false,
);

class _Original {
  _Original(this._known, this._readings, this._language);

  final RegExp? _known;
  final Map<String, String> _readings;
  final String _language;

  String said(String text) {
    final result = StringBuffer();
    var from = 0;
    while (true) {
      final match = _word
          .allMatches(text, from)
          .where((match) => _letter.hasMatch(match[0]!))
          .firstOrNull;
      if (match == null) break;
      // In brackets of its own it repeats what was just said.
      final before = text.lastIndexOf(RegExp('[(（]'), match.start);
      if (before >= from) {
        final group = _brackets.matchAsPrefix(text, before);
        if (group != null && group.end > match.start) {
          result.write(text.substring(from, before).trimRight());
          final inside = _inBrackets(group[1]!, result.toString());
          if (inside.isNotEmpty) result.write(' ($inside)');
          from = group.end;
          continue;
        }
      }
      result.write(text.substring(from, match.start));
      from = match.end;
      final word = match[0]!;
      final group = _brackets.matchAsPrefix(text, from);
      final sound = _soundOf(word);
      if (group != null) {
        // "鬱陶しい (uttōshii, gloomy)": the brackets say it all.
        final parts = _partsOf(group[1]!);
        if (parts.isNotEmpty) {
          from = group.end;
          final hasReading = parts.any(_isReading);
          final all = [
            if (!hasReading && sound != null) sound,
            for (final part in parts)
              if (!_isOriginal(part))
                part
              else if (!parts.any((other) => _isRomaji(other)))
                ?_soundOf(part),
          ];
          if (all.isNotEmpty) {
            result.write(all.join(', '));
            if (all.length > 1 && !_endsPhrase.hasMatch(text.substring(from))) {
              result.write(',');
            }
            continue;
          }
        }
      }
      if (sound != null) {
        result.write(sound);
      } else if (_needsWord.hasMatch(result.toString())) {
        final starts = _startsSentence.hasMatch(result.toString());
        result.write('${starts ? 'The' : 'the'} $_language');
      }
      if (RegExp('[。！？!?]\$').hasMatch(word)) result.write('.');
    }
    result.write(text.substring(from));
    return result.toString();
  }

  static final _endsPhrase = RegExp(r'''^["'”’]*(?:[.,;:!?)\n]|\s*$)''');
  static final _startsSentence = RegExp('(?:^|\\n|[.!?])[\\s"\'“‘]*\$');

  static List<String> _partsOf(String inside) => [
    for (final part in inside.split(_parts))
      if (part.trim().isNotEmpty) part.trim(),
  ];

  /// What is said of the brackets with [inside] after [before].
  String _inBrackets(String inside, String before) {
    final parts = _partsOf(inside);
    final last = RegExp(r"([\p{L}'’-]+)\W*$", unicode: true).firstMatch(before);
    final isSaid =
        parts.any(_isRomaji) || (last != null && _isRomaji(last[1]!));
    final result = StringBuffer();
    for (final part in parts) {
      if (_isOriginal(part)) {
        if (isSaid) continue;
        if (_soundOf(part) case final sound?) result.write('$sound, ');
      } else if (isSaid && _letter.hasMatch(part)) {
        // "from 薔薇, bara": the reading takes the word's place.
        result.write('${part.replaceAll(_word, '').trim()} ');
      } else {
        // The original can stand within other words too.
        result.write('${said(part)}, ');
      }
    }
    return result.toString().replaceAll(RegExp(r'[,\s]+$'), '');
  }

  static bool _isOriginal(String part) =>
      _letter.hasMatch(part) && !_latin.hasMatch(part);

  static bool _isReading(String part) =>
      _isRomaji(part) || _kana.hasMatch(part.replaceAll(RegExp('[「」『』]'), ''));

  /// Whether [part] is Japanese in Latin letters. Some English words could be
  /// too ("same"), and then the word is only not said twice.
  static bool _isRomaji(String part) =>
      _romaji.hasMatch(part.toLowerCase().replaceAll(RegExp('["“”*]'), ''));

  static final _romaji = RegExp(
    "^(?:(?:ssh|tch|cch|tts|kk|ss|tt|pp|sh|ch|ts|[kgnhbpmr]y|[kgsztdnhfbpmyrwj])?"
    "[aiueoāīūēōâîûêô](?:n(?![aiueoāīūēō])'?)?|[\\s'’-]|n\\b)+\$",
  );

  /// How [word] is said, in Latin letters, or null when that isn't known.
  String? _soundOf(String word) {
    var kana = word.replaceAllMapped(
      RegExp(r'\{([^{}|\n]+)\|([^{}|\n]+)\}'),
      (match) => match[2]!,
    );
    if (_known case final known?) {
      kana = kana.replaceAllMapped(known, (match) => _readings[match[0]]!);
    }
    if (kana.runes.any(
      (rune) =>
          _letter.hasMatch(String.fromCharCode(rune)) &&
          !_kana.hasMatch(String.fromCharCode(rune)),
    )) {
      return null;
    }
    final said = kana
        .split(_notKana)
        .where((part) => part.isNotEmpty)
        .map(romajiOf)
        .where((part) => part.isNotEmpty)
        .join(' ');
    return said.isEmpty ? null : said;
  }
}

/// What is left of the marks around words that aren't read.
String _tidy(String line) => line
    .replaceAll(RegExp(r'''["“‘']\s*["”’'](?!\p{L})''', unicode: true), '')
    .replaceAll(RegExp(r'[(（]\s*[)）]'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(RegExp(r' ([,.;:!?)])'), (match) => match[1]!)
    .replaceAllMapped(RegExp(r',+([,.;:!?])'), (match) => match[1]!)
    .replaceAll(RegExp(r'\.{2}(?!\.)(?<!\.{3})'), '.')
    .replaceAll(RegExp(r'^[\s,;:]+'), '')
    .trim();

/// [kana] in the Latin letters an English voice says it best by: long vowels
/// are written once, as "ou" and "uu" would be read as English.
String romajiOf(String kana) {
  final letters = [
    for (final rune in kana.runes)
      // Katakana lies as far behind hiragana all the way.
      rune >= 0x30a1 && rune <= 0x30f6 ? rune - 0x60 : rune,
  ].map(String.fromCharCode).toList();
  final result = StringBuffer();
  var doubles = false;
  var last = '';
  for (var i = 0; i < letters.length; i++) {
    final letter = letters[i];
    if (letter == 'っ') {
      doubles = true;
      continue;
    }
    if (letter == 'ー') continue;
    final pair = i + 1 < letters.length
        ? _pairs['$letter${letters[i + 1]}']
        : null;
    var said = pair ?? _syllables[letter];
    if (said == null) continue;
    if (pair != null) i++;
    final isLong =
        pair == null &&
        (letter == 'う' && (last == 'o' || last == 'u') ||
            letter == 'お' && last == 'o' ||
            letter == 'あ' && last == 'a');
    if (isLong) {
      last = '';
      continue;
    }
    if (doubles && !'aiueon'.contains(said[0])) {
      said = said.startsWith('ch') ? 't$said' : '${said[0]}$said';
    }
    doubles = false;
    result.write(said);
    last = said[said.length - 1];
  }
  return result.toString();
}

const _syllables = {
  'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o', //
  'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
  'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
  'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
  'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
  'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
  'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
  'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
  'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
  'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
  'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
  'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
  'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
  'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
  'わ': 'wa', 'ゐ': 'i', 'ゑ': 'e', 'を': 'o', 'ん': 'n', 'ゔ': 'vu',
  'ぁ': 'a', 'ぃ': 'i', 'ぅ': 'u', 'ぇ': 'e', 'ぉ': 'o',
  'ゃ': 'ya', 'ゅ': 'yu', 'ょ': 'yo', 'ゎ': 'wa',
};

/// Two letters that are one syllable.
final _pairs = {
  for (final MapEntry(key: first, value: start) in const {
    'き': 'ky', 'ぎ': 'gy', 'し': 'sh', 'じ': 'j', 'ち': 'ch', 'ぢ': 'j', //
    'に': 'ny', 'ひ': 'hy', 'び': 'by', 'ぴ': 'py', 'み': 'my', 'り': 'ry',
  }.entries) ...{
    '$firstゃ': '${start}a',
    '$firstゅ': '${start}u',
    '$firstょ': '${start}o',
  },
  for (final MapEntry(key: first, value: start) in const {
    'ふ': 'f', 'ゔ': 'v', 'う': 'w', 'つ': 'ts', //
  }.entries) ...{
    '$firstぁ': '${start}a',
    '$firstぃ': '${start}i',
    '$firstぇ': '${start}e',
    '$firstぉ': '${start}o',
  },
  'しぇ': 'she', 'じぇ': 'je', 'ちぇ': 'che', 'てぃ': 'ti', 'でぃ': 'di', //
  'とぅ': 'tu', 'どぅ': 'du', 'でゅ': 'dyu',
};
