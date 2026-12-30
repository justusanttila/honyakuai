import '../../../../core/language/language_profile.dart';
import '../../../../core/language/language_text.dart';
import '../../../../core/language/word_forms.dart';
import '../../data/models/glossary.dart';

/// Tells which person a name in the text can mean.
///
/// Characters are written with ・ between their names (一ノ瀬・宗一郎), and a
/// whole family shares the first of them. The family name alone is no mention
/// of any one relative, so it is looked up on its own: in an entry for it, or
/// in the English its owners have in common.
class GlossaryNames {
  GlossaryNames(this.glossary, this.language, {this.target}) {
    for (final entry in glossary) {
      if (entry.isSystem) continue;
      _ownTerms.add(entry.term.trim());
      final parts = partsOf(entry.term);
      if (parts.length < 2 || entry.preferredEnglish.trim().isEmpty) continue;
      for (final part in parts.toSet()) {
        (_owners[part] ??= []).add(entry);
      }
    }
  }

  static final _brackets = RegExp(r'[<>\[\]]');

  final List<GlossaryEntry> glossary;
  final LanguageProfile language;

  /// The language translated into; English unless given.
  final LanguageProfile? target;

  final _ownTerms = <String>{};

  /// The full names each part belongs to.
  final _owners = <String, List<GlossaryEntry>>{};

  static final _dots = RegExp(r'[・･·•]');
  static final _spaces = RegExp(r'\s+');
  static final _kanji = RegExp(r'[\u3400-\u4dbf\u4e00-\u9fff々]');

  /// One kanji or only hiragana: 光 is Hikaru or light, さくら a girl or a
  /// cherry tree.
  static final _alsoAWord = RegExp(
    r'^(?:[\u3400-\u4dbf\u4e00-\u9fff]|[\u3041-\u309fー]+)$',
  );

  /// What follows a name only when it is a person's.
  static const _personSuffixes = [
    'さん', 'ちゃん', 'くん', '君', 'さま', '様', '殿', '氏', '嬢', //
    '先輩', '先生', 'たち', '達',
  ];

  /// The names in [term], one unless it is written with ・.
  static List<String> partsOf(String term) =>
      term.trim().split(_dots).where((part) => part.isNotEmpty).toList();

  static List<String> _words(String english) =>
      english.trim().split(_spaces).where((w) => w.isNotEmpty).toList();

  /// Whether the English of [entry] says how to write [part] of its name.
  /// "Souichirou" for 一ノ瀬・宗一郎 is only the given name, which comes last
  /// in a Japanese name and first in one written in katakana.
  static bool _translatesPart(GlossaryEntry entry, String part) {
    if (_words(entry.preferredEnglish).length != 1) return true;
    final parts = partsOf(entry.term);
    return part == (_kanji.hasMatch(entry.term) ? parts.last : parts.first);
  }

  /// Whether [part] alone can stand for [entry]. A katakana entry with ・
  /// may be a thing (デモン・サイズ, "Demon Scythe"), whose last word is often
  /// an ordinary one (サイズ is also "size"). Unless it is known to be a
  /// person, only its first part counts.
  static bool _namesSomeone(GlossaryEntry entry, String part) =>
      entry.gender != null ||
      _kanji.hasMatch(entry.term) ||
      partsOf(entry.term).first == part;

  /// Names several people share that have no entry of their own, with the
  /// English all of them have in common: 一ノ瀬 is "Ichinose" when the glossary
  /// has "Souichirou Ichinose" and "Chizuru Ichinose".
  late final List<GlossaryEntry> sharedNames = [
    for (final MapEntry(key: part, value: owners) in _owners.entries)
      if (part.length > 1 && owners.length > 1 && !_ownTerms.contains(part))
        if (_commonEnglish(part, owners) case final english
            when english.isNotEmpty)
          GlossaryEntry(term: part, preferredEnglish: english),
  ];

  /// The English of [part] in the name of [entry], when that has as many
  /// words as the name has parts: オムイ is "Omui" in "Meriel Shim Omui". A
  /// name with kanji turns round in English, a katakana one doesn't.
  static String? _wordFor(GlossaryEntry entry, String part) {
    final parts = partsOf(entry.term);
    final words = _words(entry.preferredEnglish);
    if (words.length != parts.length) return null;
    final at = parts.indexOf(part);
    return words[_kanji.hasMatch(entry.term) ? parts.length - 1 - at : at];
  }

  static String _commonEnglish(String part, List<GlossaryEntry> owners) {
    final own = {for (final owner in owners) _wordFor(owner, part)};
    if (own.length == 1 && own.single != null) return own.single!;
    final others = [
      for (final owner in owners.skip(1))
        _words(owner.preferredEnglish.toLowerCase()).toSet(),
    ];
    return _words(owners.first.preferredEnglish)
        .where(
          (word) =>
              word.length > 1 &&
              others.every((words) => words.contains(word.toLowerCase())),
        )
        .join(' ');
  }

  /// Whether [entry] is known to be a person, whose name has one spelling.
  bool _isPerson(GlossaryEntry entry) =>
      entry.gender != null ||
      partsOf(entry.term).length > 1 ||
      _owners.containsKey(entry.term.trim());

  /// [english] without what may differ and still be the same words: capitals,
  /// brackets, curly apostrophes and hyphens.
  static String _plain(String english) => english
      .replaceAll(_brackets, '')
      .replaceAll('\u2019', "'")
      .replaceAll('-', ' ')
      .trim()
      .toLowerCase();

