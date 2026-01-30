import 'dart:convert';
import 'dart:math';

class FakeAIGenerator {
  static final Random _random = Random();

  /// Generates a fake translation response based on the prompt type
  static Future<String> generateFakeTranslation(String prompt) async {
    await simulateDelay();

    if (prompt.contains('metadata')) {
      return _generateFakeMetadataJson(prompt);
    } else if (prompt.contains('chapter title')) {
      return _generateFakeChapterTitle();
    } else {
      return _generateFakeTranslationJson(prompt);
    }
  }

  /// Generates text with random English letters (not words)
  static String _generateMixedText(int length) {
    final englishLetters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';

    final buffer = StringBuffer();
    for (int i = 0; i < length; i++) {
      buffer.write(englishLetters[_random.nextInt(englishLetters.length)]);
    }

    return buffer.toString();
  }

  /// Generates text by replacing Japanese characters with random English letters
  static String _replaceJapaneseWithEnglish(String text) {
    final englishLetters =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';

    // First replace punctuation
    String result = text
        .replaceAll('。', '.')
        .replaceAll('、', ',')
        .replaceAll('「', '"')
        .replaceAll('」', '"')
        .replaceAll('『', '"')
        .replaceAll('』', '"')
        .replaceAll('…', '...')
        .replaceAll('！', '!')
        .replaceAll('？', '?');

    // Then replace Japanese characters with random English letters
    result = result.replaceAllMapped(
      RegExp(r'[\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FAF]'),
      (match) => englishLetters[_random.nextInt(englishLetters.length)],
    );

    return result;
  }

  /// Parses the prompt to extract content or pages
  static dynamic _parseContentFromPrompt(String prompt) {
    // Extract the JSON part from the prompt
    final jsonStart = prompt.indexOf('{');
    if (jsonStart == -1) return null;

    final jsonString = prompt.substring(jsonStart);
    try {
      final data = jsonDecode(jsonString);
      
      // Check if it's the new format with single content
      if (data['content'] != null) {
        return data['content'] as String;
      }
      
      // Fall back to old format with pages
      final pages = data['pages'] as List<dynamic>? ?? [];
      return pages.map((page) => page as Map<String, dynamic>).toList();
    } catch (e) {
      return null;
    }
  }

  /// Generates fake metadata JSON
  static String _generateFakeMetadataJson(String prompt) {
    // Extract all chapter entries, including empty ones
    final chapterMatches = RegExp(r'Chapter: (.*)').allMatches(prompt);
    
    // Generate chapters: keep empty ones empty, fake translate non-empty ones
    final chapters = <String>[];
    for (int i = 0; i < chapterMatches.length; i++) {
      final match = chapterMatches.elementAt(i);
      final chapterText = match.group(1)?.trim() ?? '';
      chapters.add(chapterText.isEmpty ? '' : 'Chapter ${i + 1}');
    }

    return jsonEncode({
      'title': 'Fake Title',
      'author': 'Fake Author',
      'chapters': chapters,
    });
  }

  /// Generates a fake chapter title
  static String _generateFakeChapterTitle() {
    return _generateMixedText(75);
  }

  /// Generates fake translation JSON response, replacing Japanese characters with English
  static String _generateFakeTranslationJson(String prompt) {
    final parsedData = _parseContentFromPrompt(prompt);

    // Handle new format with single content
    if (parsedData is String) {
      final content = parsedData;
      final translatedContent = _replaceJapaneseWithEnglish(content);

      final glossaryEntries = List.generate(
          5,
          (index) => {
                'term': _generateMixedText(8),
                'preferred_en': _generateMixedText(12),
                'reading': _generateMixedText(6),
                'pos': 'noun',
              });

      return jsonEncode({
        'content': translatedContent,
        'glossary_entries': glossaryEntries,
      });
    }

    // Handle old format with pages array
    final pagesData = parsedData as List<Map<String, dynamic>>? ?? [];

    if (pagesData.isEmpty) {
      // Fallback for test prompts without JSON
      final pageCount = _extractPageCount(prompt);
      final pages = <Map<String, dynamic>>[];

      for (int i = 1; i <= pageCount; i++) {
        final translatedHtml = '''
        <p>${_generateMixedText(50)}</p>
        <p>${_generateMixedText(45)}</p>
        <p>${_generateMixedText(40)}</p>
      ''';

        final footnotes = [
          {'id': '1', 'content': _generateMixedText(25)},
          {'id': '2', 'content': _generateMixedText(20)},
        ];

        final summary = _generateMixedText(30);

        pages.add({
          'id': i.toString(),
          'translated_html': translatedHtml,
          'footnotes': footnotes,
          'summary': summary,
        });
      }

      final glossaryEntries = List.generate(
          5,
          (index) => {
                'term': _generateMixedText(8),
                'translation': _generateMixedText(12),
                'reading': _generateMixedText(6),
              });

      return jsonEncode({
        'pages': pages,
        'glossary_entries': glossaryEntries,
      });
    }

    final pages = <Map<String, dynamic>>[];

    for (final pageData in pagesData) {
      final content = pageData['content'] as String? ?? '';
      final translatedHtml = _replaceJapaneseWithEnglish(content);

      final footnotes = [
        {'id': '1', 'content': _generateMixedText(125)},
        {'id': '2', 'content': _generateMixedText(100)},
      ];

      final summary = _generateMixedText(150);

      pages.add({
        'id': pageData['id'],
        'translated_html': translatedHtml,
        'footnotes': footnotes,
        'summary': summary,
      });
    }

    final glossaryEntries = List.generate(
        5,
        (index) => {
              'term': _generateMixedText(40),
              'translation': _generateMixedText(60),
              'reading': _generateMixedText(30),
            });

    return jsonEncode({
      'pages': pages,
      'glossary_entries': glossaryEntries,
    });
  }

  /// Extracts page count from prompt (default to 3 if not found)
  static int _extractPageCount(String prompt) {
    final pageMatch =
        RegExp(r'(\d+)\s*pages?').firstMatch(prompt.toLowerCase());
    if (pageMatch != null) {
      final count = int.tryParse(pageMatch.group(1) ?? '3');
      return count ?? 3;
    }
    return 3;
  }

  /// Simulates API delay (500-2000ms)
  static Future<void> simulateDelay() async {
    final delay = 500 + _random.nextInt(1500);
    await Future.delayed(Duration(milliseconds: delay));
  }
}
