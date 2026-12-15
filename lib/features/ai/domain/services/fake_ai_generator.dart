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

  /// Parses the prompt to extract markdown content envelopes.
  static dynamic _parseContentFromPrompt(String prompt) {
    // Extract the JSON part from the prompt
    final jsonStart = prompt.indexOf('{');
    if (jsonStart == -1) return null;

    final jsonString = prompt.substring(jsonStart);
    try {
      final data = jsonDecode(jsonString);
      if (data is! Map) return null;

      // Single-page envelope: {"content": "..."}
      if (data['content'] != null) {
        return data['content'] as String;
      }

      // Multi-page envelope: {"pages": {"p0": "...", "p1": "..."}}
      final pages = data['pages'];
      if (pages is Map<String, dynamic>) {
        return pages.map((k, v) => MapEntry(k, v?.toString() ?? ''));
      }

      // Legacy fallback for old list-shaped page payloads.
      if (pages is List<dynamic>) {
        final mapped = <String, String>{};
        for (int i = 0; i < pages.length; i++) {
          final page = pages[i];
          if (page is Map<String, dynamic>) {
            final id = (page['id'] ?? 'p$i').toString();
            final content = (page['content'] ?? '').toString();
            mapped[id] = content;
          }
        }
        return mapped;
      }
    } catch (e) {
      return null;
    }

    return null;
  }

  /// Generates fake metadata JSON
  static String _generateFakeMetadataJson(String prompt) {
    // Extract all chapter entries, including empty ones
    // Numbered titles ("1. プロローグ"), or the older "Chapter: " lines.
    var chapterMatches =
        RegExp(r'^\d+\. (.*)$', multiLine: true).allMatches(prompt);
    if (chapterMatches.isEmpty) {
      chapterMatches = RegExp(r'Chapter: (.*)').allMatches(prompt);
    }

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

    // Handle multi-page markdown envelope.
    if (parsedData is Map<String, String> && parsedData.isNotEmpty) {
      final translatedPages = <String, String>{};
      for (final entry in parsedData.entries) {
        translatedPages[entry.key] = _replaceJapaneseWithEnglish(entry.value);
      }

      final glossaryEntries = List.generate(
          5,
          (index) => {
                'term': _generateMixedText(8),
                'preferred_en': _generateMixedText(12),
                'notes': null,
              });

      return jsonEncode({
        'pages': translatedPages,
        'glossary_entries': glossaryEntries,
      });
    }

    // Fallback for prompts without a parseable JSON envelope.
    final pageCount = _extractPageCount(prompt);
    final glossaryEntries = List.generate(
        5,
        (index) => {
              'term': _generateMixedText(8),
              'preferred_en': _generateMixedText(12),
              'notes': null,
            });

    if (pageCount <= 1) {
      return jsonEncode({
        'content': _generateMixedText(40),
        'glossary_entries': glossaryEntries,
      });
    }

    final pages = <String, String>{
      for (int i = 0; i < pageCount; i++) 'p$i': _generateMixedText(40),
    };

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
