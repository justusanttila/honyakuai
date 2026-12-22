import 'honorifics.dart';
import 'languages.dart';

/// The writing systems the app tells apart. Japanese is its own: kana and
/// kanji together.
enum WritingScript {
  japanese,
  han,
  hangul,
  latin,
  cyrillic,
  greek,
  arabic,
  hebrew,
  thai,
  lao,
  khmer,
  myanmar,
  devanagari,
  bengali,
  tamil,
  other;

  /// Scripts written without spaces between words, so a term is found as
  /// a plain run of characters, not as a whole word.
  bool get unspaced => switch (this) {
    japanese || han || thai || lao || khmer || myanmar => true,
    _ => false,
  };

  /// Whether text in this script can be told apart from text in [other]
  /// by its characters alone. Japanese and Chinese share kanji.
  bool distinctFrom(WritingScript other) {
    if (this == other) return false;
    const cjk = {WritingScript.japanese, WritingScript.han};
    if (cjk.contains(this) && cjk.contains(other)) return false;
    return true;
  }

  /// Whether [rune] is a letter of this script.
  bool hasLetter(int rune) => scriptOfLetter(rune) == this ||
      (this == WritingScript.japanese && scriptOfLetter(rune) == han);

  /// Rough English characters (with spaces and Markdown) per character of
  /// text in this script, for length estimates. Only a starting point: the
  /// progress bar learns the real ratio from finished batches.
  double get englishCharsPerChar => switch (this) {
    japanese => 2.5,
    han => 3.2,
    hangul => 2.2,
    thai || lao || khmer || myanmar => 1.0,
    arabic || hebrew => 1.25,
    devanagari || bengali || tamil => 1.1,
    _ => 1.15,
  };
}

/// The script [rune] is a letter of, or [WritingScript.other] for
/// punctuation, digits, spaces and symbols. Kana is
/// [WritingScript.japanese], kanji [WritingScript.han].
WritingScript scriptOfLetter(int rune) {
  if (rune < 0x80) {
    final lower = rune | 0x20;
    return lower >= 0x61 && lower <= 0x7a
        ? WritingScript.latin
        : WritingScript.other;
  }
  if ((rune >= 0x3041 && rune <= 0x30fa) ||
      (rune >= 0x31f0 && rune <= 0x31ff) ||
      (rune >= 0xff66 && rune <= 0xff9f)) {
    return WritingScript.japanese;
  }
  if ((rune >= 0x3400 && rune <= 0x4dbf) ||
      (rune >= 0x4e00 && rune <= 0x9fff) ||
      (rune >= 0xf900 && rune <= 0xfaff) ||
      (rune >= 0x20000 && rune <= 0x2ffff)) {
    return WritingScript.han;
  }
  if ((rune >= 0xac00 && rune <= 0xd7a3) ||
      (rune >= 0x1100 && rune <= 0x11ff) ||
      (rune >= 0x3131 && rune <= 0x318e)) {
    return WritingScript.hangul;
  }
  if ((rune >= 0xc0 && rune <= 0x24f && rune != 0xd7 && rune != 0xf7) ||
      (rune >= 0x1e00 && rune <= 0x1eff)) {
    return WritingScript.latin;
  }
  if (rune >= 0x400 && rune <= 0x52f) return WritingScript.cyrillic;
  if (rune >= 0x370 && rune <= 0x3ff) return WritingScript.greek;
  if ((rune >= 0x620 && rune <= 0x64a) ||
      (rune >= 0x66e && rune <= 0x6d3) ||
      (rune >= 0x6fa && rune <= 0x6ff) ||
      (rune >= 0x750 && rune <= 0x77f)) {
    return WritingScript.arabic;
  }
  if (rune >= 0x5d0 && rune <= 0x5ea) return WritingScript.hebrew;
  if (rune >= 0xe01 && rune <= 0xe4e) return WritingScript.thai;
  if (rune >= 0xe81 && rune <= 0xedf) return WritingScript.lao;
  if (rune >= 0x1780 && rune <= 0x17dd) return WritingScript.khmer;
  if (rune >= 0x1000 && rune <= 0x109f) return WritingScript.myanmar;
  if (rune >= 0x900 && rune <= 0x97f) return WritingScript.devanagari;
  if (rune >= 0x980 && rune <= 0x9ff) return WritingScript.bengali;
  if (rune >= 0xb80 && rune <= 0xbff) return WritingScript.tamil;
  return WritingScript.other;
}

