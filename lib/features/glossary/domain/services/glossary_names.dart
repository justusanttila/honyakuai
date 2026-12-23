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

  /// Names several people share that have no entry of their own, with the
  /// English all of them have in common: 一ノ瀬 is "Ichinose" when the glossary
  /// has "Souichirou Ichinose" and "Chizuru Ichinose".
  late final List<GlossaryEntry> sharedNames = [
    for (final MapEntry(key: part, value: owners) in _owners.entries)
      if (part.length > 1 && owners.length > 1 && !_ownTerms.contains(part))
        if (_commonEnglish(owners) case final english when english.isNotEmpty)
          GlossaryEntry(term: part, preferredEnglish: english),
  ];

  static String _commonEnglish(List<GlossaryEntry> owners) {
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

  /// Whether [source] mentions [entry] and [translation] doesn't use its
  /// English.
  bool isMissing(GlossaryEntry entry, String source, String translation) {
    final term = entry.term.trim();
    // "<Fireball>" in the glossary is right as "Fireball" too: the brackets
    // follow the original, not the entry.
    final english = entry.preferredEnglish
        .replaceAll(_brackets, '')
        .trim()
        .toLowerCase();
    if (term.isEmpty || english.isEmpty) return false;
    final parts = partsOf(term);
    var text = source;
    if (parts.length < 2) {
      // Inside a full name, the entry for that person is what counts.
      for (final owner in _owners[term] ?? const <GlossaryEntry>[]) {
        text = text
            .replaceAll(owner.term.trim(), '\n')
            .replaceAll(partsOf(owner.term).join(), '\n');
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
    final lower = translation.replaceAll(_brackets, '').toLowerCase();
    if (mentions(term) || (parts.length > 1 && contains(parts.join()))) {
      return !lower.contains(english) &&
          // A full name may be shortened after first mention.
          !(english.contains(' ') &&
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
          mentions(part),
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
