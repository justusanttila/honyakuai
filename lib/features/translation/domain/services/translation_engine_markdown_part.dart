part of 'translation_engine.dart';

/// How the glossary entry [entry] is given to a model: its rendering, then
/// what is known about the person or word.
String glossaryLine(GlossaryEntry entry) {
  final about = [
    if (entry.gender != null) entry.gender!,
    if (entry.notes?.trim().isNotEmpty ?? false) entry.notes!.trim(),
  ].join('; ');
  return '${entry.term} → ${entry.preferredEnglish}'
      '${about.isEmpty ? '' : ' ($about)'}';
}

String _buildSystemPromptImpl({
  required List<GlossaryEntry> glossary,
  List<String> chapterTitles = const [],
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
  final englishOnlySuggestions = glossary.where((g) => g.term.isEmpty).toList();

  final englishSuggestions = englishOnlySuggestions.isNotEmpty
      ? TranslationPrompts.englishSuggestions(languages).replaceFirst(
          r'$englishOnlySuggestions',
          englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '),
        )
      : '';

  final chapterTitlesSection = chapterTitles.isNotEmpty
      ? TranslationPrompts.chapterTitlesSection(
          languages,
        ).replaceFirst(r'$titles', chapterTitles.map((t) => '- $t').join('\n'))
      : '';

  return TranslationPrompts.systemTemplate(languages)
      .replaceFirst(
        r'$glossaryLines',
        regularEntries.map(glossaryLine).join('\n'),
      )
      .replaceFirst(r'$englishSuggestions', englishSuggestions)
      .replaceFirst(r'$chapterTitlesSection', chapterTitlesSection)
      .replaceFirst(r'$pageModeInstructions', requestFormatInstructions);
}

Future<RequestOutput> _translateRequestImpl({
  required AIService aiService,
  required TranslationRequest request,
  required List<GlossaryEntry> glossary,
  required List<String> chapterTitles,
  required List<ChapterParagraph> earlier,
  required CancelToken? cancelToken,
  required double temperature,
  required int maxRetries,
  required int? contextLength,
  required LanguagePair languages,
}) async {
  _throwIfCancelled(cancelToken);
  if (request.nothingToTranslate) return RequestProgress(request).finish();

  final relevantGlossary = TranslationEngine.filterRelevantGlossary(
    japaneseText: request.sourceText,
    fullGlossary: glossary,
  );
  final systemPrompt = _buildSystemPromptImpl(
    glossary: relevantGlossary,
    chapterTitles: chapterTitles,
    languages: languages,
  );
  final progress = RequestProgress(
    request,
    glossary: relevantGlossary,
    languages: languages,
    earlier: earlier,
  );

  var inputTokens = 0;
  var outputTokens = 0;
  var cacheReadTokens = 0;
  String? retryNote;
  for (var attempt = 0; attempt <= maxRetries; attempt++) {
    _throwIfCancelled(cancelToken);
    final asked = progress.open;
    final reply = await _requestTranslation(
      aiService: aiService,
      input: request.pagesJson(asked),
      surroundings: request.surroundings(
        only: asked,
        translationOf: progress.textOf,
        holesOnly: false,
      ),
      questions: [
        ?request.titleQuestion,
        ?_summaryQuestion(aiService, request, languages, progress),
      ].join('\n\n'),
      systemPrompt: systemPrompt,
      retryNote: retryNote,
      cancelToken: cancelToken,
      temperature: temperature,
      contextLength: contextLength,
      languages: languages,
    );
    inputTokens += reply.inputTokens;
    outputTokens += reply.outputTokens;
    cacheReadTokens += reply.cacheReadTokens;
    final List<String> problems;
    if (reply.object == null) {
      progress.fail(reply.failure!);
      problems = [reply.failure!];
    } else {
      problems = progress
          .add(reply.object!, asked: asked, stopReason: reply.stopReason)
          .problems;
    }
    if (progress.open.isEmpty) break;
    AppLogger().w(
      'Request attempt ${attempt + 1} left ${progress.open.length} '
      'paragraphs: ${problems.join(' ')}',
    );
    retryNote = _retryNote(problems, partly: progress.hasAny);
  }
  return progress.finish(
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    cacheReadTokens: cacheReadTokens,
  );
}

/// What asks for the summary lines not given yet. A model without tools has
/// not read what they are in the tool, so it is told here.
String? _summaryQuestion(
  AIService aiService,
  TranslationRequest request,
  LanguagePair languages,
  RequestProgress progress,
) {
  final question = request.summaryQuestion(
    languages,
    except: progress.summarized,
  );
  if (question == null || aiService.supportsToolCalls) return question;
  return '$question Give them beside "pages" as '
      '"summaries": {"<chapter number>": "- ...\\n- ..."}. '
      '${SummaryText.instructions(languages)}';
}

void _throwIfCancelled(CancelToken? cancelToken) {
  if (cancelToken?.isCancelled ?? false) {
    throw DioException(
      requestOptions: RequestOptions(path: ''),
      type: DioExceptionType.cancel,
    );
  }
}

/// What the model said for one attempt: the decoded answer, or why there
/// is none.
class _Reply {
  final Map<String, dynamic>? object;
  final String? failure;
  final String? stopReason;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;

  const _Reply({
    this.object,
    this.failure,
    this.stopReason,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
  });
}

Future<_Reply> _requestTranslation({
  required AIService aiService,
  required String input,
  required String? surroundings,
  required String questions,
  required String systemPrompt,
  required String? retryNote,
  required CancelToken? cancelToken,
  required double temperature,
  int? contextLength,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) async {
  final note =
      '${retryNote == null ? '' : '\n\n$retryNote'}'
      '${surroundings == null ? '' : '\n\n$surroundingsHeader\n$surroundings'}'
      '${questions.isEmpty ? '' : '\n\n$questions'}';
  final model = aiService.model;
  // The answer gets what the context length leaves after the prompt.
  final budget = BatchSizing.outputBudget(
    sourceChars: input.length,
    contextLength: contextLength ?? defaultContextLength,
  );
  final maxTokens = contextLength == null
      ? budget
      : ContextPruner.outputRoom(
          limit: contextLength,
          promptTokens:
              ContextPruner.estimateText(systemPrompt) +
              ContextPruner.estimateText(input) +
              ContextPruner.estimateText(note) +
              600,
          wanted: budget,
        );

  if (aiService.supportsToolCalls) {
    final tool = submitTranslationToolFor(languages);
    final ask = TranslationPrompts.named(
      'Translate the following content from Japanese to English and submit '
      'the result by calling the ${tool.name} tool.',
      languages,
    );
    final userPrompt = '$ask$note\n\n$input';
    final estimatedInput =
        TranslationEngine._countTokens(systemPrompt, model: model) +
        TranslationEngine._countTokens(userPrompt, model: model);
    try {
      final turn = await aiService.runToolTurn(
        messages: [
          mpa.ChatMessage(role: 'system', content: systemPrompt),
          mpa.ChatMessage(role: 'user', content: userPrompt),
        ],
        tools: [tool.definition],
        requiredTool: tool.name,
        maxTokens: maxTokens,
        temperature: temperature,
        cancelToken: cancelToken,
      );
      final call = turn.toolCalls.where((c) => c.name == tool.name).firstOrNull;
      final input = turn.inputTokens ?? estimatedInput;
      final output =
          turn.outputTokens ??
          TranslationEngine._countTokens(
            call == null ? turn.text : jsonEncode(call.arguments),
            model: model,
          );
      if (call != null) {
        AppLogger().d(
          'AI TRANSLATION TOOL CALL: ${jsonEncode(call.arguments)}',
        );
        return _Reply(
          object: call.arguments,
          stopReason: turn.stopReason,
          inputTokens: input,
          outputTokens: output,
          cacheReadTokens: turn.cacheReadInputTokens ?? 0,
        );
      }
      // The model answered in text; it may still hold the JSON.
      final fromText = _extractBestMarkdownResponseObject(turn.text);
      if (fromText != null) {
        return _Reply(
          object: fromText,
          stopReason: turn.stopReason,
          inputTokens: input,
          outputTokens: output,
        );
      }
      // No tool call and no JSON: ask again for plain JSON below.
      AppLogger().w(
        'The model did not call ${tool.name}; asking for JSON text.',
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      rethrow;
    } on mpa.ToolFailure catch (e) {
      // Usually a reply cut off while writing the arguments.
      AppLogger().w('Translation tool call failed: $e');
      return _Reply(
        failure: e.message,
        inputTokens: estimatedInput,
        outputTokens: int.tryParse(e.context['outputTokens'] ?? '') ?? 0,
        stopReason: e.message.contains('output token limit') ? 'length' : null,
      );
    }
  }

  final ask = TranslationPrompts.named(
    'Translate the following content from Japanese to English. Return ONLY valid JSON.',
    languages,
  );
  final userPrompt = '$ask$note\n\n$input';
  final buffer = StringBuffer();
  await for (final chunk in aiService.generateCompletionStream(
    messages: [
      {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': userPrompt},
    ],
    maxTokens: maxTokens,
    temperature: temperature,
    cancelToken: cancelToken,
  )) {
    _throwIfCancelled(cancelToken);
    buffer.write(chunk);
  }
  final response = buffer.toString();
  AppLogger().d('COMPLETE AI MARKDOWN RESPONSE: $response');
  final inputTokens =
      TranslationEngine._countTokens(systemPrompt, model: model) +
      TranslationEngine._countTokens(userPrompt, model: model);
  final outputTokens = TranslationEngine._countTokens(response, model: model);
  final object = _extractBestMarkdownResponseObject(
    response.replaceAll(RegExp(thinkTagPattern, multiLine: true), ''),
  );
  return _Reply(
    object: object,
    failure: object == null ? 'No JSON answer found in the reply.' : null,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
  );
}

String _retryNote(List<String> problems, {required bool partly}) =>
    'The previous answer had problems:\n'
    '${problems.map((p) => '- $p').join('\n')}\n'
    '${partly ? 'The paragraphs that were right are saved. Translate only those below, with the same markers.' : 'Translate every paragraph below completely.'} '
    'Keep every ⟦n⟧ paragraph marker and every {{IMG:N}} placeholder.';

Map<String, dynamic>? _extractBestMarkdownResponseObject(String response) {
  response = response.replaceAllMapped(
    RegExp(r'"([A-Za-z_][A-Za-z0-9_]*)\s*:"'),
    (m) => '"${m.group(1)}":',
  );
  response = _normalizeMalformedJsonEscapes(response);

  final candidates = TranslationEngine._extractTopLevelJsonObjects(response);

  for (final candidate in candidates.reversed) {
    final parsed = TranslationEngine._decodeJsonObject(candidate);
    if (parsed != null &&
        ((parsed['content'] is String || parsed['content:'] is String) ||
            (parsed['pages'] is Map || parsed['pages:'] is Map))) {
      return parsed;
    }
  }

  for (final candidate in candidates.reversed) {
    final parsed = TranslationEngine._decodeJsonObject(candidate);
    if (parsed != null) return parsed;
  }

  return TranslationEngine._decodeJsonObject(response);
}

String? _extractContentLikeField(Map<String, dynamic> parsed) {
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
        key != 'summaries' &&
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

Map<String, dynamic>? _extractPagesLikeField(Map<String, dynamic> parsed) {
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
    if (key == 'summaries' ||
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

bool _looksLikePagesMap(Map<String, dynamic> map) {
  return map.keys.any((key) {
    if (key.length < 2 || !key.startsWith('p')) {
      return false;
    }
    return int.tryParse(key.substring(1)) != null;
  });
}

String _normalizeEscapedNewlines(String text) {
  var normalized = text
      .replaceAll(r'\r\n', '\n')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', '\n');

  normalized = _repairStrayBackslashNewlines(normalized);
  return normalized;
}

String _repairStrayBackslashNewlines(String text) {
  return text.replaceAllMapped(
    RegExp(r'(?<![\\/:])\\(?![\\/"bfnrtu])'),
    (_) => '\n',
  );
}

String _normalizeMalformedJsonEscapes(String text) {
  return text.replaceAll(RegExp(r'\\{2,}"'), r'\"');
}
