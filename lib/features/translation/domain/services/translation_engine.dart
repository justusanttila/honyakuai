import 'dart:convert';
import 'package:json_repair_flutter/json_repair_flutter.dart';
import 'package:dio/dio.dart';
import 'package:tiktoken/tiktoken.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../../services/glossary_matcher.dart';
import '../../../../services/app_logger.dart';
import '../../data/models/paragraph_extractor.dart';
import '../../data/models/paragraph_item.dart';
import 'constants.dart';
import 'markdown_converter.dart';
import 'html_processor.dart';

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
  final int inputTokens;
  final int outputTokens;

  const TranslationResult({
    required this.translatedHtml,
    required this.footnotes,
    required this.summary,
    this.glossaryEntries = const [],
    this.untranslatedSpans = const [],
    this.inputTokens = 0,
    this.outputTokens = 0,
  });
}

class MetadataTranslationResult {
  final Map<String, dynamic> translatedMetadata;
  final int inputTokens;
  final int outputTokens;

  const MetadataTranslationResult({
    required this.translatedMetadata,
    this.inputTokens = 0,
    this.outputTokens = 0,
  });
}

class TranslationEngine {
  // final AppLogger _logger;

  static final Map<String, Tiktoken> _tokenEncoderCache = {};

  // TranslationEngine({AppLogger? logger}) : _logger = logger ?? AppLogger();

  /// Pre-scan chapter text to find relevant Japanese terms and return only matching glossary entries.
  /// Uses intelligent matching (aliases, name components) and keeps English-only suggestions.
  static List<GlossaryEntry> filterRelevantGlossary({
    required String japaneseText,
    required List<GlossaryEntry> fullGlossary,
  }) {
    if (fullGlossary.isEmpty) return [];

    final relevantByTerm = <String, GlossaryEntry>{};
    final englishOnlySuggestions = <GlossaryEntry>[];

    for (final entry in fullGlossary) {
      if (entry.term.isEmpty) {
        englishOnlySuggestions.add(entry);
        continue;
      }

      // Exact-in-batch matching only:
      // - include glossary term only when that full term appears in the current batch
      // - do NOT use partial/name-component/alias fuzzy matching here
      if (japaneseText.contains(entry.term)) {
        final existing = relevantByTerm[entry.term];
        if (existing == null || entry.priority > existing.priority) {
          relevantByTerm[entry.term] = entry;
        }
      }
    }

    final relevant = relevantByTerm.values.toList()
      ..sort((a, b) => b.priority.compareTo(a.priority));

    relevant.addAll(englishOnlySuggestions);
    return relevant;
  }