/// What the app knows about one language: its name, its script, and any
/// rules of its own for prompts and checks.
///
/// Every language works with the generic profile, built from its script.
/// A few have special rules on top ([LanguageProfile.of]): Japanese keeps
/// everything the app learned translating light novels, and Korean and
/// Chinese add their own conventions.
class LanguageProfile {
  const LanguageProfile({
    required this.code,
    required this.name,
    required this.script,
    this.translationRules = const [],
    this.glossaryRules = const [],
    this.keepHonorificsRule,
    this.dropHonorificsRule,
    this.charsPerEnglishChar,
  });

  /// A language with no special rules: everything comes from its script.
  factory LanguageProfile.generic(String code) {
    final normalized = Languages.normalize(code);
    return LanguageProfile(
      code: normalized,
      name: Languages.nameOf(normalized),
      script: scriptOfLanguage(normalized),
    );
  }

  /// The profile for [code]: the special one when there is one.
  factory LanguageProfile.of(String? code) {
    final normalized = Languages.normalize(code);
    return _special[Languages.baseOf(normalized)]?.withCode(normalized) ??
        LanguageProfile.generic(normalized);
  }

  final String code;
  final String name;
  final WritingScript script;

  /// Rules added to the translation prompt when this is the source
  /// language, one sentence or line each.
  final List<String> translationRules;

  /// Rules for how glossary terms in this language are written.
  final List<String> glossaryRules;

  /// The rule about honorifics in the prompts, and what takes its place in
  /// a series that drops them. Null for a language without honorifics.
  final String? keepHonorificsRule;
  final String? dropHonorificsRule;

  bool get hasHonorifics => keepHonorificsRule != null;

  final double? charsPerEnglishChar;

  bool get isJapanese => Languages.baseOf(code) == Languages.japanese;
  bool get isEnglish => Languages.baseOf(code) == Languages.english;

  /// English characters per character of this language (see
  /// [WritingScript.englishCharsPerChar]); English itself is the measure.
  double get englishCharsPerChar =>
      charsPerEnglishChar ?? (isEnglish ? 1.0 : script.englishCharsPerChar);

  LanguageProfile withCode(String newCode) => newCode == code
      ? this
      : LanguageProfile(
          code: newCode,
          name: Languages.nameOf(newCode),
          script: script,
          translationRules: translationRules,
          glossaryRules: glossaryRules,
          keepHonorificsRule: keepHonorificsRule,
          dropHonorificsRule: dropHonorificsRule,
          charsPerEnglishChar: charsPerEnglishChar,
        );

  static final Map<String, LanguageProfile> _special = {
    'ja': japanese,
    'zh': chinese,
    'ko': korean,
  };

  /// Japanese. Its rules live in the prompts themselves, word for word as
  /// they were written for Japanese light novels, so they are not listed
  /// here (see `translation_prompts.dart`).
  static const japanese = LanguageProfile(
    code: 'ja',
    name: 'Japanese',
    script: WritingScript.japanese,
    keepHonorificsRule:
        'Honorifics: Preserve honorifics for names (e.g. Maria-chan, Takumi-kun, onii-san), but do it ONLY on personal names (e.g., "Wilbert-sama" stays "Wilbert-sama"). Translate titles/roles to English (e.g., "maou-sama" → "demon lord"). Honorifics go AFTER names.',
    dropHonorificsRule:
        'Honorifics: Do NOT keep Japanese honorifics: write "Maria", not "Maria-chan", and never leave -san, -chan, -kun, -sama, -senpai or -dono after a name. Where one says something the scene needs (respect, closeness, a tease), show it through word choice and tone, or a natural English form of address such as "Lady Maria". Translate titles/roles and words for family to English (e.g., "maou-sama" → "demon lord", "onii-san" → "big brother" or the name).',
  );

  static const chinese = LanguageProfile(
    code: 'zh',
    name: 'Chinese',
    script: WritingScript.han,
    translationRules: [
      'Names: write Chinese names in pinyin without tone marks, family name first, each name as one word with its syllables joined (e.g. 林动 → Lin Dong, 萧炎 → Xiao Yan, 欧阳锋 → Ouyang Feng).',
      'Forms of address: translate 师兄/师姐/师弟/师妹, 师父/师尊, 前辈, 大哥 and the like into natural equivalents ("Senior Brother", "Master", "Senior", "Big Brother") and keep them consistent; follow the glossary when it has them.',
      'Cultivation and martial arts terms (境界 realms, 功法 techniques, 丹药 pills, sect names): translate them into clear English and keep them consistent across the book through the glossary.',
      'Convert Chinese quotation marks “” 「」 『』 to English quotes and full-width punctuation （），。！？ to normal punctuation.',
    ],
    glossaryRules: [
      'For character names, write the term exactly as it appears in the Chinese text.',
    ],
  );

