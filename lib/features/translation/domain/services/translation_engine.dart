import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:json_repair_flutter/json_repair_flutter.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:tiktoken/tiktoken.dart';

import '../../../../core/language/language_profile.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/glossary_matcher.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../review/domain/batch_document.dart';
import '../../../review/domain/translation_checks.dart';
import '../../../review/domain/translation_issue.dart';
import 'constants.dart';
import 'html_processor.dart';
import 'json_debris.dart';
import 'markdown_converter.dart';
import 'paragraph_joins.dart';
import 'paragraph_markers.dart';
import 'translation_prompts.dart';
import 'translation_tools.dart';

import '../session/batch_sizing.dart';
import '../session/context_pruning.dart';

part 'translation_engine_markdown_part.dart';
part 'translation_engine_metadata_part.dart';
part 'translation_engine_batch_part.dart';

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
  final List<Map<String, String>> untranslatedSpans;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;

  /// The batch with its Markdown and check results; null only when the
  /// answer could not be parsed at all.
  final BatchOutput? output;

  const TranslationResult({
    required this.translatedHtml,
    required this.footnotes,
    required this.summary,
    this.glossaryEntries = const [],
    this.untranslatedSpans = const [],
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
    this.output,
  });

  factory TranslationResult.fromOutput(
    BatchOutput output, {
    int inputTokens = 0,
    int outputTokens = 0,
    int cacheReadTokens = 0,
  }) {
    return TranslationResult(
      translatedHtml: output.translatedHtml,
      footnotes: const {},
      summary: '',
      glossaryEntries: output.glossaryEntries,
      untranslatedSpans: [
        for (final issue in output.issues)
          if (issue.code == 'leftover_japanese')
            {'span': issue.quote ?? '', 'context': issue.alias ?? ''},
      ],
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      cacheReadTokens: cacheReadTokens,
      output: output,
    );
  }
}

/// The answer to one metadata request.
///
/// Anything the model left out, or left in Japanese, is null: the caller
/// keeps the original and reports it, instead of saving it as translated.
class MetadataTranslationResult {
  final String? title;
  final String? author;

  /// One entry per requested chapter title, in the same order.
  final List<String?> chapterTitles;

  /// The synopsis and tags, when they were asked for and answered.
  final String? synopsis;
  final List<String>? tags;
  final int inputTokens;
  final int outputTokens;

  const MetadataTranslationResult({
    required this.title,
    required this.author,
    required this.chapterTitles,
    this.synopsis,
    this.tags,
    this.inputTokens = 0,
    this.outputTokens = 0,
  });

  int get missingChapterTitles =>
      chapterTitles.where((t) => t == null).length;
}

/// A book's synopsis and tags, to translate along with its titles.
typedef BookDetailsToTranslate = ({String synopsis, List<String> tags});

