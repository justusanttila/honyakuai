import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:json_repair_flutter/json_repair_flutter.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:tiktoken/tiktoken.dart';

import '../../../../core/language/language_profile.dart';
import '../../../../core/language/language_text.dart';
import '../../../../core/text/furigana.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/glossary_matcher.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../review/domain/translation_checks.dart';
import '../../../review/domain/translation_issue.dart';
import '../../../summaries/domain/summary_text.dart';
import 'constants.dart';
import 'html_debris.dart';
import 'html_processor.dart';
import 'json_debris.dart';
import 'json_quotes.dart';
import 'markdown_converter.dart';
import 'paragraph_markers.dart';
import 'translation_prompts.dart';
import 'translation_tools.dart';

import '../request/translation_request.dart';
import '../session/batch_sizing.dart';
import '../session/context_pruning.dart';

part 'translation_engine_markdown_part.dart';
part 'translation_engine_metadata_part.dart';
part 'translation_engine_request_part.dart';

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

  int get missingChapterTitles => chapterTitles.where((t) => t == null).length;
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
      // The project's own entry for a term goes before the built-in one.
      final better =
          existing == null ||
          (existing.isSystem == entry.isSystem
              ? entry.priority > existing.priority
              : existing.isSystem);
      if (better) relevantByTerm[entry.term] = entry;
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

  /// The answer in the text of a model that calls no tools, however it
  /// wrapped or broke the JSON; null when there is none.
  @visibleForTesting
  static Map<String, dynamic>? decodeAnswer(String text) =>
      _extractBestMarkdownResponseObject(text);

  static Map<String, dynamic>? _decodeJsonObject(String jsonStr) {
    try {
      return jsonDecode(jsonStr) as Map<String, dynamic>;
    } catch (e) {
      AppLogger().d('DEBUG: Direct JSON parsing failed, attempting repair: $e');
      final whole = JsonQuotes.decode(jsonStr);
      if (whole != null) return whole;
      try {
        final repairedData = repairJson(jsonStr);
        if (repairedData is Map<String, dynamic>) {
          AppLogger().d('DEBUG: JSON repair successful');
          return repairedData;
        }
        if (repairedData is List<dynamic> &&
            repairedData.isNotEmpty &&
            repairedData.first is Map<String, dynamic>) {
          AppLogger().d(
            'DEBUG: JSON repair returned list, using first element',
          );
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

  /// Target languages that write their own quote marks and full stops,
  /// which [quoteReplacements] would turn into Western ones.
  static bool keepsCjkPunctuation(LanguagePair languages) =>
      const {'ja', 'zh', 'ko'}.contains(languages.target.code.split('-').first);

  static String _normalizeQuotes(String text) {
    var result = _convertCornerBracketsToAngleBracketEntities(text);
    for (final entry in quoteReplacements.entries) {
      result = result.replaceAll(entry.key, entry.value);
    }
    return result;
  }

  static final RegExp _cornerBracketEmphasisRegex = RegExp(
    r'《\s*([^《》\n][^《》]*?)\s*》',
  );

  static String _convertCornerBracketsToAngleBracketEntities(String text) {
    return text.replaceAllMapped(_cornerBracketEmphasisRegex, (match) {
      final inner = (match.group(1) ?? '').trim();
      if (inner.isEmpty) {
        return match.group(0) ?? '';
      }
      return '&lt;$inner&gt;';
    });
  }

  /// The rules and the glossary for a request sent on its own.
  static String buildSystemPrompt({
    required List<GlossaryEntry> glossary,
    List<String> chapterTitles = const [],
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) => _buildSystemPromptImpl(
    languages: languages,
    glossary: glossary,
    chapterTitles: chapterTitles,
  );

  /// Translates [request] on its own, outside any conversation. What came
  /// back well is kept, and only the rest is asked for again.
  static Future<RequestOutput> translateRequest({
    required AIService aiService,
    required TranslationRequest request,
    required List<GlossaryEntry> glossary,
    List<String> chapterTitles = const [],
    List<ChapterParagraph> earlier = const [],
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    int maxRetries = translationMaxRetries,
    int? contextLength,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) => _translateRequestImpl(
    aiService: aiService,
    request: request,
    glossary: glossary,
    chapterTitles: chapterTitles,
    earlier: earlier,
    cancelToken: cancelToken,
    temperature: temperature,
    maxRetries: maxRetries,
    contextLength: contextLength,
    languages: languages,
  );

  /// Renders stored Markdown, a line per paragraph, as XHTML. Angle brackets
  /// are text in a novel (skill names and the like), never markup.
  static String renderPage(String markdown) =>
      MarkdownConverter.markdownToXhtml(
        markdown.replaceAll('<', '&lt;').replaceAll('>', '&gt;'),
      );

  static int countTokens(String text, {String model = ''}) =>
      _countTokens(text, model: model);

  /// Runs the checks on stored paragraphs, for example after an edit.
  static List<TranslationIssue> checkParagraphs(
    List<ChapterParagraph> paragraphs, {
    required List<GlossaryEntry> glossary,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) => TranslationChecks.run(
    paragraphs,
    languages: languages,
    glossary: filterRelevantGlossary(
      japaneseText: paragraphs.map((p) => p.source).join(' '),
      fullGlossary: glossary,
    ),
  );

  static int _countTokens(String text, {String model = ''}) {
    if (text.isEmpty) return 0;

    final key = model.trim().toLowerCase().isEmpty
        ? '__default__'
        : model.trim().toLowerCase();

    final encoder = _tokenEncoderCache.putIfAbsent(key, () {
      if (model.trim().isNotEmpty) {
        try {
          return encodingForModel(model.trim());
        } catch (e) {
          // tiktoken only knows OpenAI's models; every other model is
          // counted with cl100k_base, which is close enough for estimates.
          AppLogger().d(
            'No tokenizer for "$model"; counting with cl100k_base',
            error: e,
          );
        }
      }
      return getEncoding('cl100k_base');
    });

    return encoder.encodeOrdinary(text).length;
  }
}
