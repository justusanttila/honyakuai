import 'dart:convert';
import 'dart:math';

/// Helper for generating fake translations during development/testing
class FakeTranslationHelper {
  /// Generate fake metadata JSON for testing
  static String generateMetaJson({
    required String bookTitle,
    required String bookAuthor,
    required List<dynamic> pages,
  }) {
    final fakeData = {
      'book_title': 'The Adventures of $bookTitle (EN)',
      'book_author': bookAuthor,
      'page_titles': pages.map((p) {
        return {
          'id': p.id,
          'title': 'Chapter ${_extractNumber(p.id)} - ${_generateFakeTitle()}',
        };
      }).toList(),
    };
    return jsonEncode(fakeData);
  }

  /// Generate fake translation for content
  static String generateFakeTranslation(String content) {
    // Simple fake translation: wrap content in markers
    return '[TRANSLATED] $content [/TRANSLATED]';
  }

  /// Generate fake title for chapter
  static String generateFakeChapterTitle(int chapterNumber) {
    final titles = [
      'The Beginning',
      'A New Adventure',
      'Unexpected Encounter',
      'The Challenge',
      'Rising Action',
      'The Turning Point',
      'Revelation',
      'The Climax',
      'Resolution',
      'Epilogue',
    ];

    final index = (chapterNumber - 1) % titles.length;
    return 'Chapter $chapterNumber: ${titles[index]}';
  }

  /// Generate fake summary
  static String generateFakeSummary(int chapterNumber) {
    return 'This is a fake summary for chapter $chapterNumber. '
        'It describes the events that happen in this chapter.';
  }

  /// Extract number from ID string
  static int _extractNumber(String id) {
    final match = RegExp(r'\d+').firstMatch(id);
    return match != null ? int.tryParse(match.group(0)!) ?? 1 : 1;
  }

  /// Generate a random fake title
  static String _generateFakeTitle() {
    final adjectives = [
      'Mysterious',
      'Dangerous',
      'Hidden',
      'Ancient',
      'Forbidden'
    ];
    final nouns = ['Secret', 'Path', 'Journey', 'Discovery', 'Truth'];
    final random = Random();

    return '${adjectives[random.nextInt(adjectives.length)]} '
        '${nouns[random.nextInt(nouns.length)]}';
  }

  /// Generate fake translated HTML content
  static String generateFakeHtmlTranslation(String htmlContent) {
    // Replace Japanese-looking characters with English equivalents
    var translated = htmlContent;

    // Simple pattern replacement for demonstration
    translated =
        translated.replaceAll(RegExp(r'[\u3040-\u309F]'), 'a'); // Hiragana
    translated =
        translated.replaceAll(RegExp(r'[\u30A0-\u30FF]'), 'ka'); // Katakana
    translated =
        translated.replaceAll(RegExp(r'[\u4E00-\u9FFF]'), 'X'); // Kanji

    return '[FAKE TRANSLATION]\n$translated\n[/FAKE TRANSLATION]';
  }

  /// Generate fake glossary entries
  static List<Map<String, dynamic>> generateFakeGlossaryEntries(int count) {
    return List.generate(count, (i) {
      return {
        'term': 'Term${i + 1}',
        'preferred_en': 'Translation${i + 1}',
        'pos': 'noun',
        'priority': 50,
        'aliases': [],
      };
    });
  }
}