/// The model gave no usable metadata answer at all.
class MetadataTranslationException implements Exception {
  MetadataTranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TranslationEngine {
  static final Map<String, Tiktoken> _tokenEncoderCache = {};

  static final RegExp _rubyRtRegex = RegExp(
    r'<rt[^>]*>[\s\S]*?<\/rt>',
    caseSensitive: false,
  );
  static final RegExp _rubyRpRegex = RegExp(
    r'<rp[^>]*>[\s\S]*?<\/rp>',
    caseSensitive: false,
  );
  static final RegExp _htmlTagRegex = RegExp(r'<[^>]*>');
  static final RegExp _dotVariantsRegex = RegExp(r'[・･·•]');

  static String _normalizeForGlossaryMatch(String text) {
    // Drop ruby reading tags first so base text becomes contiguous.
    final withoutRubyReadings = text
        .replaceAll(_rubyRtRegex, '')
        .replaceAll(_rubyRpRegex, '');

    return withoutRubyReadings
        .replaceAll(_htmlTagRegex, '')
        .replaceAll(_dotVariantsRegex, '・');
  }

  static List<GlossaryEntry> filterRelevantGlossary({
    required String japaneseText,
    required List<GlossaryEntry> fullGlossary,
  }) {
    if (fullGlossary.isEmpty) return [];

    final normalizedJapaneseText = _normalizeForGlossaryMatch(japaneseText);

    final relevantByTerm = <String, GlossaryEntry>{};
    final englishOnlySuggestions = <GlossaryEntry>[];

    void addIfBetter(GlossaryEntry entry) {
      final existing = relevantByTerm[entry.term];
      if (existing == null || entry.priority > existing.priority) {
        relevantByTerm[entry.term] = entry;
      }
    }

    for (final entry in fullGlossary) {
      if (entry.term.isEmpty) {
        englishOnlySuggestions.add(entry);
        continue;
      }

      final normalizedTerm = _normalizeForGlossaryMatch(entry.term);

      // Exact substring match — fastest path
      if (japaneseText.contains(entry.term) ||
          normalizedJapaneseText.contains(normalizedTerm)) {
        addIfBetter(entry);
        continue;
      }

      // ・-separated names: try both the stripped version (covers kanji full
      // names written without ・ in source text, e.g. glossary "野中・柚希"
      // matches source "野中柚希") and each individual part (covers partial
      // surname/given-name mentions).
      if (entry.term.contains('・') || _dotVariantsRegex.hasMatch(entry.term)) {
        final stripped = normalizedTerm.replaceAll('・', '');
        if (normalizedJapaneseText.contains(stripped)) {
          addIfBetter(entry);
          continue;
        }
        final parts = normalizedTerm
            .split(_dotVariantsRegex)
            .where((p) => p.isNotEmpty)
            .toList();
        for (final part in parts) {
          if (normalizedJapaneseText.contains(part)) {
            addIfBetter(entry);
            break;
          }
        }
      }
    }

    final relevant = relevantByTerm.values.toList()
      ..sort((a, b) => b.priority.compareTo(a.priority));

    relevant.addAll(englishOnlySuggestions);
    return relevant;
  }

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
          'DEBUG: JSON repair returned unexpected type: ${repairedData.runtimeType}',
        );
      } catch (repairError) {
        AppLogger().d('DEBUG: JSON repair also failed: $repairError');
      }
      return null;
    }
  }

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
    List<GlossaryEntry> glossary = const [],
    double temperature = translationTemperature,
    CancelToken? cancelToken,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
    String bookContext = '',
    BookDetailsToTranslate? details,
  }) {
    return _translateMetadataImpl(
      languages: languages,
      bookContext: bookContext,
      details: details,
      aiService: aiService,
      originalTitle: originalTitle,
      originalAuthor: originalAuthor,
      chapterTitles: chapterTitles,
      glossary: glossary,
      temperature: temperature,
      cancelToken: cancelToken,
    );
  }

  static Future<String> translateChapterTitle({
    required AIService aiService,
    required String originalTitle,
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) async {
    final prompt = TranslationPrompts.chapterTitle(
      languages,
    ).replaceFirst(r'$originalTitle', originalTitle);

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

  /// Target languages that write their own quote marks and full stops,
  /// which [quoteReplacements] would turn into Western ones.
  static bool keepsCjkPunctuation(LanguagePair languages) => const {
    'ja',
    'zh',
    'ko',
  }.contains(languages.target.code.split('-').first);

  static String _normalizeQuotes(String text) {
    var result = _convertCornerBracketsToAngleBracketEntities(text);
    for (final entry in quoteReplacements.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }

  static final RegExp _cornerBracketEmphasisRegex =
      RegExp(r'《\s*([^《》\n][^《》]*?)\s*》');

  static String _convertCornerBracketsToAngleBracketEntities(String text) {
    return text.replaceAllMapped(_cornerBracketEmphasisRegex, (match) {
      final inner = (match.group(1) ?? '').trim();
      if (inner.isEmpty) {
        return match.group(0) ?? '';
      }
      return '&lt;$inner&gt;';
    });
  }

  static List<Map<String, String>> findJapaneseSpans(
    String text, {
    int context = japaneseSpanContext,
  }) {
    final jp = RegExp(japaneseRegexPattern);
    final results = <Map<String, String>>[];
    for (final match in jp.allMatches(text)) {
      final start = (match.start - context) < 0 ? 0 : match.start - context;
      final end =
          (match.end + context) > text.length ? text.length : match.end + context;
      final ctx = text.substring(start, end);
      results.add({
        'span': match.group(0) ?? '',
        'context': ctx,
      });
    }
    return results;
  }

  static String buildMarkdownSystemPrompt({
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    required bool isMultiPage,
    List<String> chapterTitles = const [],
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    return _buildMarkdownSystemPromptImpl(
      languages: languages,
      glossary: glossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
      isMultiPage: isMultiPage,
      chapterTitles: chapterTitles,
    );
  }

  static Future<TranslationResult> translateChaptersMarkdown({
    required AIService aiService,
    required List<String> chapterHtmlList,
    required List<GlossaryEntry> glossary,
    required String overallSummary,
    required List<String> priorChapterSummaries,
    List<String> chapterTitles = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    int batchIndex = 0,
    int? contextLength,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    return _translateChaptersMarkdownImpl(
      languages: languages,
      aiService: aiService,
      chapterHtmlList: chapterHtmlList,
      glossary: glossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
      chapterTitles: chapterTitles,
      cancelToken: cancelToken,
      temperature: temperature,
      batchIndex: batchIndex,
      contextLength: contextLength,
    );
  }

  /// Renders one stored translated Markdown page as XHTML. Angle brackets
  /// are text in a novel (skill names and the like), never markup.
  static String renderPage(String markdown) => MarkdownConverter.markdownToXhtml(
    markdown.replaceAll('<', '&lt;').replaceAll('>', '&gt;'),
  );

  /// Renders a batch for export: a null page keeps its original XHTML.
  static String renderBatch(
    List<String> originalPages,
    List<String?> translatedPages,
  ) {
    final pages = [
      for (var i = 0; i < originalPages.length; i++)
        i < translatedPages.length && translatedPages[i] != null
            ? renderPage(translatedPages[i]!)
            : originalPages[i],
    ];
    return pages.length == 1 ? pages.first : pages.join(batchPageSeparator);
  }

  /// Turns a decoded model answer into a checked [BatchOutput].
  static BatchOutput finishBatch(
    PreparedBatch prepared, {
    required int batchIndex,
    required Map<String, dynamic> answer,
    required List<GlossaryEntry> relevantGlossary,
    String? stopReason,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) => _finishBatch(
    prepared,
    languages: languages,
    batchIndex: batchIndex,
    aiPages: _markdownPagesFromObject(
      answer,
      pageCount: prepared.sourcePages.length,
    ),
    glossaryEntries: _glossaryEntriesFromObject(answer),
    relevantGlossary: relevantGlossary,
    stopReason: stopReason,
  );

  /// A [BatchOutput] for a batch the model gave no usable answer for.
  static BatchOutput failedBatch(
    PreparedBatch prepared,
    int batchIndex,
    String why, {
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) => _failedBatch(prepared, batchIndex, why, languages: languages);

  /// A [BatchOutput] for a batch with nothing to translate.
  static BatchOutput untranslatedBatch(
    PreparedBatch prepared,
    int batchIndex, {
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) =>
      _finishBatch(
        prepared,
        languages: languages,
        batchIndex: batchIndex,
        aiPages: const [],
        glossaryEntries: const [],
        relevantGlossary: const [],
      );

  static int countTokens(String text, {String model = ''}) =>
      _countTokens(text, model: model);

  /// Runs the checks on a stored batch again, for example after an edit.
  static List<TranslationIssue> checkDocument(
    BatchDocument document, {
    required List<GlossaryEntry> glossary,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    return TranslationChecks.run(
      document,
      languages: languages,
      glossary: filterRelevantGlossary(
        japaneseText: document.sourcePages.join(' '),
        fullGlossary: glossary,
      ),
    );
  }

  static TranslationResult parseMarkdownResponse(
    String response, {
    List<GlossaryEntry> glossary = const [],
    bool isMultiPage = false,
    int pageCount = 1,
    List<String> originalMarkdownPages = const [],
  }) {
    return _parseMarkdownResponseImpl(
      response,
      glossary: glossary,
      isMultiPage: isMultiPage,
      pageCount: pageCount,
      originalMarkdownPages: originalMarkdownPages,
    );
  }

  static int _countTokens(String text, {String model = ''}) {
    if (text.isEmpty) return 0;

    final key =
        model.trim().toLowerCase().isEmpty ? '__default__' : model.trim().toLowerCase();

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