  static const _keepKorean =
      'Honorifics and address: keep -ssi, -nim, hyung, noona, oppa and unnie after names when they carry the relationship; translate titles and roles (선배 → senior, 사장님 → the boss) into English.';

  static const korean = LanguageProfile(
    code: 'ko',
    name: 'Korean',
    script: WritingScript.hangul,
    translationRules: [
      'Names: romanize Korean names as the story makes them read naturally in English (e.g. 김독자 → Kim Dokja, 유중혁 → Yoo Joonghyuk), family name first, and keep them consistent.',
      _keepKorean,
      'Speech levels: show formal and casual speech through word choice and tone, not by explaining them.',
      'Status windows and system messages [like this] keep their brackets and are translated.',
    ],
    glossaryRules: [
      'For character names, write the term without particles (김독자, not 김독자는).',
    ],
    keepHonorificsRule: _keepKorean,
    dropHonorificsRule:
        'Honorifics and address: do NOT keep Korean honorifics: write the name alone, without -ssi, -nim, hyung, noona, oppa or unnie, and show the relationship through word choice and tone or a natural English form of address; translate titles and roles (선배 → senior, 사장님 → the boss) into English.',
  );
}

/// The script a language is written in, from its code.
WritingScript scriptOfLanguage(String code) {
  switch (Languages.baseOf(code)) {
    case 'ja':
      return WritingScript.japanese;
    case 'zh':
      return WritingScript.han;
    case 'ko':
      return WritingScript.hangul;
    case 'ru' || 'uk' || 'bg' || 'sr' || 'be' || 'kk' || 'mk' || 'mn':
      return WritingScript.cyrillic;
    case 'el':
      return WritingScript.greek;
    case 'ar' || 'fa' || 'ur' || 'ps':
      return WritingScript.arabic;
    case 'he' || 'yi':
      return WritingScript.hebrew;
    case 'th':
      return WritingScript.thai;
    case 'lo':
      return WritingScript.lao;
    case 'km':
      return WritingScript.khmer;
    case 'my':
      return WritingScript.myanmar;
    case 'hi' || 'mr' || 'ne':
      return WritingScript.devanagari;
    case 'bn':
      return WritingScript.bengali;
    case 'ta':
      return WritingScript.tamil;
    case 'und':
      return WritingScript.other;
    default:
      return WritingScript.latin;
  }
}

/// The language a book is written in and the one it is translated into.
class LanguagePair {
  const LanguagePair(
    this.source,
    this.target, {
    this.honorifics = Honorifics.keep,
  });

  factory LanguagePair.of(String? source, String? target) => LanguagePair(
    LanguageProfile.of(source),
    LanguageProfile.of(
      Languages.isKnown(target) ? target : Languages.english,
    ),
  );

  /// What every book was before the app knew other languages.
  static const japaneseToEnglish = LanguagePair(
    LanguageProfile.japanese,
    LanguageProfile(code: 'en', name: 'English', script: WritingScript.latin),
  );

  final LanguageProfile source;
  final LanguageProfile target;

  /// What the book's series does with honorifics, where [source] has them.
  final Honorifics honorifics;

  LanguagePair withHonorifics(Honorifics honorifics) =>
      LanguagePair(source, target, honorifics: honorifics);

  bool get dropsHonorifics =>
      source.hasHonorifics && honorifics == Honorifics.drop;

  /// [text] with the rule about honorifics this pair goes by, where it has
  /// the one for keeping them.
  String honorificsIn(String text) => dropsHonorifics
      ? text.replaceFirst(
          source.keepHonorificsRule!,
          source.dropHonorificsRule!,
        )
      : text;

  /// The source language's rules for the prompts.
  List<String> get translationRules => [
    for (final rule in source.translationRules) honorificsIn(rule),
  ];

  /// Japanese into English: every prompt reads exactly as it did before
  /// other languages existed.
  bool get isJapaneseToEnglish => source.isJapanese && target.isEnglish;

  /// Whether text left in the source language can be found by its script
  /// in the translation.
  bool get scriptsDiffer => source.script != WritingScript.other &&
      source.script.distinctFrom(target.script);

  /// Expected translated characters per source character.
  double get lengthRatio =>
      source.englishCharsPerChar / target.englishCharsPerChar;

  @override
  bool operator ==(Object other) =>
      other is LanguagePair &&
      other.source.code == source.code &&
      other.target.code == target.code &&
      other.dropsHonorifics == dropsHonorifics;

  @override
  int get hashCode => Object.hash(source.code, target.code, dropsHonorifics);

  @override
  String toString() => '${source.code}→${target.code}';
}