  static final _letter = RegExp(r'\p{L}', unicode: true);

  /// Whether [text] has [english] as words of their own, a plural counting
  /// too: "gobs" is "gob", "goblin" is not. A translation into a language
  /// other than English may bend its words, so there any place counts.
  bool _says(String text, String english) {
    if (!(target?.isEnglish ?? true)) return text.contains(english);
    return _wordings(english).any((wording) {
      for (final match in wording.allMatches(text)) {
        final start = match.start;
        if (start > 0 && _letter.hasMatch(text[start - 1])) continue;
        if (_ending.matchAsPrefix(text, match.end) != null) return true;
      }
      return false;
    });
  }

  static final _ending = RegExp(r"(?:e?s)?(?!\p{L})", unicode: true);

  /// The ways an entry allows itself to be written: "bonus/modifier" is
  /// either, "Jack of All Trades, Master of None" may stop at the comma, and
  /// "Martial Arts" may be one of them.
  static Iterable<String> _wordings(String english) sync* {
    for (final wording in {
      english,
      ...english.split('/'),
      english.split(',').first,
    }.map((w) => w.trim()).where((w) => w.isNotEmpty)) {
      yield wording;
      if (wording.length > 3 && RegExp(r'[^s]s$').hasMatch(wording)) {
        yield wording.substring(0, wording.length - 1);
      }
    }
  }

  /// What [isMissing] looks for, kept since it asks for every entry in every
  /// paragraph. `<Fireball>` in the glossary is right as "Fireball" too: the
  /// brackets follow the original, not the entry.
  static ({String term, String english, List<String> parts}) _look(
    GlossaryEntry entry,
  ) {
    final term = LanguageText.foldWidth(entry.term.trim());
    return (
      term: term,
      english: _plain(entry.preferredEnglish),
      parts: partsOf(term),
    );
  }

  final _looks =
      Map<
        GlossaryEntry,
        ({String term, String english, List<String> parts})
      >.identity();

  /// Whether [source] mentions [entry] and [translation] doesn't use its
  /// English.
  bool isMissing(GlossaryEntry entry, String source, String translation) {
    final (:term, :english, :parts) = _looks[entry] ??= _look(entry);
    if (term.isEmpty || english.isEmpty) return false;
    var text = LanguageText.foldWidth(source);
    if (parts.length < 2) {
      // Inside a full name, the entry for that person is what counts.
      for (final owner in _owners[entry.term.trim()] ?? <GlossaryEntry>[]) {
        final name = LanguageText.foldWidth(owner.term.trim());
        text = text
            .replaceAll(name, '\n')
            .replaceAll(partsOf(name).join(), '\n');
      }
    }
    bool contains(String name) =>
        LanguageText.containsTerm(language, text, name);
    // A name that is an ordinary word too counts only where the text makes
    // clear it is a person. That misses some mistakes, but a note on every
    // 光 and 森 would bury the ones worth reading.
    bool mentions(String name) =>
        language.isJapanese && _alsoAWord.hasMatch(name)
        ? _personSuffixes.any((suffix) => contains('$name$suffix'))
        : contains(name);
    // Most terms are in no given paragraph, so this waits until it is needed.
    late final lower = _plain(translation);
    if (mentions(term) || (parts.length > 1 && contains(parts.join()))) {
      return !_says(lower, english) &&
          // A full name may be shortened after first mention. Other terms
          // may not: "magic" alone is no "magic stone".
          !(_isPerson(entry) &&
              english.contains(' ') &&
              english
                  .split(' ')
                  .any((w) => w.length > 1 && lower.contains(w))) &&
          // 討伐 is "subjugation", but as a verb rightly "subjugated".
          !((target?.isEnglish ?? true) &&
              !_isPerson(entry) &&
              WordForms.contains(translation, entry.preferredEnglish));
    }
    if (parts.length < 2) return false;
    final mentioned = parts.any(
      (part) =>
          part.length > 1 &&
          _owners[part]?.length == 1 &&
          !_ownTerms.contains(part) &&
          _translatesPart(entry, part) &&
          _namesSomeone(entry, part) &&
          mentions(LanguageText.foldWidth(part)),
    );
    return mentioned &&
        !english
            .split(RegExp(r'[\s-]+'))
            .any((w) => w.length > 1 && lower.contains(w));
  }

  /// Whether a full name in [glossary] already says how to write [term], so
  /// that it needs no entry of its own: 野中 when 野中・柚希 is "Yuzuki
  /// Nonaka", but not when it is only "Yuzuki".
  static bool isCovered(String term, Iterable<GlossaryEntry> glossary) =>
      glossary.any((entry) {
        final parts = partsOf(entry.term);
        return parts.length > 1 &&
            parts.contains(term) &&
            _translatesPart(entry, term);
      });

  /// The entry for a part of [fullName] that the full name should replace,
  /// as 野中・柚希 replaces 野中. A name another person has too stays, since it
  /// is the family's.
  static GlossaryEntry? partialToUpgrade(
    String fullName,
    List<GlossaryEntry> glossary,
  ) {
    final parts = partsOf(fullName);
    if (parts.length < 2) return null;
    for (final entry in glossary) {
      if (entry.term.isEmpty || !parts.contains(entry.term)) continue;
      final shared = glossary.any((other) {
        final names = partsOf(other.term);
        return names.length > 1 && names.contains(entry.term);
      });
      if (!shared) return entry;
    }
    return null;
  }
}
