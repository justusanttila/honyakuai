part of 'translation_engine.dart';

String _buildMarkdownSystemPromptImpl({
  required List<GlossaryEntry> glossary,
  required String overallSummary,
  required List<String> priorChapterSummaries,
  required bool isMultiPage,
  List<String> chapterTitles = const [],
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
  final englishOnlySuggestions = glossary.where((g) => g.term.isEmpty).toList();

  final glossaryLines = regularEntries
      .map((g) =>
        '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
      .join('\n');

  final englishSuggestions = englishOnlySuggestions.isNotEmpty
      ? TranslationPrompts.englishSuggestions(languages).replaceFirst(
          r'$englishOnlySuggestions',
          englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '),
        )
      : '';

  final chapterTitlesSection = chapterTitles.isNotEmpty
      ? TranslationPrompts.chapterTitlesSection(languages).replaceFirst(
          r'$titles',
          chapterTitles.map((t) => '- $t').join('\n'),
        )
      : '';

  final priorSummariesText = priorChapterSummaries.isEmpty
      ? ''
      : priorSummariesTemplate.replaceFirst(
          r'$summaries',
          priorChapterSummaries.asMap().entries
              .map((e) => '${e.key + 1}. ${e.value}')
              .join('\n'),
        );

  final pageModeInstructions =
      isMultiPage ? markdownMultiPageInstructions : markdownSinglePageInstructions;

  return TranslationPrompts.systemTemplate(languages)
      .replaceFirst(r'$glossaryLines', glossaryLines)
      .replaceFirst(r'$englishSuggestions', englishSuggestions)
      .replaceFirst(r'$chapterTitlesSection', chapterTitlesSection)
      .replaceFirst(r'$overallSummary', overallSummary)
      .replaceFirst(r'$priorSummariesText', priorSummariesText)
      .replaceFirst(r'$pageModeInstructions', pageModeInstructions);
}

Future<TranslationResult> _translateChaptersMarkdownImpl({
  required AIService aiService,
  required List<String> chapterHtmlList,
  required List<GlossaryEntry> glossary,
  required String overallSummary,
  required List<String> priorChapterSummaries,
  List<String> chapterTitles = const [],
  CancelToken? cancelToken,
  double temperature = translationTemperature,
  int batchIndex = 0,
  int maxRetries = translationMaxRetries,
  int? contextLength,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) async {
  _throwIfCancelled(cancelToken);

  final prepared = PreparedBatch.fromPages(chapterHtmlList);
  if (prepared.nothingToTranslate) {
    return TranslationResult.fromOutput(
      _finishBatch(
        prepared,
        languages: languages,
        batchIndex: batchIndex,
        aiPages: const [],
        glossaryEntries: const [],
        relevantGlossary: const [],
      ),
    );
  }

  // Match the glossary against the Markdown, where ruby readings are
  // already flattened.
  final relevantGlossary = TranslationEngine.filterRelevantGlossary(
    japaneseText: prepared.sourceText,
    fullGlossary: glossary,
  );

  final systemPrompt = _buildMarkdownSystemPromptImpl(
    glossary: relevantGlossary,
    overallSummary: overallSummary,
    priorChapterSummaries: priorChapterSummaries,
    isMultiPage: prepared.isMultiPage,
    chapterTitles: chapterTitles,
    languages: languages,
  );

  BatchOutput? best;
  var inputTokens = 0;
  var outputTokens = 0;
  var cacheReadTokens = 0;
  String? retryNote;
  for (var attempt = 0; attempt <= maxRetries; attempt++) {
    _throwIfCancelled(cancelToken);
    final reply = await _requestBatchTranslation(
      aiService: aiService,
      prepared: prepared,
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
    final output = reply.object == null
        ? _failedBatch(
            prepared,
            batchIndex,
            reply.failure!,
            languages: languages,
          )
        : _finishBatch(
            prepared,
            languages: languages,
            batchIndex: batchIndex,
            aiPages: _markdownPagesFromObject(
              reply.object!,
              pageCount: prepared.sourcePages.length,
            ),
            glossaryEntries: _glossaryEntriesFromObject(reply.object!),
            relevantGlossary: relevantGlossary,
            stopReason: reply.stopReason,
          );
    if (best == null || output.errorCount < best.errorCount) best = output;
    if (!output.hasErrors) break;
    AppLogger().w(
      'Batch $batchIndex attempt ${attempt + 1} failed checks: '
      '${output.issues.where((i) => i.severity == IssueSeverity.error).map((i) => i.describe()).join('; ')}',
    );
    retryNote = _retryNote(output.issues);
  }

  return TranslationResult.fromOutput(
    best!,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
    cacheReadTokens: cacheReadTokens,
  );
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
class _BatchReply {
  final Map<String, dynamic>? object;
  final String? failure;
  final String? stopReason;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;

  const _BatchReply({
    this.object,
    this.failure,
    this.stopReason,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
  });
}

Future<_BatchReply> _requestBatchTranslation({
  required AIService aiService,
  required PreparedBatch prepared,
  required String systemPrompt,
  required String? retryNote,
  required CancelToken? cancelToken,
  required double temperature,
  int? contextLength,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) async {
  final note = retryNote == null ? '' : '\n\n$retryNote';
  final model = aiService.model;
  // The answer gets what the context length leaves after the prompt.
  final budget = BatchSizing.outputBudget(
    sourceChars: prepared.modelInput.length,
    contextLength: contextLength ?? defaultContextLength,
  );
  final maxTokens = contextLength == null
      ? budget
      : ContextPruner.outputRoom(
          limit: contextLength,
          promptTokens:
              ContextPruner.estimateText(systemPrompt) +
              ContextPruner.estimateText(prepared.modelInput) +
              ContextPruner.estimateText(note) +
              600,
          wanted: budget,
        );

  if (aiService.supportsToolCalls) {
    final tool = buildSubmitTranslationTool(
      isMultiPage: prepared.isMultiPage,
      pageKeys: prepared.pagesToSend.keys,
      languages: languages,
    );
    final ask = TranslationPrompts.named(
      'Translate the following content from Japanese to English and submit '
      'the result by calling the ${tool.name} tool.',
      languages,
    );
    final userPrompt = '$ask$note\n\n${prepared.modelInput}';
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
      final call = turn.toolCalls
          .where((c) => c.name == tool.name)
          .firstOrNull;
      final input = turn.inputTokens ?? estimatedInput;
      final output =
          turn.outputTokens ??
          TranslationEngine._countTokens(
            call == null ? turn.text : jsonEncode(call.arguments),
            model: model,
          );
      if (call != null) {
        AppLogger().d('AI TRANSLATION TOOL CALL: ${jsonEncode(call.arguments)}');
        return _BatchReply(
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
        return _BatchReply(
          object: fromText,
          stopReason: turn.stopReason,
          inputTokens: input,
          outputTokens: output,
        );
      }
      // No tool call and no JSON: ask again for plain JSON below.
      AppLogger().w('The model did not call ${tool.name}; asking for JSON text.');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      rethrow;
    } on mpa.ToolFailure catch (e) {
      // Usually a reply cut off while writing the arguments.
      AppLogger().w('Translation tool call failed: $e');
      return _BatchReply(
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
  final userPrompt = '$ask$note\n\n${prepared.modelInput}';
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
  return _BatchReply(
    object: object,
    failure: object == null ? 'No JSON answer found in the reply.' : null,
    inputTokens: inputTokens,
    outputTokens: outputTokens,
  );
}

BatchOutput _failedBatch(
  PreparedBatch prepared,
  int batchIndex,
  String why, {
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  final empty = _finishBatch(
    prepared,
    languages: languages,
    batchIndex: batchIndex,
    aiPages: const [],
    glossaryEntries: const [],
    relevantGlossary: const [],
  );
  return BatchOutput(
    document: empty.document,
    translatedHtml: empty.translatedHtml,
    glossaryEntries: const [],
    issues: [
      TranslationIssue(
        code: 'no_answer',
        severity: IssueSeverity.error,
        message: 'No usable translation: $why',
      ),
      ...empty.issues,
    ],
  );
}

String _retryNote(List<TranslationIssue> issues) {
  final errors = issues
      .where((i) => i.severity == IssueSeverity.error)
      .map((i) => '- ${i.describe()}')
      .join('\n');
  return 'A previous attempt at this batch was rejected:\n$errors\n'
      'Translate every page completely, keep every ⟦n⟧ paragraph marker and '
      'every {{IMG:N}} placeholder, '
      'and keep the answer short enough to finish.';
}

TranslationResult _parseMarkdownResponseImpl(
  String response, {
  List<GlossaryEntry> glossary = const [],
  bool isMultiPage = false,
  int pageCount = 1,
  List<String> originalMarkdownPages = const [],
}) {
  response = response.replaceAll(RegExp(thinkTagPattern, multiLine: true), '');
  try {
    final parsed = _extractBestMarkdownResponseObject(response);
    if (parsed == null) {
      throw const FormatException('No valid JSON object found in markdown response');
    }
    final prepared = PreparedBatch._(
      [
        for (var i = 0; i < pageCount; i++)
          i < originalMarkdownPages.length ? originalMarkdownPages[i] : '',
      ],
      [
        for (var i = 0; i < pageCount; i++)
          i < originalMarkdownPages.length ? originalMarkdownPages[i] : '',
      ],
      List.filled(pageCount, false),
    );
    return TranslationResult.fromOutput(
      _finishBatch(
        prepared,
        batchIndex: 0,
        aiPages: _markdownPagesFromObject(parsed, pageCount: pageCount),
        glossaryEntries: _glossaryEntriesFromObject(parsed),
        relevantGlossary: glossary,
      ),
    );
  } catch (e) {
    AppLogger().e('Failed to parse markdown response', error: e);
    return const TranslationResult(
      translatedHtml: '',
      footnotes: {},
      summary: '',
      glossaryEntries: [],
      untranslatedSpans: [],
    );
  }
}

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

