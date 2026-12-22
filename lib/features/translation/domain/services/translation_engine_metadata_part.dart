part of 'translation_engine.dart';

Future<MetadataTranslationResult> _translateMetadataImpl({
  required AIService aiService,
  required String originalTitle,
  required String originalAuthor,
  required List<String> chapterTitles,
  required double temperature,
  List<GlossaryEntry> glossary = const [],
  CancelToken? cancelToken,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
  String bookContext = '',
  BookDetailsToTranslate? details,
}) async {
  // One answer per title the caller passed, so results line up with its
  // chapters. The caller leaves out titles not worth translating.
  final titles = chapterTitles.map((t) => t.trim()).toList();

  final chapterTitlesText = titles.isNotEmpty
      ? chapterTitlesTextTemplate
            .replaceFirst(r'$count', '${titles.length}')
            .replaceFirst(
              r'$chapterTitles',
              [for (var i = 0; i < titles.length; i++) '${i + 1}. ${titles[i]}']
                  .join('\n'),
            )
      : '';

  final relevantGlossary = glossary.isNotEmpty
      ? TranslationEngine.filterRelevantGlossary(
          japaneseText: ([originalTitle, originalAuthor, ...titles]).join(' '),
          fullGlossary: glossary,
        )
      : <GlossaryEntry>[];
  final glossarySectionText =
      relevantGlossary.where((g) => g.term.isNotEmpty).isNotEmpty
      ? metadataGlossarySectionTemplate.replaceFirst(
          r'$glossaryLines',
          relevantGlossary
              .where((g) => g.term.isNotEmpty)
              .map((g) => '${g.term} → ${g.preferredEnglish}')
              .join('\n'),
        )
      : '';

  var prompt = TranslationPrompts.metadataTemplate(languages)
      .replaceFirst(r'$originalTitle', originalTitle)
      .replaceFirst(r'$originalAuthor', originalAuthor)
      .replaceFirst(
        r'$glossarySectionText',
        // The synopsis and tags, so titles read the way the story does.
        '${bookContext.trim().isEmpty ? '' : '\n\n${bookContext.trim()}'}'
            '$glossarySectionText',
      )
      .replaceFirst(r'$chapterTitlesText', chapterTitlesText);
  if (details != null) prompt += metadataDetailsSection(details, languages);

  MetadataTranslationResult result(
    Map<String, dynamic> parsed,
    int input,
    int output,
  ) => _metadataFromObject(
    parsed,
    titleCount: titles.length,
    details: details,
    languages: languages,
    inputTokens: input,
    outputTokens: output,
  );

  if (aiService.supportsToolCalls) {
    final metadataTool = submitMetadataToolFor(
      languages,
      withDetails: details != null,
    );
    final toolPrompt =
        '$prompt\n\nSubmit the result by calling the $submitMetadataToolName tool.';
    final inputTokenCount = TranslationEngine._countTokens(
      toolPrompt,
      model: aiService.model,
    );
    try {
      final args = await aiService.generateWithToolCall(
        messages: [
          {'role': 'user', 'content': toolPrompt},
        ],
        toolName: metadataTool.name,
        toolDescription: metadataTool.description,
        inputSchema: metadataTool.inputSchema,
        maxTokens: metadataMaxTokens,
        temperature: temperature,
        cancelToken: cancelToken,
      );
      return result(
        args,
        inputTokenCount,
        TranslationEngine._countTokens(
          jsonEncode(args),
          model: aiService.model,
        ),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      AppLogger().w('Metadata tool call failed, falling back to text: $e');
    } on ProviderTemporaryError {
      // A dropped connection or busy provider: the run waits and retries.
      rethrow;
    } on ToolNotCalledException catch (e) {
      // The model answered in text; it may still be the JSON asked for.
      final parsed = parseJsonAnswer(e.text);
      if (parsed != null) {
        return result(
          parsed,
          inputTokenCount,
          TranslationEngine._countTokens(e.text, model: aiService.model),
        );
      }
      AppLogger().w('Metadata tool not called, asking for text: $e');
    } catch (e) {
      AppLogger().w('Metadata tool call failed, falling back to text: $e');
    }
  }

  final inputTokenCount = TranslationEngine._countTokens(
    prompt,
    model: aiService.model,
  );

  final response = await aiService.generateCompletion(
    messages: [
      {'role': 'user', 'content': prompt},
    ],
    maxTokens: metadataMaxTokens,
    temperature: temperature,
    cancelToken: cancelToken,
  );
  final outputTokenCount = TranslationEngine._countTokens(
    response,
    model: aiService.model,
  );

  final parsed = parseJsonAnswer(response);
  if (parsed == null) {
    final preview = response.length > 200
        ? '${response.substring(0, 200)}…'
        : response;
    throw MetadataTranslationException(
      response.trim().isEmpty
          ? 'The model returned an empty answer for the titles.'
          : 'The model\'s answer for the titles was not JSON: $preview',
    );
  }
  return result(parsed, inputTokenCount, outputTokenCount);
}

/// The JSON object in a text answer, repaired if need be, or null.
Map<String, dynamic>? parseJsonAnswer(String response) {
  final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
  if (jsonMatch == null) return null;
  try {
    final decoded = jsonDecode(jsonMatch.group(0)!);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (e) {
    AppLogger().d('Metadata JSON parsing failed, attempting repair: $e');
  }
  try {
    final repaired = repairJson(jsonMatch.group(0)!);
    if (repaired is Map<String, dynamic>) return repaired;
  } catch (e) {
    AppLogger().d('Metadata JSON repair failed: $e');
  }
  return null;
}

/// Kana and kanji. A translated title that still has them was not
/// translated (or only partly).
final RegExp _japaneseScript = RegExp(
  r'[\u3040-\u309f\u30a1-\u30fa\u30fd-\u30ff\u3005\u3400-\u4dbf\u4e00-\u9fff]',
);

/// [value] as a translated name or title; null when it is missing, empty or
/// still in the book's language.
String? textIfTranslated(Object? value, LanguagePair languages) {
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  if (languages.source.isJapanese) {
    // Japanese into Chinese shares kanji; only kana gives it away there.
    if (languages.scriptsDiffer
        ? _japaneseScript.hasMatch(text)
        : RegExp(r'[\u3040-\u309f\u30a1-\u30fa]').hasMatch(text)) {
      return null;
    }
  } else if (languages.scriptsDiffer &&
      text.runes.any(languages.source.script.hasLetter)) {
    return null;
  }
  return text;
}

/// The part of the metadata request that asks for the synopsis and tags as
/// well, worded as the synopsis request was before the two were one.
String metadataDetailsSection(
  BookDetailsToTranslate details,
  LanguagePair languages,
) {
  final t = languages.target.name;
  final example = languages.source.isJapanese && languages.target.isEnglish
      ? ' (for example 異世界転生 → Reincarnated in another world, 主人公最強 → Overpowered protagonist)'
      : '';
  final synopsis = details.synopsis.trim();
  return '''


Also translate the synopsis and tags into natural $t for a reader deciding whether to read the book, and add them to the JSON object as "synopsis": "…" and "tags": ["…", "…"].

Keep names as they are romanised elsewhere, keep the synopsis's paragraphs, and leave out links and notices about books, comics or anime adaptations. Translate each tag as a short $t tag$example, in the same order, one for one.

Synopsis:
${synopsis.isEmpty ? '(none)' : synopsis}

Tags:
${details.tags.isEmpty ? '(none)' : jsonEncode(details.tags)}''';
}

/// Reads title, author and chapters from a decoded object, and with
/// [details] the synopsis and tags. Anything left out, empty or still in
/// Japanese is null.
MetadataTranslationResult _metadataFromObject(
  Map<String, dynamic> parsed, {
  required int titleCount,
  BookDetailsToTranslate? details,
  int inputTokens = 0,
  int outputTokens = 0,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  final raw = parsed['chapters'];
  final chapters = raw is List ? raw : const [];
  String? synopsis;
  List<String>? tags;
  if (details != null) {
    // A synopsis may keep a name in its own script, so it is only checked
    // for being there at all.
    final text = parsed['synopsis'];
    if (text is String && text.trim().isNotEmpty) synopsis = text.trim();
    final rawTags = parsed['tags'];
    final answered = [
      if (rawTags is List)
        for (final tag in rawTags)
          if ('$tag'.trim().isNotEmpty) '$tag'.trim(),
    ];
    if (details.tags.isEmpty || answered.isNotEmpty) tags = answered;
  }
  return MetadataTranslationResult(
    synopsis: synopsis,
    tags: tags,
    title: textIfTranslated(parsed['title'], languages),
    author: textIfTranslated(parsed['author'], languages),
    // A list of another length can't be lined up with the titles asked
    // for, so none of it is used.
    chapterTitles: chapters.length == titleCount
        ? [for (final c in chapters) textIfTranslated(c, languages)]
        : List<String?>.filled(titleCount, null),
    inputTokens: inputTokens,
    outputTokens: outputTokens,
  );
}
