import 'dart:convert';
import 'dart:math';

class FakeAIGenerator {
  static final Random _random = Random();

  /// Generates a fake translation response based on the prompt type
  static Future<String> generateFakeTranslation(String prompt) async {
    await simulateDelay();

    if (prompt.contains('metadata')) {
      return _generateFakeMetadataJson();
    } else if (prompt.contains('chapter title')) {
      return _generateFakeChapterTitle();
    } else {
      return _generateFakeTranslationJson(prompt);
    }
  }

  /// Generates text with English words only
  static String _generateMixedText(int length) {
    final englishWords = [
      'the', 'and', 'is', 'in', 'to', 'of', 'a', 'that', 'it', 'with',
      'as', 'for', 'was', 'on', 'are', 'be', 'this', 'have', 'or', 'by',
      'one', 'not', 'from', 'at', 'they', 'but', 'had', 'you', 'what', 'all',
      'will', 'there', 'their', 'can', 'her', 'would', 'make', 'like', 'him', 'into',
      'time', 'has', 'look', 'two', 'more', 'write', 'go', 'see', 'number', 'no',
      'way', 'could', 'people', 'my', 'than', 'first', 'water', 'been', 'call', 'who',
      'oil', 'its', 'now', 'find', 'long', 'down', 'day', 'did', 'get', 'come',
      'made', 'may', 'part', 'over', 'new', 'sound', 'take', 'only', 'little', 'work',
      'know', 'place', 'year', 'live', 'back', 'give', 'most', 'very', 'after', 'thing',
      'our', 'just', 'name', 'good', 'sentence', 'man', 'think', 'say', 'great', 'where',
      'help', 'through', 'much', 'before', 'line', 'right', 'too', 'mean', 'old', 'any',
      'same', 'tell', 'boy', 'follow', 'came', 'want', 'show', 'also', 'around', 'form',
      'three', 'small', 'set', 'put', 'end', 'does', 'another', 'well', 'large', 'must',
      'big', 'even', 'such', 'because', 'turn', 'here', 'why', 'ask', 'went', 'men',
      'read', 'need', 'land', 'different', 'home', 'us', 'move', 'try', 'kind', 'hand',
      'picture', 'again', 'change', 'off', 'play', 'spell', 'air', 'away', 'animal', 'house',
      'point', 'page', 'letter', 'mother', 'answer', 'found', 'study', 'still', 'learn', 'should',
      'world', 'high', 'every', 'near', 'add', 'food', 'between', 'own', 'below', 'country',
      'plant', 'last', 'school', 'father', 'keep', 'tree', 'never', 'start', 'city', 'earth',
      'eye', 'light', 'thought', 'head', 'under', 'story', 'saw', 'left', 'don\'t', 'few',
      'while', 'along', 'might', 'close', 'something', 'seem', 'next', 'hard', 'open', 'example',
      'begin', 'life', 'always', 'those', 'both', 'paper', 'together', 'got', 'group', 'often',
      'run', 'important', 'until', 'children', 'side', 'feet', 'car', 'mile', 'night', 'walk',
      'white', 'sea', 'began', 'grow', 'took', 'river', 'four', 'carry', 'state', 'once',
      'book', 'hear', 'stop', 'without', 'second', 'later', 'miss', 'idea', 'enough', 'eat',
      'face', 'watch', 'far', 'really', 'almost', 'let', 'above', 'girl', 'sometimes', 'mountain',
      'cut', 'young', 'talk', 'soon', 'list', 'song', 'being', 'leave', 'family', 'body'
    ];

    final buffer = StringBuffer();

    for (int i = 0; i < length; i++) {
      buffer.write(englishWords[_random.nextInt(englishWords.length)]);
      if (i < length - 1) buffer.write(' ');
    }

    return buffer.toString().trim();
  }

  /// Generates text by replacing Japanese characters with random English letters
  static String _replaceJapaneseWithEnglish(String text) {
    final englishLetters = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    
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

  /// Parses the prompt to extract pages and their character counts per <p>
  static List<Map<String, dynamic>> _parsePagesFromPrompt(String prompt) {
    // Extract the JSON part from the prompt
    final jsonStart = prompt.indexOf('{');
    if (jsonStart == -1) return [];

    final jsonString = prompt.substring(jsonStart);
    try {
      final data = jsonDecode(jsonString);
      final pages = data['pages'] as List<dynamic>? ?? [];
      return pages.map((page) => page as Map<String, dynamic>).toList();
    } catch (e) {
      return [];
    }
  }

  /// Generates fake metadata JSON
  static String _generateFakeMetadataJson() {
    final title = _generateMixedText(100); // Approximate character count
    final author = _generateMixedText(75);

    return jsonEncode({
      'title': title,
      'author': author,
    });
  }

  /// Generates a fake chapter title
  static String _generateFakeChapterTitle() {
    return _generateMixedText(75);
  }

  /// Generates fake translation JSON response, replacing Japanese characters with English
  static String _generateFakeTranslationJson(String prompt) {
    final pagesData = _parsePagesFromPrompt(prompt);
    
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

      final glossaryEntries = List.generate(5, (index) => {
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

    final glossaryEntries = List.generate(5, (index) => {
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
    final pageMatch = RegExp(r'(\d+)\s*pages?').firstMatch(prompt.toLowerCase());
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