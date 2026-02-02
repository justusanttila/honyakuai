import 'dart:convert';
import 'package:json_repair_flutter/json_repair_flutter.dart';
import 'package:dio/dio.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../../services/glossary_matcher.dart';
import '../../../../services/app_logger.dart';

class TranslationChunk {
  final String id;
  final String japaneseText;
  String? englishText;
  Map<int, String>? footnotes;

  TranslationChunk({
    required this.id,
    required this.japaneseText,
  });
}

class TranslationResult {
  final String translatedHtml;
  final Map<int, String> footnotes;
  final String summary;
  final List<GlossaryEntry> glossaryEntries;
  final List<Map<String, String>> untranslatedSpans; // {span, context}

  const TranslationResult({
    required this.translatedHtml,
    required this.footnotes,
    required this.summary,
    this.glossaryEntries = const [],
    this.untranslatedSpans = const [],
  });
}

class TranslationEngine {
  // final AppLogger _logger;

  // TranslationEngine({AppLogger? logger}) : _logger = logger ?? AppLogger();

  /// Pre-scan chapter text to find relevant Japanese terms and return only matching glossary entries.
  /// Uses intelligent matching (aliases, name components) and keeps English-only suggestions.
  static List<GlossaryEntry> filterRelevantGlossary({
    required String japaneseText,
    required List<GlossaryEntry> fullGlossary,
  }) {
    if (fullGlossary.isEmpty) return [];

    final relevant = <GlossaryEntry>[];
    final englishOnlySuggestions = <GlossaryEntry>[];

    for (final entry in fullGlossary) {
      if (entry.term.isEmpty) {
        englishOnlySuggestions.add(entry);
      } else {
        final matches = GlossaryMatcher.findMatches(
          japaneseText: japaneseText,
          glossary: [entry],
          caseSensitive: true,
        );
        if (matches.isNotEmpty) {
          relevant.add(entry);
        }
      }
    }

    relevant.addAll(englishOnlySuggestions);
    return relevant;
  }

