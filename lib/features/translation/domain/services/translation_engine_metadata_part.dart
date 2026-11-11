part of 'translation_engine.dart';

Future<MetadataTranslationResult> _translateMetadataImpl({
  required AIService aiService,
  required String originalTitle,
  required String originalAuthor,
  required List<String> chapterTitles,
  required double temperature,
  List<GlossaryEntry> glossary = const [],
}) async {
  final cleanedChapterTitles = chapterTitles
      .map((t) => t.trim())
      .where((t) => t.isNotEmpty)
      .where((t) => !RegExp(r'^\d{1,2}$').hasMatch(t))
      .toList();

  final chapterTitlesText = cleanedChapterTitles.isNotEmpty
      ? chapterTitlesTextTemplate.replaceFirst(
          r'$chapterTitles',
          cleanedChapterTitles.map((title) => 'Chapter: $title').join('\n'),
        )
      : '';

  final relevantGlossary = glossary.isNotEmpty
      ? TranslationEngine.filterRelevantGlossary(
          japaneseText: ([originalTitle, originalAuthor, ...cleanedChapterTitles]).join(' '),
          fullGlossary: glossary,
        )
      : <GlossaryEntry>[];
  final glossarySectionText = relevantGlossary.where((g) => g.term.isNotEmpty).isNotEmpty
      ? metadataGlossarySectionTemplate.replaceFirst(
          r'$glossaryLines',
          relevantGlossary
              .where((g) => g.term.isNotEmpty)
              .map((g) => '${g.term} → ${g.preferredEnglish}')
              .join('\n'),
        )
      : '';

  final prompt = metadataTranslationPromptTemplate
      .replaceFirst(r'$originalTitle', originalTitle)
      .replaceFirst(r'$originalAuthor', originalAuthor)
      .replaceFirst(r'$glossarySectionText', glossarySectionText)
      .replaceFirst(r'$chapterTitlesText', chapterTitlesText);

  final fallback = <String, dynamic>{
    'title': originalTitle,
    'author': originalAuthor,
    'chapters': cleanedChapterTitles,
  };

  if (aiService.supportsToolCalls) {
    final toolPrompt =
        '$prompt\n\nSubmit the result by calling the $submitMetadataToolName tool.';
    final inputTokenCount =
        TranslationEngine._countTokens(toolPrompt, model: aiService.model);
    try {
      final args = await aiService.generateWithToolCall(
        messages: [
          {'role': 'user', 'content': toolPrompt},
        ],
        toolName: submitMetadataTool.name,
        toolDescription: submitMetadataTool.description,
        inputSchema: submitMetadataTool.inputSchema,
        maxTokens: metadataMaxTokens,
        temperature: temperature,
      );
      return MetadataTranslationResult(
        translatedMetadata: _metadataFromObject(
          args,
          originalTitle: originalTitle,
          originalAuthor: originalAuthor,
          cleanedChapterTitles: cleanedChapterTitles,
        ),
        inputTokens: inputTokenCount,
        outputTokens: TranslationEngine._countTokens(
          jsonEncode(args),
          model: aiService.model,
        ),
      );
    } catch (e) {
      AppLogger().w('Metadata tool call failed, falling back to text: $e');
    }
  }

  final inputTokenCount = TranslationEngine._countTokens(
    prompt,
    model: aiService.model,
  );

  var outputTokenCount = 0;
  String response;

  try {
    response = await aiService.generateCompletion(
      messages: [
        {'role': 'user', 'content': prompt},
      ],
      maxTokens: metadataMaxTokens,
      temperature: temperature,
    );
    outputTokenCount = TranslationEngine._countTokens(
      response,
      model: aiService.model,
    );
  } catch (_) {
    return MetadataTranslationResult(
      translatedMetadata: fallback,
      inputTokens: inputTokenCount,
      outputTokens: outputTokenCount,
    );
  }

  final jsonMatch = RegExp(r'\{[\s\S]*\}').firstMatch(response);
  if (jsonMatch == null) {
    return MetadataTranslationResult(
      translatedMetadata: fallback,
      inputTokens: inputTokenCount,
      outputTokens: outputTokenCount,
    );
  }

  Map<String, dynamic> parsed;
  try {
    parsed = jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
  } catch (e) {
    AppLogger().d(
      'DEBUG: Direct JSON parsing failed for metadata, attempting repair: $e',
    );
    try {
      final repairedData = repairJson(jsonMatch.group(0)!);
      if (repairedData is! Map<String, dynamic>) {
        throw Exception(
          'JSON repair returned unexpected type: ${repairedData.runtimeType}',
        );
      }
      parsed = repairedData;
      AppLogger().d('DEBUG: JSON repair successful for metadata');
    } catch (repairError) {
      AppLogger().d(
        'DEBUG: JSON repair also failed for metadata: $repairError',
      );
      return MetadataTranslationResult(
        translatedMetadata: fallback,
        inputTokens: inputTokenCount,
        outputTokens: outputTokenCount,
      );
    }
  }

  return MetadataTranslationResult(
    translatedMetadata: _metadataFromObject(
      parsed,
      originalTitle: originalTitle,
      originalAuthor: originalAuthor,
      cleanedChapterTitles: cleanedChapterTitles,
    ),
    inputTokens: inputTokenCount,
    outputTokens: outputTokenCount,
  );
}

/// Reads title, author and chapters from a decoded object, keeping the
/// original value wherever the model left one out.
Map<String, dynamic> _metadataFromObject(
  Map<String, dynamic> parsed, {
  required String originalTitle,
  required String originalAuthor,
  required List<String> cleanedChapterTitles,
}) {
  final parsedChaptersRaw = parsed['chapters'];
  final parsedChapters = parsedChaptersRaw is List
      ? parsedChaptersRaw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList()
      : <String>[];

  final chapters = List<String>.generate(
    cleanedChapterTitles.length,
    (i) => i < parsedChapters.length ? parsedChapters[i] : cleanedChapterTitles[i],
  );

  final title = parsed['title'];
  final author = parsed['author'];
  return {
    'title': title is String && title.trim().isNotEmpty ? title : originalTitle,
    'author':
        author is String && author.trim().isNotEmpty ? author : originalAuthor,
    'chapters': chapters,
  };
}
