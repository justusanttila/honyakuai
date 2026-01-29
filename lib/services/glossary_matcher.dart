import '../features/glossary/data/models/glossary.dart';

/// Intelligent glossary matcher that handles:
/// - Partial name matching (full name vs. given name vs. family name)
/// - Case-insensitive matching
/// - Japanese name component analysis
class GlossaryMatcher {
  /// Extract name components from a Japanese name string.
  /// Japanese names typically follow: [Family Name][Given Name] or [Given Name]
  static ({String family, String given}) parseJapaneseName(String name) {
    // This is a heuristic approach since Japanese doesn't have spaces
    // Most characters are 2-4 kanji for family + 1-2 kanji for given
    if (name.isEmpty) {
      return (family: '', given: '');
    }

    // If the name is very short (1-2 characters), assume it's a given name
    if (name.length <= 2) {
      return (family: '', given: name);
    }

    // Split roughly - family names are typically 1-2 characters, given 1-2
    // For now, use a simple heuristic: split roughly in the middle for longer names
    // This is imperfect but helps catch common patterns

    // Common Japanese family names (sample) - in production, this could be a database
    const commonFamilyNames = {
      '山田',
      '佐藤',
      '田中',
      '伊藤',
      '鈴木',
      '渡辺',
      '中村',
      '石川',
      '中島',
      '松本',
      '高橋',
      '小林',
      '加藤',
      '藤田',
      '吉田',
      '本田',
      '福田',
      '村上',
      '石神',
      '東',
      '西',
      '南',
      '北',
      '青',
      '赤',
      '黒',
      '白',
    };

    // Check for known family names at the start
    for (int i = 2; i >= 1; i--) {
      if (name.length > i) {
        final potential = name.substring(0, i);
        if (commonFamilyNames.contains(potential)) {
          return (family: potential, given: name.substring(i));
        }
      }
    }

    // If not found in common list, use heuristic split
    final splitPoint = (name.length / 2).ceil();
    return (
      family: name.substring(0, splitPoint),
      given: name.substring(splitPoint)
    );
  }

  /// Find all matching glossary entries for a given Japanese term.
  /// Returns direct matches and partial name matches.
  static List<GlossaryEntry> findMatches({
    required String japaneseText,
    required List<GlossaryEntry> glossary,
    required bool caseSensitive,
  }) {
    if (glossary.isEmpty) return [];

    final matches = <GlossaryEntry>[];
    final seen = <String>{};

    for (final entry in glossary) {
      if (seen.contains(entry.term)) continue;

      // Direct exact match (case-sensitive or insensitive)
      if (_matches(japaneseText, entry.term, caseSensitive)) {
        matches.add(entry);
        seen.add(entry.term);
        continue;
      }

      // Check aliases
      for (final alias in entry.aliases) {
        if (_matches(japaneseText, alias, caseSensitive)) {
          matches.add(entry);
          seen.add(entry.term);
          break;
        }
      }

      // For person names: check if any name component appears
      if (entry.partOfSpeech == 'person_name' || entry.partOfSpeech == null) {
        final components = parseJapaneseName(entry.term);

        // Check if family name alone appears
        if (components.family.isNotEmpty &&
            _matches(japaneseText, components.family, caseSensitive)) {
          if (!seen.contains(entry.term)) {
            matches.add(entry);
            seen.add(entry.term);
            continue;
          }
        }

        // Check if given name alone appears
        if (components.given.isNotEmpty &&
            _matches(japaneseText, components.given, caseSensitive)) {
          if (!seen.contains(entry.term)) {
            matches.add(entry);
            seen.add(entry.term);
            continue;
          }
        }
      }
    }

    return matches;
  }

  /// Check if a term appears in text with case sensitivity option
  static bool _matches(String text, String term, bool caseSensitive) {
    if (caseSensitive) {
      return text.contains(term);
    } else {
      return text.toLowerCase().contains(term.toLowerCase());
    }
  }

  /// Generate English text variations for matching at different positions
  /// (e.g., "Taro" and "taro" for sentence starts)
  static Set<String> generateEnglishVariants(String english) {
    final variants = <String>{};
    variants.add(english); // Original

    // Capitalized version
    if (english.isNotEmpty) {
      variants.add(english[0].toUpperCase() + english.substring(1));
    }

    // Lowercase version
    variants.add(english.toLowerCase());

    // Split if contains space (first name, last name)
    if (english.contains(' ')) {
      final parts = english.split(' ');
      if (parts.length == 2) {
        variants.add(parts[0]); // First name only
        variants.add(parts[1]); // Last name only
        variants.add(parts[0].toLowerCase());
        variants.add(parts[1].toLowerCase());
      }
    }

    return variants;
  }

  /// Find matching glossary entries in English translations
  /// Handles case variations and name parts
  static Map<String, GlossaryEntry> buildEnglishMatchMap(
    List<GlossaryEntry> glossary,
  ) {
    final matches = <String, GlossaryEntry>{};

    for (final entry in glossary) {
      final variants = generateEnglishVariants(entry.preferredEnglish);
      for (final variant in variants) {
        matches[variant] = entry;
      }
    }

    return matches;
  }

  /// Smart post-processing: fix capitalization issues in translated text
  /// where names should be properly capitalized at sentence starts
  static String fixCapitalizationInTranslation(
    String translation,
    List<GlossaryEntry> glossary,
  ) {
    if (glossary.isEmpty) return translation;

    // Build a map of lowercase English names to their proper forms
    final nameMap = <String, String>{};
    for (final entry in glossary) {
      nameMap[entry.preferredEnglish.toLowerCase()] = entry.preferredEnglish;

      // Also handle name components
      final parts = entry.preferredEnglish.split(' ');
      for (final part in parts) {
        if (part.isNotEmpty) {
          nameMap[part.toLowerCase()] = part;
        }
      }
    }

    // Find sentence starts and check if they're lowercase names
    var result = translation;
    final sentencePattern = RegExp(r'(^|\. |! |\? )([a-z]+)');

    result = result.replaceAllMapped(sentencePattern, (match) {
      final prefix = match.group(1) ?? '';
      final word = match.group(2) ?? '';

      // If this word is a known name, capitalize it
      if (nameMap.containsKey(word.toLowerCase())) {
        return prefix + word[0].toUpperCase() + word.substring(1);
      }
      return match.group(0) ?? '';
    });

    return result;
  }
}