  /// Build system prompt for translation with glossary and context
  static String buildSystemPrompt({
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
  }) {
    final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
    final englishOnlySuggestions =
        glossary.where((g) => g.term.isEmpty).toList();

    final glossaryLines = regularEntries
        .map((g) =>
            '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
        .join('\n');

    final englishSuggestions = englishOnlySuggestions.isNotEmpty
        ? '\n\nSuggested English names (PRESERVE EXACTLY as-is): ${englishOnlySuggestions.map((g) => g.preferredEnglish).join(', ')}\n'
            'IMPORTANT: These English names should appear in the translation EXACTLY as specified above. Do not modify, shorten, or alter them. If you use a different English name form, that is an error.'
        : '';

    final priorSummariesText = priorChapterSummaries.isEmpty
        ? ''
        : 'Previous chapters:\n${priorChapterSummaries.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}';

    return '''You are a JP→EN translator for light novels. Preserve literal meaning and natural readability. Respond ONLY with valid JSON.

TRANSLATION RULES:
1. Honorifics: Preserve ONLY on personal names (e.g., "Wilbert-sama" stays "Wilbert-sama"). Translate titles/roles to English (e.g., "maou-sama" → "demon lord"). Honorifics go AFTER names.
2. Convert Japanese quotes: 「」 → "", 『』 → '', （） → ().
3. Use glossary exactly; add new terms to glossary_entries.
4. Maintain HTML structure and line breaks.

LIGHT NOVEL CONVENTIONS:
- System messages [Skill Activated] → keep brackets, translate.
- Inner thoughts → <em>italics</em>.
- Skills/techniques → Title Case.
- Status screens → preserve formatting.
- Onomatopoeia/sound effects: Translate to English (e.g., あん → 'ahn', ん → 'mm', ぴくん → 'twitch', つ → 'tsu'). Never leave untranslated.

HTML: Use <p>, <em>, <strong>, <sup>, <br>. No <ruby>. Preserve structure.

FOOTNOTES: For untranslatable terms, use <sup>n</sup> with numbered explanations.

GLOSSARY: Mandatory. Use exactly as provided. Add new entries if encountered.

$glossaryLines$englishSuggestions

CONTEXT:
$overallSummary

$priorSummariesText

TASK: Translate the provided XHTML content to English. Preserve chapter separators (double newlines) between chapters. Return ONLY valid JSON:

{
  "content": "translated XHTML content with \\n\\n between chapters",
  "glossary_entries": [
    {
      "term": "jp",
      "reading": "reading", 
      "preferred_en": "en",
      "pos": "part of speech",
      "notes": "optional"
    }
  ]
}
''';
  }

  /// Parse the translation response JSON, including new glossary entries
  static List<TranslationResult> parseResponse(
    String response, {
    List<GlossaryEntry> glossary = const [],
  }) {
    // Strip out <think></think> tags and their content from thinking models
    response = response.replaceAll(
        RegExp(r'<think>[\s\S]*?</think>', multiLine: true), '');

    try {
      final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
      if (jsonMatch == null) {
        throw Exception('No JSON found in response');
      }

      final jsonStr = jsonMatch.group(0)!;

      // Try direct JSON parsing first
      Map<String, dynamic> parsed;
      try {
        parsed = jsonDecode(jsonStr) as Map<String, dynamic>;
      } catch (e) {
        // If direct parsing fails, attempt JSON repair
        AppLogger()
            .d('DEBUG: Direct JSON parsing failed, attempting repair: $e');
        try {
          final repairedData = repairJson(jsonStr);
          if (repairedData is Map<String, dynamic>) {
            parsed = repairedData;
            AppLogger().d('DEBUG: JSON repair successful');
          } else {
            throw Exception(
                'JSON repair returned unexpected type: ${repairedData.runtimeType}');
          }
        } catch (repairError) {
          AppLogger().d('DEBUG: JSON repair also failed: $repairError');
          throw Exception('Failed to parse JSON even after repair attempt: $e');
        }
      }

      final content = parsed['content'] as String?;
      if (content == null) {
        throw Exception('No content field found in response');
      }

      // Process the translated content
      var processedHtml = _normalizeQuotes(content);
      
      final glossaryEntries = <GlossaryEntry>[];
      if (parsed['glossary_entries'] is List) {
        for (final entry in parsed['glossary_entries'] as List) {
          if (entry is Map) {
            final term = entry['term'] as String?;
            var preferredEn = entry['preferred_en'] as String?;
            var notes = entry['notes'] as String?;
            if (term != null && preferredEn != null) {
              // Handle case where AI embeds notes in preferred_en with parentheses
              final parenMatch =
                  RegExp(r'(.+)\s*\((.+)\)$').firstMatch(preferredEn);
              if (parenMatch != null) {
                preferredEn = parenMatch.group(1)!.trim();
                final extractedNotes = parenMatch.group(2)!.trim();
                notes = notes?.isNotEmpty == true
                    ? '$notes; $extractedNotes'
                    : extractedNotes;
              }

              glossaryEntries.add(GlossaryEntry(
                term: term,
                reading: entry['reading'] as String?,
                partOfSpeech: entry['pos'] as String?,
                preferredEnglish: preferredEn,
                notes: notes,
                priority: 50,
              ));
            }
          }
        }
      }

      if (glossary.isNotEmpty) {
        processedHtml = GlossaryMatcher.fixCapitalizationInTranslation(
            processedHtml, glossary);
      }

      final untranslatedSpans = <Map<String, String>>[];
      untranslatedSpans.addAll(findJapaneseSpans(processedHtml));

      // Return a single result with the translated content
      return [
        TranslationResult(
          translatedHtml: processedHtml,
          footnotes: const {},
          summary: '',
          glossaryEntries: glossaryEntries,
          untranslatedSpans: untranslatedSpans,
        )
      ];
    } catch (e) {
      // Fallback: return a single result with the raw response
      return [
        TranslationResult(
          translatedHtml: response,
          footnotes: const {},
          summary: response,
          glossaryEntries: const [],
          untranslatedSpans: const [],
        )
      ];
    }
  }

  static Future<Map<String, dynamic>> translateMetadata({
    required AIService aiService,
    required String originalTitle,
    required String originalAuthor,
    required List<String> chapterTitles,
  }) async {
    // Build the prompt with book metadata and all chapter titles
    final chapterTitlesText = chapterTitles.isNotEmpty 
        ? '\n\nChapter Titles:\n${chapterTitles.map((title) => 'Chapter: $title').join('\n')}'
        : '';

    final prompt = '''Translate the following Japanese book metadata and chapter titles to English.
Return ONLY a JSON object (no markdown, no code blocks) with exactly these fields:
{
  "title": "<translated title>",
  "author": "<translated author name>",
  "chapters": ["<translated chapter 1>", "<translated chapter 2>", ...]
}

Original Title: $originalTitle
Original Author: $originalAuthor$chapterTitlesText''';

    final response = await aiService.generateCompletion(
      messages: [
        {'role': 'user', 'content': prompt},
      ],
      maxTokens: 1000, // Increased for chapter titles
      temperature: 0.3,
    );

    final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
    if (jsonMatch == null) {
      return {
        'title': originalTitle, 
        'author': originalAuthor,
        'chapters': chapterTitles, // Return originals if parsing fails
      };
    }

    try {
      // Try direct JSON parsing first
      Map<String, dynamic> parsed;
      try {
        parsed = jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
      } catch (e) {
        // If direct parsing fails, attempt JSON repair
        AppLogger().d(
            'DEBUG: Direct JSON parsing failed for metadata, attempting repair: $e');
        try {
          final repairedData = repairJson(jsonMatch.group(0)!);
          if (repairedData is Map<String, dynamic>) {
            parsed = repairedData;
            AppLogger().d('DEBUG: JSON repair successful for metadata');
          } else {
            throw Exception(
                'JSON repair returned unexpected type: ${repairedData.runtimeType}');
          }
        } catch (repairError) {
          AppLogger()
              .d('DEBUG: JSON repair also failed for metadata: $repairError');
          return {
            'title': originalTitle, 
            'author': originalAuthor,
            'chapters': chapterTitles,
          };
        }
      }

      // Extract chapters array, fallback to original titles if not provided
      final chapters = (parsed['chapters'] as List<dynamic>?)?.cast<String>() ?? chapterTitles;

      return {
        'title': (parsed['title'] as String?) ?? originalTitle,
        'author': (parsed['author'] as String?) ?? originalAuthor,
        'chapters': chapters,
      };
    } catch (_) {
      return {
        'title': originalTitle, 
        'author': originalAuthor,
        'chapters': chapterTitles,
      };
    }
  }

  static Future<String> translateChapterTitle({
    required AIService aiService,
    required String originalTitle,
    CancelToken? cancelToken,
  }) async {
    final prompt = '''Translate this Japanese chapter title to English.
Return ONLY the translated title, no JSON, no extra text.

Chapter Title: $originalTitle''';

    try {
      final response = await aiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': prompt},
        ],
        maxTokens: 100,
        temperature: 0.3,
        cancelToken: cancelToken,
      );
      return response.trim();
    } catch (_) {
      return originalTitle;
    }
  }

  /// Replace Japanese-style quotes with English quotes in translated HTML
  static String _normalizeQuotes(String text) {
    return text
        .replaceAll('「', '“')
        .replaceAll('」', '”')
        .replaceAll('『', '‘')
        .replaceAll('』', '’');
  }

  /// Strip ruby markup from HTML content before translation
  static String stripRubyMarkup(String html) {
    // Remove ruby tags and their contents, keeping only the base text
    // Matches <ruby>base<rt>reading</rt></ruby> and similar patterns
    final rubyPattern =
        RegExp(r'<ruby[^>]*>(.*?)</ruby>', caseSensitive: false);
    return html.replaceAllMapped(rubyPattern, (match) {
      final content = match.group(1)!;
      // Remove <rt> and <rp> tags and their contents, keeping only the base text
      final cleanContent = content
          .replaceAll(RegExp(r'<rt[^>]*>.*?</rt>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<rp[^>]*>.*?</rp>', caseSensitive: false), '');
      return cleanContent.trim();
    });
  }

  /// Enforce honorific preservation by replacing common English translations back to Japanese honorifics
  /// This is a safety net when AI doesn't follow the instruction to preserve honorifics
  static String enforceHonorifics(String translatedText) {
    // Common honorific translations that should be reverted
    final honorificReplacements = {
      // Case variations first (to avoid conflicts)
      'Lord': 'Sama',
      'Lady': 'Sama',
      'Master': 'Sama',
      'Mistress': 'Sama',
      'Sir': 'Sama',
      'Madam': 'Sama',
      'Miss': 'San',
      'Mr': 'San',
      'Mrs': 'San',
      'Ms': 'San',
      'Young Master': 'Sama',
      'Young Lady': 'Sama',
      'Young Miss': 'Sama',
      'Teacher': 'Sensei',
      'Doctor': 'Sensei',
      'Professor': 'Sensei',

      // Direct translations
      'lord': 'sama',
      'lady': 'sama',
      'master': 'sama',
      'mistress': 'sama',
      'sir': 'sama',
      'madam': 'sama',
      'miss': 'san',
      'mr': 'san',
      'mrs': 'san',
      'ms': 'san',
      'young master': 'sama',
      'young lady': 'sama',
      'young miss': 'sama',

      // Other common honorific translations
      'teacher': 'sensei',
      'doctor': 'sensei',
      'professor': 'sensei',
      'big brother': 'onii-san',
      'big sister': 'onee-san',
      'little brother': 'otouto',
      'little sister': 'imouto',
      'grandfather': 'ojii-san',
      'grandmother': 'obaa-san',
      'father': 'otou-san',
      'mother': 'oka-san',
      'aunt': 'oba-san',
      'uncle': 'oji-san',
    };

    var result = translatedText;

    // Apply replacements, but be careful not to replace legitimate English words
    // Only replace when followed by punctuation, space, or end of string to avoid false positives
    for (final entry in honorificReplacements.entries) {
      final english = entry.key;

      // Use word boundaries to avoid replacing parts of other words
      final pattern =
          RegExp(r'\b' + RegExp.escape(english) + r'\b', caseSensitive: false);
      result = result.replaceAllMapped(pattern, (match) {
        final matchText = match.group(0)!;
        final japanese = honorificReplacements[english]!;
        final start = match.start;

        // Check context first
        bool inNameContext = false;

        if (start > 0 && result[start - 1] == ' ') {
          // Look for a capital letter in the preceding word
          final beforeSpace = result.substring(0, start - 1);
          final lastSpace = beforeSpace.lastIndexOf(' ');
          final precedingWord = lastSpace >= 0
              ? beforeSpace.substring(lastSpace + 1)
              : beforeSpace;

          // If the preceding word starts with a capital letter, likely a name
          if (precedingWord.isNotEmpty &&
              precedingWord[0].toUpperCase() == precedingWord[0]) {
            inNameContext = true;
          }
        }

        // Replace if in name context, or if title case (but not in generic contexts)
        if (inNameContext) {
          return matchText[0].toUpperCase() == matchText[0]
              ? japanese[0].toUpperCase() + japanese.substring(1)
              : japanese;
        } else if (matchText[0].toUpperCase() == matchText[0]) {
          // Title case but not in obvious name context - be more conservative
          // Only replace if it doesn't look like a generic title (preceded by article)
          if (start > 0) {
            final beforeText = result.substring(0, start).trim();
            final words = beforeText.split(' ');
            if (words.isNotEmpty) {
              final lastWord = words.last.toLowerCase();
              if (['the', 'a', 'an'].contains(lastWord)) {
                // Preceded by article - likely not an honorific
                return matchText;
              }
            }
          }
          return japanese[0].toUpperCase() + japanese.substring(1);
        }

        return matchText;
      });
    }

    return result;
  }

  /// Find Japanese spans and include a small context for logging/re-translation
  static List<Map<String, String>> findJapaneseSpans(String text,
      {int context = 25}) {
    final jp = RegExp(
        r'[\u3000-\u303f\u3040-\u30ff\uff66-\uff9f\u3400-\u4dbf\u4e00-\u9fff]+');
    final results = <Map<String, String>>[];
    for (final match in jp.allMatches(text)) {
      final start = (match.start - context) < 0 ? 0 : match.start - context;
      final end = (match.end + context) > text.length
          ? text.length
          : match.end + context;
      final ctx = text.substring(start, end);
      results.add({
        'span': match.group(0) ?? '',
        'context': ctx,
      });
    }
    return results;
  }

  /// Group small content pages together to reduce API calls
  /// Returns list of page ID batches, where each batch should be translated together
  static List<List<String>> batchSmallPages(
    List<String> pageIds,
    Map<String, int> pageSizes, {
    int maxBatchSize = 50000, // ~50KB per batch
  }) {
    final batches = <List<String>>[];
    var currentBatch = <String>[];
    var currentSize = 0;

    for (final id in pageIds) {
      final size = pageSizes[id] ?? 0;

      // If single page is too large, send alone
      if (size > maxBatchSize) {
        if (currentBatch.isNotEmpty) {
          batches.add(currentBatch);
          currentBatch = [];
          currentSize = 0;
        }
        batches.add([id]);
        continue;
      }

      // If adding this page would exceed limit, start new batch
      if (currentSize + size > maxBatchSize && currentBatch.isNotEmpty) {
        batches.add(currentBatch);
        currentBatch = [];
        currentSize = 0;
      }

      currentBatch.add(id);
      currentSize += size;
    }

    if (currentBatch.isNotEmpty) {
      batches.add(currentBatch);
    }

    return batches;
  }

  /// Translate a batch of chapters
  static Future<String> translateChapters({
    required AIService aiService,
    required String originalText,
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    final systemPrompt = TranslationEngine.buildSystemPrompt(
      glossary: glossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
    );

    // Strip ruby markup from HTML content before translation
    final cleanContent = stripRubyMarkup(originalText);

    final userPrompt =
        'Translate the following content to English. Return ONLY valid JSON:\n\n${jsonEncode({
          'content': cleanContent
        })}';

    final stream = aiService.generateCompletionStream(
      messages: [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      maxTokens: 8000, // Adjust based on content size
      temperature: 0.3,
      cancelToken: cancelToken,
    );

    final buffer = StringBuffer();
    await for (final chunk in stream) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        );
      }
      buffer.write(chunk);
    }

    final completeResponse = buffer.toString();
    AppLogger().d('COMPLETE AI RESPONSE: $completeResponse');

    return completeResponse;
  }
}