  /// Build system prompt for translation with glossary and context
  static String buildSystemPrompt({
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    List<String> chapterTitles = const [],
  }) {
    final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
    final englishOnlySuggestions =
        glossary.where((g) => g.term.isEmpty).toList();

    final glossaryLines = regularEntries
        .map((g) =>
            '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
        .join('\n');

    final englishSuggestions = englishOnlySuggestions.isNotEmpty
        ? englishSuggestionsTemplate.replaceFirst('\$englishOnlySuggestions', englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '))
        : '';

    final chapterTitlesSection = chapterTitles.isNotEmpty
        ? chapterTitlesSectionTemplate.replaceFirst(
            '\$titles', chapterTitles.map((t) => '- $t').join('\n'))
        : '';

    final priorSummariesText = priorChapterSummaries.isEmpty
        ? ''
        : priorSummariesTemplate.replaceFirst('\$summaries', priorChapterSummaries.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n'));

    return translationSystemPromptTemplate
        .replaceFirst('\$glossaryLines', glossaryLines)
        .replaceFirst('\$englishSuggestions', englishSuggestions)
        .replaceFirst('\$chapterTitlesSection', chapterTitlesSection)
        .replaceFirst('\$overallSummary', overallSummary)
        .replaceFirst('\$priorSummariesText', priorSummariesText);
  }

  /// Parse the translation response JSON, including new glossary entries
  static List<TranslationResult> parseResponse(
    String response, {
    List<GlossaryEntry> glossary = const [],
  }) {
    // Strip out <think></think> tags and their content from thinking models
    response = response.replaceAll(
        RegExp(thinkTagPattern, multiLine: true), '');

    // Pre-repair: fix a streaming artifact seen with some LLMs where the
    // opening `"\` of the `"content":"\n` value is dropped during SSE,
    // leaving `"content":n<...`.  Restore the missing opening quote + \n.
    response = response.replaceFirst(
      RegExp(r'"content"\s*:\s*n(?=<)'),
      '"content": "\\n',
    );

    try {
      final parsed = _extractBestResponseObject(response);
      if (parsed == null) {
        throw Exception('No valid JSON object with content found in response');
      }

      var content = parsed['content'] as String?;
      if (content == null) {
        throw Exception('No content field found in response');
      }

      content = _normalizeEscapedNewlines(content);

      // Normalize broken PAGE_SEPARATOR markers: if the AI dropped the `<!--`
      // prefix (emitting `PAGE_SEPARATOR -->` instead of `<!-- PAGE_SEPARATOR -->`),
      // restore the canonical form so the split regex matches reliably.
      content = content.replaceAll(
        RegExp(r'(?:<!--\s*)?PAGE_SEPARATOR\s*-->'),
        '<!-- PAGE_SEPARATOR -->',
      );

      // Remove stray JSON artifacts that may leak from malformed streaming responses
      // or JSON repair attempts. These patterns should never appear in valid XHTML:
      // - },{ (JSON object/array separator artifact)
      // - }{ (broken JSON closing/opening)
      content = content.replaceAll(RegExp(r'}[\s\n]*,[\s\n]*\{'), '');
      content = content.replaceAll(RegExp(r'}[\s\n]*\{'), '');

      // Summary behavior is disabled.
      const batchSummary = '';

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
                  RegExp(notesExtractPattern).firstMatch(preferredEn);
              if (parenMatch != null) {
                preferredEn = parenMatch.group(1)!.trim();
                final extractedNotes = parenMatch.group(2)!.trim();
                notes = notes?.isNotEmpty == true
                    ? '$notes; $extractedNotes'
                    : extractedNotes;
              }

              glossaryEntries.add(GlossaryEntry(
                term: term,
                preferredEnglish: preferredEn,
                notes: notes,
                priority: defaultGlossaryPriority,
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
          summary: batchSummary,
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
          summary: '',
          glossaryEntries: const [],
          untranslatedSpans: const [],
        )
      ];
    }
  }

  /// Extract the best JSON object from an LLM response.
  ///
  /// Some models return multiple JSON snippets (for example, a draft object
  /// followed by a corrected one). Greedy regex extraction can merge those
  /// snippets into a single malformed object and produce duplicated content
  /// after repair. This parser scans for balanced top-level JSON objects and
  /// selects the last parseable object that contains a `content` field.
  static Map<String, dynamic>? _extractBestResponseObject(String response) {
    final candidates = _extractTopLevelJsonObjects(response);

    // Prefer the most recent valid object that includes `content`.
    for (final candidate in candidates.reversed) {
      final parsed = _decodeJsonObject(candidate);
      if (parsed != null && parsed['content'] is String) {
        return parsed;
      }
    }

    // Fallback: accept the most recent parseable JSON object.
    for (final candidate in candidates.reversed) {
      final parsed = _decodeJsonObject(candidate);
      if (parsed != null) return parsed;
    }

    return null;
  }

  /// Decode a JSON object string, optionally repairing malformed JSON.
  static Map<String, dynamic>? _decodeJsonObject(String jsonStr) {
    try {
      return jsonDecode(jsonStr) as Map<String, dynamic>;
    } catch (e) {
      AppLogger().d('DEBUG: Direct JSON parsing failed, attempting repair: $e');
      try {
        final repairedData = repairJson(jsonStr);
        if (repairedData is Map<String, dynamic>) {
          AppLogger().d('DEBUG: JSON repair successful');
          return repairedData;
        }
        if (repairedData is List<dynamic> &&
            repairedData.isNotEmpty &&
            repairedData.first is Map<String, dynamic>) {
          AppLogger().d('DEBUG: JSON repair returned list, using first element');
          return repairedData.first as Map<String, dynamic>;
        }
        AppLogger().d(
            'DEBUG: JSON repair returned unexpected type: ${repairedData.runtimeType}');
      } catch (repairError) {
        AppLogger().d('DEBUG: JSON repair also failed: $repairError');
      }
      return null;
    }
  }

  /// Return every balanced top-level `{...}` JSON object candidate in [text].
  static List<String> _extractTopLevelJsonObjects(String text) {
    final objects = <String>[];
    int depth = 0;
    int start = -1;
    bool inString = false;
    bool escaped = false;

    for (int i = 0; i < text.length; i++) {
      final ch = text[i];

      if (inString) {
        if (escaped) {
          escaped = false;
          continue;
        }
        if (ch == r'\\') {
          escaped = true;
          continue;
        }
        if (ch == '"') {
          inString = false;
        }
        continue;
      }

      if (ch == '"') {
        inString = true;
        continue;
      }

      if (ch == '{') {
        if (depth == 0) start = i;
        depth++;
        continue;
      }

      if (ch == '}') {
        if (depth == 0) continue;
        depth--;
        if (depth == 0 && start >= 0) {
          objects.add(text.substring(start, i + 1));
          start = -1;
        }
      }
    }

    return objects;
  }

  static Future<MetadataTranslationResult> translateMetadata({
    required AIService aiService,
    required String originalTitle,
    required String originalAuthor,
    required List<String> chapterTitles,
    double temperature = translationTemperature,
  }) async {
    final cleanedChapterTitles = chapterTitles
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .where((t) => !RegExp(r'^\d{1,2}$').hasMatch(t))
      .toList();

    // Build the prompt with book metadata and all chapter titles
    final chapterTitlesText = cleanedChapterTitles.isNotEmpty
      ? chapterTitlesTextTemplate.replaceFirst(
        '\$chapterTitles',
        cleanedChapterTitles.map((title) => 'Chapter: $title').join('\n'),
        )
        : '';

    final prompt = metadataTranslationPromptTemplate
        .replaceFirst('\$originalTitle', originalTitle)
        .replaceFirst('\$originalAuthor', originalAuthor)
        .replaceFirst('\$chapterTitlesText', chapterTitlesText);

    final inputTokenCount = _countTokens(prompt, model: aiService.model);

    var outputTokenCount = 0;
    String response;

    try {
      response = await aiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': prompt},
        ],
        maxTokens: metadataMaxTokens, // Increased for chapter titles
        temperature: temperature,
      );
      outputTokenCount = _countTokens(response, model: aiService.model);
    } catch (_) {
      return MetadataTranslationResult(
        translatedMetadata: {
          'title': originalTitle,
          'author': originalAuthor,
          'chapters': cleanedChapterTitles,
        },
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
    }

    final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
    if (jsonMatch == null) {
      return MetadataTranslationResult(
        translatedMetadata: {
          'title': originalTitle,
          'author': originalAuthor,
          'chapters': cleanedChapterTitles, // Return originals if parsing fails
        },
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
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
          return MetadataTranslationResult(
            translatedMetadata: {
              'title': originalTitle,
              'author': originalAuthor,
              'chapters': cleanedChapterTitles,
            },
            inputTokens: inputTokenCount,
            outputTokens: outputTokenCount,
          );
        }
      }

      // Extract chapters array, fallback to original titles if not provided,
      // and keep length aligned to the input title list.
      final parsedChaptersRaw = parsed['chapters'] as List<dynamic>?;
      final parsedChapters = parsedChaptersRaw
              ?.map((e) => e.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList() ??
          <String>[];

      final chapters = List<String>.generate(
        cleanedChapterTitles.length,
        (i) => i < parsedChapters.length
            ? parsedChapters[i]
            : cleanedChapterTitles[i],
      );

      return MetadataTranslationResult(
        translatedMetadata: {
          'title': (parsed['title'] as String?) ?? originalTitle,
          'author': (parsed['author'] as String?) ?? originalAuthor,
          'chapters': chapters,
        },
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
    } catch (_) {
      return MetadataTranslationResult(
        translatedMetadata: {
          'title': originalTitle,
          'author': originalAuthor,
          'chapters': cleanedChapterTitles,
        },
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
    }
  }

  static Future<String> translateChapterTitle({
    required AIService aiService,
    required String originalTitle,
    CancelToken? cancelToken,
    double temperature = translationTemperature,
  }) async {
    final prompt = chapterTitleTranslationPrompt.replaceFirst('\$originalTitle', originalTitle);

    try {
      final response = await aiService.generateCompletion(
        messages: [
          {'role': 'user', 'content': prompt},
        ],
        maxTokens: chapterTitleMaxTokens,
        temperature: temperature,
        cancelToken: cancelToken,
      );
      return response.trim();
    } catch (_) {
      return originalTitle;
    }
  }

  /// Replace Japanese-style quotes with English quotes in translated HTML
  static String _normalizeQuotes(String text) {
    // Treat corner-bracket emphasis as literal angle-bracket text.
    // Use entities so XHTML/XML parsers do not treat them as tag names.
    var result = _convertCornerBracketsToAngleBracketEntities(text);
    for (final entry in quoteReplacements.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }

  static final RegExp _cornerBracketEmphasisRegex =
      RegExp(r'《\s*([^《》\n][^《》]*?)\s*》');

  /// Convert Japanese corner-bracket emphasis to literal `<...>` text.
  ///
  /// Emit `&lt;`/`&gt;` entities to preserve the characters as text in XHTML.
  static String _convertCornerBracketsToAngleBracketEntities(String text) {
    return text.replaceAllMapped(_cornerBracketEmphasisRegex, (match) {
      final inner = (match.group(1) ?? '').trim();
      if (inner.isEmpty) {
        return match.group(0) ?? '';
      }
      return '&lt;$inner&gt;';
    });
  }

  /// Strip ruby markup from HTML content before translation
  static String stripRubyMarkup(String html) {
    // Remove ruby tags and their contents, keeping only the base text
    // Matches <ruby>base<rt>reading</rt></ruby> and similar patterns
    final rubyPattern =
        RegExp(rubyTagPattern, caseSensitive: false);
    return html.replaceAllMapped(rubyPattern, (match) {
      final content = match.group(1)!;
      // Remove <rt> and <rp> tags and their contents, keeping only the base text
      final cleanContent = content
          .replaceAll(RegExp(rtTagPattern, caseSensitive: false), '')
          .replaceAll(RegExp(rpTagPattern, caseSensitive: false), '');
      return cleanContent.trim();
    });
  }

  /// Find Japanese spans and include a small context for logging/re-translation
  static List<Map<String, String>> findJapaneseSpans(String text,
      {int context = japaneseSpanContext}) {
    final jp = RegExp(japaneseRegexPattern);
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

  // ---------------------------------------------------------------------------
  // Grok structured-output (function-calling) path
  // ---------------------------------------------------------------------------

  /// Build the system prompt for the Grok function-calling translation flow.
  static String buildGrokSystemPrompt({
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    List<String> chapterTitles = const [],
  }) {
    final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
    final englishOnlySuggestions =
        glossary.where((g) => g.term.isEmpty).toList();

    final glossaryLines = regularEntries
        .map((g) =>
            '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
        .join('\n');

    final englishSuggestions = englishOnlySuggestions.isNotEmpty
        ? englishSuggestionsTemplate.replaceFirst('\$englishOnlySuggestions',
            englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '))
        : '';

    final chapterTitlesSection = chapterTitles.isNotEmpty
        ? chapterTitlesSectionTemplate.replaceFirst(
            '\$titles', chapterTitles.map((t) => '- $t').join('\n'))
        : '';

    final priorSummariesText = priorChapterSummaries.isEmpty
        ? ''
        : priorSummariesTemplate.replaceFirst('\$summaries',
            priorChapterSummaries
                .asMap()
                .entries
                .map((e) => '${e.key + 1}. ${e.value}')
                .join('\n'));

    return grokStructuredSystemPrompt
        .replaceFirst('\$glossaryLines', glossaryLines)
        .replaceFirst('\$englishSuggestions', englishSuggestions)
        .replaceFirst('\$chapterTitlesSection', chapterTitlesSection)
        .replaceFirst('\$overallSummary', overallSummary)
        .replaceFirst('\$priorSummariesText', priorSummariesText);
  }

  /// Translate a batch of HTML chapters using Grok function calling.
  ///
  /// Steps:
  ///  1. Strip ruby markup from each chapter's HTML.
  ///  2. Extract `<p>` paragraphs into a flat list, skipping image-only `<p>`s.
  ///  3. Call the Grok tool-use API with the paragraph list.
  ///  4. Map the returned translations back to their source paragraph IDs.
  ///  5. Inject translated text into each chapter's original HTML structure.
  ///  6. Re-join chapters with PAGE_SEPARATOR (for backwards-compatible storage).
  ///
  /// Returns a [TranslationResult] whose [TranslationResult.translatedHtml]
  /// contains the chapters joined by [batchPageSeparator], identical to what
  /// [translateChapters] produces — so the rest of the pipeline is unchanged.
  static Future<TranslationResult> translateChaptersGrok({
    required AIService aiService,
    required List<String> chapterHtmlList,
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    // 1. Clean input HTML (strip ruby, CR)
    final cleanedHtmlList = chapterHtmlList
      .map((h) => _convertCornerBracketsToAngleBracketEntities(
            stripRubyMarkup(h.replaceAll('\r', '')),
          ))
        .toList();

    // 2. Extract paragraphs from all chapters.
    //    Each chapter gets its own paragraph-ID namespace so we can inject
    //    translations back after the API call.
    //    We prefix chapter index to paragraph ids: "c0_p0", "c1_p0", etc.
    final allParagraphs = <ParagraphItem>[];
    for (int ci = 0; ci < cleanedHtmlList.length; ci++) {
      final chapterParagraphs = ParagraphExtractor.extract(cleanedHtmlList[ci]);
      for (final p in chapterParagraphs) {
        allParagraphs
            .add(ParagraphItem(id: 'c${ci}_${p.id}', text: p.text));
      }
    }

    if (allParagraphs.isEmpty) {
      // Nothing to translate (e.g. image-only chapter)
      return TranslationResult(
        translatedHtml: chapterHtmlList.join(batchPageSeparator),
        footnotes: const {},
        summary: '',
        glossaryEntries: const [],
        untranslatedSpans: const [],
      );
    }

    // 3. Filter glossary to only entries present in this batch
    final batchJapaneseText = allParagraphs
        .map((p) => p.text)
        .join(' ');
    final relevantGlossary = filterRelevantGlossary(
      japaneseText: batchJapaneseText,
      fullGlossary: glossary,
    );

    // 4. Build system prompt and user message
    final systemPrompt = buildGrokSystemPrompt(
      glossary: relevantGlossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
      chapterTitles: chapterTitles,
    );

    final inputPayload = allParagraphs.map((p) => p.toJson()).toList(growable: false);

    final userMessage =
      'Translate the following paragraphs from Japanese to English. '
      'Rules: keep a strict one-to-one mapping; never merge/split paragraphs; '
      'never renumber ids; preserve the same output order as input; '
      'each output item must contain only the translation of its matching input paragraph. '
      'Return all ids in your response.\n\n'
      '${jsonEncode(inputPayload)}';

    // 5. Call Grok with function calling
    final toolArgs = await aiService.generateWithToolCall(
      messages: [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userMessage},
      ],
      toolDefinition: grokTranslationToolDefinition,
      toolName: grokTranslationToolName,
      maxTokens: translationMaxTokens,
      temperature: temperature,
      cancelToken: cancelToken,
    );

    // 6. Parse tool arguments
    final rawTranslations = toolArgs['translations'] as List? ?? [];
    const batchSummary = '';

    // Build id→text map
    final translationMap = <String, String>{};
    for (final item in rawTranslations) {
      if (item is Map) {
        final id = item['id'] as String?;
        final text = item['text'] as String?;
        if (id != null && text != null) {
          translationMap[id] = _normalizeQuotes(text);
        }
      }
    }

    // Missing paragraph IDs are left untouched during injection, which keeps
    // the original paragraph content for those ids instead of fabricating or
    // reassigning translations across paragraph boundaries.
    final expectedIds = allParagraphs.map((p) => p.id).toList(growable: false);
    final expectedIdSet = expectedIds.toSet();

    final unexpectedIds =
        translationMap.keys.where((id) => !expectedIdSet.contains(id)).toList();
    if (unexpectedIds.isNotEmpty) {
      AppLogger().w(
          'Grok returned ${unexpectedIds.length} unexpected paragraph ids. '
          'Examples: ${unexpectedIds.take(5).join(', ')}');
    }

    final missingIds =
      expectedIds.where((id) => !translationMap.containsKey(id)).toList();
    if (missingIds.isNotEmpty) {
      AppLogger().w(
          'Grok returned incomplete paragraph ids '
          '(${translationMap.length}/${expectedIds.length}). '
          'Removing ${missingIds.length} paragraphs with no translation.');
    }

    // Parse glossary entries
    final glossaryEntries = <GlossaryEntry>[];
    final rawGlossary = toolArgs['glossary_entries'] as List? ?? [];
    for (final entry in rawGlossary) {
      if (entry is Map) {
        final term = entry['term'] as String?;
        var preferredEn = entry['preferred_en'] as String?;
        var notes = entry['notes'] as String?;
        if (term != null && preferredEn != null) {
          final parenMatch =
              RegExp(notesExtractPattern).firstMatch(preferredEn);
          if (parenMatch != null) {
            preferredEn = parenMatch.group(1)!.trim();
            final extractedNotes = parenMatch.group(2)!.trim();
            notes = notes?.isNotEmpty == true
                ? '$notes; $extractedNotes'
                : extractedNotes;
          }
          glossaryEntries.add(GlossaryEntry(
            term: term,
            preferredEnglish: preferredEn,
            notes: notes,
            priority: defaultGlossaryPriority,
          ));
        }
      }
    }

    // 6. Per-chapter injection: translate the paragraph IDs back to per-chapter
    //    namespaces and inject into the original HTML.
    final translatedChapters = <String>[];
    for (int ci = 0; ci < cleanedHtmlList.length; ci++) {
      // Build a per-chapter translation map by stripping the "c{ci}_" prefix
      final prefix = 'c${ci}_';
      final chapterTranslations = <String, String>{};
      for (final entry in translationMap.entries) {
        if (entry.key.startsWith(prefix)) {
          final localId = entry.key.substring(prefix.length);
          chapterTranslations[localId] = entry.value;
        }
      }

      final translatedHtml =
          ParagraphExtractor.inject(cleanedHtmlList[ci], chapterTranslations);
      translatedChapters.add(translatedHtml);
    }

    final combinedHtml = translatedChapters.length == 1
        ? translatedChapters.first
        : translatedChapters.join(batchPageSeparator);

    // Post-process
    var processedHtml = combinedHtml;
    if (glossary.isNotEmpty) {
      processedHtml =
          GlossaryMatcher.fixCapitalizationInTranslation(processedHtml, glossary);
    }

    final untranslatedSpans = findJapaneseSpans(processedHtml);

    return TranslationResult(
      translatedHtml: processedHtml,
      footnotes: const {},
      summary: batchSummary,
      glossaryEntries: glossaryEntries,
      untranslatedSpans: untranslatedSpans,
    );
  }

  /// Group small content pages together to reduce API calls
  /// Returns list of page ID batches, where each batch should be translated together
  static List<List<String>> batchSmallPages(
    List<String> pageIds,
    Map<String, int> pageSizes, {
    int maxBatchSize = maxBatchSize, // ~50KB per batch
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
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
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
      chapterTitles: chapterTitles,
    );

    // Strip ruby markup from HTML content before translation.
    // Also strip \r (carriage return) characters — raw CR in JSON strings can
    // corrupt the AI's streaming output (e.g. "align-centern" artifacts).
    final cleanContent = _convertCornerBracketsToAngleBracketEntities(
      stripRubyMarkup(originalText.replaceAll('\r', '')),
    );

    final userPrompt =
        'Translate the following content to English. Return ONLY valid JSON:\n\n${jsonEncode({
          'content': cleanContent
        })}';

    final stream = aiService.generateCompletionStream(
      messages: [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      maxTokens: translationMaxTokens, // Adjust based on content size
      temperature: temperature,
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

  // ─────────────────────────────────────────────────────────────────────────
  // Markdown translation path
  // ─────────────────────────────────────────────────────────────────────────

  /// Build the system prompt for the Markdown translation path.
  static String buildMarkdownSystemPrompt({
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    required bool isMultiPage,
    List<String> chapterTitles = const [],
  }) {
    final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
    final englishOnlySuggestions =
        glossary.where((g) => g.term.isEmpty).toList();

    final glossaryLines = regularEntries
        .map((g) =>
            '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
        .join('\n');

    final englishSuggestions = englishOnlySuggestions.isNotEmpty
        ? englishSuggestionsTemplate.replaceFirst('\$englishOnlySuggestions',
            englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '))
        : '';

    final chapterTitlesSection = chapterTitles.isNotEmpty
        ? chapterTitlesSectionTemplate.replaceFirst(
            '\$titles', chapterTitles.map((t) => '- $t').join('\n'))
        : '';

    final priorSummariesText = priorChapterSummaries.isEmpty
        ? ''
        : priorSummariesTemplate.replaceFirst(
            '\$summaries',
            priorChapterSummaries.asMap().entries
                .map((e) => '${e.key + 1}. ${e.value}')
                .join('\n'));

    final pageModeInstructions = isMultiPage
      ? markdownMultiPageInstructions
      : markdownSinglePageInstructions;

    return markdownTranslationSystemPromptTemplate
        .replaceFirst('\$glossaryLines', glossaryLines)
        .replaceFirst('\$englishSuggestions', englishSuggestions)
        .replaceFirst('\$chapterTitlesSection', chapterTitlesSection)
        .replaceFirst('\$overallSummary', overallSummary)
      .replaceFirst('\$priorSummariesText', priorSummariesText)
      .replaceFirst('\$pageModeInstructions', pageModeInstructions);
  }

  /// Translate a batch of chapters using the Markdown path.
  ///
  /// Each HTML string in [chapterHtmlList] is converted to Markdown before
  /// being sent to the model.  A single-page batch is sent as
  /// `{"content": "..."}` and a multi-page batch as `{"pages": {"p0": "...",
  /// "p1": "..."}}`.  The model responds with the same envelope, which is
  /// parsed by [parseMarkdownResponse] and converted back to XHTML.
  static Future<TranslationResult> translateChaptersMarkdown({
    required AIService aiService,
    required List<String> chapterHtmlList,
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    // Convert each HTML page to Markdown (strip \r to avoid JSON corruption).
    final markdownPages = chapterHtmlList
      .map((html) => MarkdownConverter.htmlToMarkdown(
            _convertCornerBracketsToAngleBracketEntities(html.replaceAll('\r', '')),
          ))
        .toList();

    // Preserve image-only / non-text pages exactly as-is by skipping AI
    // translation for those page slots.
    final preserveOriginalPage = List<bool>.filled(chapterHtmlList.length, false);
    for (int i = 0; i < chapterHtmlList.length; i++) {
      final originalHtml = chapterHtmlList[i];
      final md = i < markdownPages.length ? markdownPages[i] : '';
      if (HtmlProcessor.isImageOnlyContent(originalHtml) || md.trim().isEmpty) {
        preserveOriginalPage[i] = true;
      }
    }

    // Do not send empty pages to the model; they are restored from originals.
    final nonEmptyPages = <String, String>{};
    for (int i = 0; i < markdownPages.length; i++) {
      if (preserveOriginalPage[i]) continue;
      final md = markdownPages[i].trim();
      if (md.isNotEmpty) {
        nonEmptyPages['p$i'] = markdownPages[i];
      }
    }

    // Entire batch is empty (or image-only placeholders got stripped):
    // bypass the model to avoid writing empty output.
    if (nonEmptyPages.isEmpty) {
      final xhtmlPages = <String>[];
      for (int i = 0; i < chapterHtmlList.length; i++) {
        if (preserveOriginalPage[i]) {
          xhtmlPages.add(chapterHtmlList[i]);
        } else {
          final md = i < markdownPages.length ? markdownPages[i] : '';
          xhtmlPages.add(MarkdownConverter.markdownToXhtml(md));
        }
      }
      final combined = xhtmlPages.length <= 1
          ? (xhtmlPages.isEmpty ? '' : xhtmlPages.first)
          : xhtmlPages.join(batchPageSeparator);
      return TranslationResult(
        translatedHtml: combined,
        footnotes: const {},
        summary: '',
        glossaryEntries: const [],
        inputTokens: 0,
        outputTokens: 0,
      );
    }

    final batchJapaneseText = chapterHtmlList.join(' ');
    final relevantGlossary = filterRelevantGlossary(
      japaneseText: batchJapaneseText,
      fullGlossary: glossary,
    );

    final bool isMultiPage = markdownPages.length > 1;

    final systemPrompt = buildMarkdownSystemPrompt(
      glossary: relevantGlossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
      isMultiPage: isMultiPage,
      chapterTitles: chapterTitles,
    );

    // Single page → {"content": "..."}, multi-page → {"pages": {"p0": "...", ...}}.
    final String userContent;
    if (isMultiPage) {
      userContent = jsonEncode({'pages': nonEmptyPages});
    } else {
      userContent = jsonEncode({'content': nonEmptyPages['p0'] ?? ''});
    }

    final userPrompt =
        'Translate the following content from Japanese to English. Return ONLY valid JSON.\n\n$userContent';

    final stream = aiService.generateCompletionStream(
      messages: [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userPrompt},
      ],
      maxTokens: translationMaxTokens,
      temperature: temperature,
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
    final inputTokenCount =
      _countTokens(systemPrompt, model: aiService.model) +
        _countTokens(userPrompt, model: aiService.model);
    final outputTokenCount =
      _countTokens(completeResponse, model: aiService.model);
    AppLogger().d('COMPLETE AI MARKDOWN RESPONSE: $completeResponse');

    final parsed = parseMarkdownResponse(
      completeResponse,
      glossary: relevantGlossary,
      isMultiPage: isMultiPage,
      pageCount: markdownPages.length,
      originalMarkdownPages: markdownPages,
    );

    // Re-apply preserved pages (image-only/non-text) exactly from originals.
    if (chapterHtmlList.isEmpty) {
      return TranslationResult(
        translatedHtml: parsed.translatedHtml,
        footnotes: parsed.footnotes,
        summary: parsed.summary,
        glossaryEntries: parsed.glossaryEntries,
        untranslatedSpans: parsed.untranslatedSpans,
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
    }

    final translatedParts = batchPageSeparatorRegex.hasMatch(parsed.translatedHtml)
        ? parsed.translatedHtml.split(batchPageSeparatorRegex)
        : [parsed.translatedHtml];

    final normalizedParts = List<String>.filled(chapterHtmlList.length, '');
    for (int i = 0; i < normalizedParts.length; i++) {
      final part = i < translatedParts.length ? translatedParts[i] : '';
      normalizedParts[i] = preserveOriginalPage[i] ? chapterHtmlList[i] : part;
    }

    final combinedTranslated = normalizedParts.length == 1
        ? normalizedParts.first
        : normalizedParts.join(batchPageSeparator);

    return TranslationResult(
      translatedHtml: combinedTranslated,
      footnotes: parsed.footnotes,
      summary: parsed.summary,
      glossaryEntries: parsed.glossaryEntries,
      untranslatedSpans: parsed.untranslatedSpans,
      inputTokens: inputTokenCount,
      outputTokens: outputTokenCount,
    );
  }

  /// Parse the AI response from the Markdown translation path.
  ///
  /// Handles both single-page (`"content"` string) and multi-page (`"pages"`
  /// object) envelopes.  Each Markdown value is converted to XHTML by
  /// [MarkdownConverter.markdownToXhtml].  The resulting pages are joined with
  /// [batchPageSeparator] so the rest of the pipeline can split them back
  /// out exactly as before.
  static TranslationResult parseMarkdownResponse(
    String response, {
    List<GlossaryEntry> glossary = const [],
    bool isMultiPage = false,
    int pageCount = 1,
    List<String> originalMarkdownPages = const [],
  }) {
    // Strip <think>…</think> from reasoning models.
    response =
        response.replaceAll(RegExp(thinkTagPattern, multiLine: true), '');

    // Normalize a common model corruption: malformed JSON keys like
    // "content:" or "pages:" (colon accidentally captured inside key quotes).
    response = response.replaceAllMapped(
      RegExp(r'"([A-Za-z_][A-Za-z0-9_]*)\s*:"'),
      (m) => '"${m.group(1)}":',
    );

    // Some model streams emit over-escaped quote sequences (`\\"`) that
    // break JSON parsing or leak backslashes into translated text.
    response = _normalizeMalformedJsonEscapes(response);

    try {
      final parsed = _extractBestMarkdownResponseObject(response);
      if (parsed == null) {
        throw Exception('No valid JSON object found in markdown response');
      }

      const batchSummary = '';

      // Extract glossary entries (same schema as the classic path).
      final glossaryEntries = <GlossaryEntry>[];
      final rawGlossaryEntries = parsed['glossary_entries'];
      if (rawGlossaryEntries is List) {
        for (final entry in rawGlossaryEntries) {
          if (entry is Map) {
            final term = entry['term'] as String?;
            var preferredEn = entry['preferred_en'] as String?;
            var notes = entry['notes'] as String?;
            if (term != null && preferredEn != null) {
              final parenMatch =
                  RegExp(notesExtractPattern).firstMatch(preferredEn);
              if (parenMatch != null) {
                preferredEn = parenMatch.group(1)!.trim();
                final extractedNotes = parenMatch.group(2)!.trim();
                notes = notes?.isNotEmpty == true
                    ? '$notes; $extractedNotes'
                    : extractedNotes;
              }
              glossaryEntries.add(GlossaryEntry(
                term: term,
                preferredEnglish: preferredEn,
                notes: notes,
                priority: defaultGlossaryPriority,
              ));
            }
          }
        }
      } else if (rawGlossaryEntries == null ||
          (rawGlossaryEntries is String && rawGlossaryEntries.trim().isEmpty)) {
        // Accept absent/empty glossary payloads without error.
      } else {
        AppLogger().w(
          'Ignoring invalid glossary_entries payload type: '
          '${rawGlossaryEntries.runtimeType}',
        );
      }

      // Convert Markdown content back to XHTML.
      String combinedXhtml;

      final pagesField = _extractPagesLikeField(parsed);
      final contentField = _extractContentLikeField(parsed);

      if (pagesField != null) {
        // Multi-page response envelope.
        final pagesMap = pagesField;
        final xhtmlPages = <String>[];
        for (int i = 0; i < pageCount; i++) {
          final fromAi =
              _normalizeEscapedNewlines((pagesMap['p$i'] as String?) ?? '')
                  .trim();
          final fallback = i < originalMarkdownPages.length
              ? originalMarkdownPages[i]
              : '';
          var md = fromAi.isNotEmpty ? fromAi : fallback;
          md = _normalizeQuotes(md);
          md = _normalizeModelMarkdownArtifacts(md);
          md = HtmlProcessor.repairImagePlaceholders(md);
          xhtmlPages.add(MarkdownConverter.markdownToXhtml(md));
        }
        combinedXhtml = pageCount == 1
            ? xhtmlPages[0]
            : xhtmlPages.join(batchPageSeparator);
      } else if (contentField is String) {
        // Single-page envelope (or AI fell back to the classic format).
        var md = _normalizeEscapedNewlines(contentField);
        if (md.trim().isEmpty && originalMarkdownPages.isNotEmpty) {
          md = originalMarkdownPages.first;
        }
        md = _normalizeQuotes(md);
        md = _normalizeModelMarkdownArtifacts(md);
        md = HtmlProcessor.repairImagePlaceholders(md);
        if (isMultiPage && batchPageSeparatorRegex.hasMatch(md)) {
          // AI used PAGE_SEPARATOR instead of the pages JSON object.
          final parts = md.split(batchPageSeparatorRegex);
          combinedXhtml = parts
              .map((part) => MarkdownConverter.markdownToXhtml(
                    _normalizeModelMarkdownArtifacts(_normalizeQuotes(part)),
                  ))
              .join(batchPageSeparator);
        } else {
          combinedXhtml = MarkdownConverter.markdownToXhtml(md);
        }
      } else {
        throw Exception('No "content" or "pages" field in markdown response');
      }

      if (glossary.isNotEmpty) {
        combinedXhtml = GlossaryMatcher.fixCapitalizationInTranslation(
            combinedXhtml, glossary);
      }

      final untranslatedSpans = findJapaneseSpans(combinedXhtml);

      return TranslationResult(
        translatedHtml: combinedXhtml,
        footnotes: const {},
        summary: batchSummary,
        glossaryEntries: glossaryEntries,
        untranslatedSpans: untranslatedSpans,
      );
    } catch (e) {
      AppLogger().e('Failed to parse markdown response', error: e);
      return TranslationResult(
        translatedHtml: '',
        footnotes: const {},
        summary: '',
        glossaryEntries: const [],
        untranslatedSpans: const [],
      );
    }
  }

  /// Find the best JSON object in [response] that contains a `"content"`
  /// string or a `"pages"` object (the two envelopes used by the Markdown
  /// translation path).
  static Map<String, dynamic>? _extractBestMarkdownResponseObject(
      String response) {
    // Same malformed-key normalization used in parseMarkdownResponse.
    response = response.replaceAllMapped(
      RegExp(r'"([A-Za-z_][A-Za-z0-9_]*)\s*:"'),
      (m) => '"${m.group(1)}":',
    );
    response = _normalizeMalformedJsonEscapes(response);

    final candidates = _extractTopLevelJsonObjects(response);

    // Prefer the most-recent valid object with 'content' or 'pages'.
    for (final candidate in candidates.reversed) {
      final parsed = _decodeJsonObject(candidate);
      if (parsed != null &&
          ((parsed['content'] is String || parsed['content:'] is String) ||
              (parsed['pages'] is Map || parsed['pages:'] is Map))) {
        return parsed;
      }
    }

    // Fallback: most-recent parseable JSON object.
    for (final candidate in candidates.reversed) {
      final parsed = _decodeJsonObject(candidate);
      if (parsed != null) return parsed;
    }

    // Last-resort: try decoding the whole response string directly.
    final whole = _decodeJsonObject(response);
    if (whole != null) return whole;

    return null;
  }

  /// Extract a content-like field from parsed model output.
  ///
  /// Handles common malformed envelopes such as:
  /// - {"content:": "..."}
  /// - {"": "..."}
  /// - {"unexpectedKey": "...", "batch_summary": "..."}
  static String? _extractContentLikeField(Map<String, dynamic> parsed) {
    final direct = parsed['content'] ?? parsed['content:'];
    if (direct is String) return direct;

    final emptyKey = parsed[''];
    if (emptyKey is String) return emptyKey;
    if (emptyKey is Map) {
      final nested = Map<String, dynamic>.from(emptyKey);
      final nestedDirect = nested['content'] ?? nested['content:'];
      if (nestedDirect is String) return nestedDirect;

      final nestedEmpty = nested[''];
      if (nestedEmpty is String) return nestedEmpty;
    }

    for (final entry in parsed.entries) {
      final key = entry.key;
      final value = entry.value;
      if (value is Map) {
        final nested = Map<String, dynamic>.from(value);
        final nestedDirect = nested['content'] ?? nested['content:'];
        if (nestedDirect is String) return nestedDirect;
      }
      if (value is String &&
          key != 'batch_summary' &&
          key != 'glossary_entries' &&
          key != 'pages' &&
          key != 'pages:' &&
          key != 'content' &&
          key != 'content:') {
        return value;
      }
    }

    return null;
  }

  /// Extract pages payload from common and malformed envelopes.
  ///
  /// Handles direct shape {"pages": {...}} and malformed wrappers such as:
  /// - {"": {"p0": "...", "p1": "..."}}
  /// - {"unexpected": {"pages": {...}}}
  static Map<String, dynamic>? _extractPagesLikeField(
      Map<String, dynamic> parsed) {
    final direct = parsed['pages'] ?? parsed['pages:'];
    if (direct is Map) {
      final directMap = Map<String, dynamic>.from(direct);
      if (_looksLikePagesMap(directMap)) return directMap;
    }

    final emptyKey = parsed[''];
    if (emptyKey is Map) {
      final nested = Map<String, dynamic>.from(emptyKey);
      final nestedPages = nested['pages'] ?? nested['pages:'];
      if (nestedPages is Map) {
        final nestedPagesMap = Map<String, dynamic>.from(nestedPages);
        if (_looksLikePagesMap(nestedPagesMap)) return nestedPagesMap;
      }

      if (_looksLikePagesMap(nested)) {
        return nested;
      }
    }

    for (final entry in parsed.entries) {
      final key = entry.key;
      if (key == 'batch_summary' ||
          key == 'glossary_entries' ||
          key == 'pages' ||
          key == 'pages:' ||
          key == 'content' ||
          key == 'content:') {
        continue;
      }

      final value = entry.value;
      if (value is! Map) continue;

      final nested = Map<String, dynamic>.from(value);
      final nestedPages = nested['pages'] ?? nested['pages:'];
      if (nestedPages is Map) {
        final nestedPagesMap = Map<String, dynamic>.from(nestedPages);
        if (_looksLikePagesMap(nestedPagesMap)) return nestedPagesMap;
      }

      if (_looksLikePagesMap(nested)) {
        return nested;
      }
    }

    return null;
  }

  static bool _looksLikePagesMap(Map<String, dynamic> map) {
    return map.keys.any((key) {
      if (key.length < 2 || !key.startsWith('p')) {
        return false;
      }
      return int.tryParse(key.substring(1)) != null;
    });
  }

  /// Convert over-escaped newlines from model output ("\\n") into actual
  /// newline characters while keeping already-correct newlines unchanged.
  static String _normalizeEscapedNewlines(String text) {
    var normalized = text
        .replaceAll(r'\r\n', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\n');

    normalized = _repairStrayBackslashNewlines(normalized);
    return normalized;
  }

  /// Repair lone backslashes that models sometimes emit instead of newline
  /// escapes in markdown payload strings (for example `...{{IMG:0}}\Title`).
  static String _repairStrayBackslashNewlines(String text) {
    return text.replaceAllMapped(
      RegExp(r'(?<![\\/:])\\(?![\\/"bfnrtu])'),
      (_) => '\n',
    );
  }

  /// Collapse over-escaped quote sequences from streamed model JSON content.
  /// Example: `\\"hello\\"` -> `\"hello\"` (JSON-safe escaped quotes).
  static String _normalizeMalformedJsonEscapes(String text) {
    return text.replaceAll(RegExp(r'\\{2,}"'), r'\"');
  }

  /// Remove markdown text artifacts that frequently leak from malformed
  /// escaped output while preserving real content.
  static String _normalizeModelMarkdownArtifacts(String text) {
    var normalized = text.replaceAll(r'\"', '"');

    // In markdown mode, raw angle brackets in plain text (e.g. <text>) are
    // frequently interpreted as HTML tags later and auto-closed by XML parsers.
    // Escape them here so they render as literal characters in XHTML output.
    normalized = _escapeRawAngleBracketsPreservingPageSeparators(normalized);

    return normalized;
  }

  static String _escapeRawAngleBracketsPreservingPageSeparators(String text) {
    var markerIndex = 0;
    final markerMap = <String, String>{};

    var protected = text.replaceAllMapped(batchPageSeparatorRegex, (m) {
      final marker = '@@PAGE_SEPARATOR_${markerIndex++}@@';
      markerMap[marker] = m.group(0) ?? '';
      return marker;
    });

    protected = protected.replaceAll('<', '&lt;').replaceAll('>', '&gt;');

    for (final entry in markerMap.entries) {
      protected = protected.replaceAll(entry.key, entry.value);
    }

    return protected;
  }

  static int _countTokens(String text, {String model = ''}) {
    if (text.isEmpty) return 0;

    final key = model.trim().toLowerCase().isEmpty
        ? '__default__'
        : model.trim().toLowerCase();

    final encoder = _tokenEncoderCache.putIfAbsent(key, () {
      try {
        if (model.trim().isNotEmpty) {
          return encodingForModel(model.trim());
        }
      } catch (_) {
        // Fallback below.
      }

      try {
        return getEncoding('cl100k_base');
      } catch (_) {
        return getEncoding('cl100kBase');
      }
    });

    return encoder.encodeOrdinary(text).length;
  }
}
