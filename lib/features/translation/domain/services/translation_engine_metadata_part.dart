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
        'chapters': cleanedChapterTitles,
      },
      inputTokens: inputTokenCount,
      outputTokens: outputTokenCount,
    );
  }

  try {
    Map<String, dynamic> parsed;
    try {
      parsed = jsonDecode(jsonMatch.group(0)!) as Map<String, dynamic>;
    } catch (e) {
      AppLogger().d(
        'DEBUG: Direct JSON parsing failed for metadata, attempting repair: $e',
      );
      try {
        final repairedData = repairJson(jsonMatch.group(0)!);
        if (repairedData is Map<String, dynamic>) {
          parsed = repairedData;
          AppLogger().d('DEBUG: JSON repair successful for metadata');
        } else {
          throw Exception(
            'JSON repair returned unexpected type: ${repairedData.runtimeType}',
          );
        }
      } catch (repairError) {
        AppLogger().d(
          'DEBUG: JSON repair also failed for metadata: $repairError',
        );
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
