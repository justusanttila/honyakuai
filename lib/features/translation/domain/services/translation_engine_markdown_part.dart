part of 'translation_engine.dart';

String _buildMarkdownSystemPromptImpl({
  required List<GlossaryEntry> glossary,
  required String overallSummary,
  required List<String> priorChapterSummaries,
  required bool isMultiPage,
  List<String> chapterTitles = const [],
}) {
  final regularEntries = glossary.where((g) => g.term.isNotEmpty).toList();
  final englishOnlySuggestions = glossary.where((g) => g.term.isEmpty).toList();

  final glossaryLines = regularEntries
      .map((g) =>
        '${g.term} → ${g.preferredEnglish}${g.notes != null ? ' (${g.notes})' : ''}')
      .join('\n');

  final englishSuggestions = englishOnlySuggestions.isNotEmpty
      ? englishSuggestionsTemplate.replaceFirst(
          r'$englishOnlySuggestions',
          englishOnlySuggestions.map((g) => g.preferredEnglish).join(', '),
        )
      : '';

  final chapterTitlesSection = chapterTitles.isNotEmpty
      ? chapterTitlesSectionTemplate.replaceFirst(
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

  return markdownTranslationSystemPromptTemplate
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
}) async {
  if (cancelToken?.isCancelled ?? false) {
    throw DioException(
      requestOptions: RequestOptions(path: ''),
      type: DioExceptionType.cancel,
    );
  }

  final markdownPages = chapterHtmlList
      .map(
        (html) => MarkdownConverter.htmlToMarkdown(
          TranslationEngine._convertCornerBracketsToAngleBracketEntities(
            html.replaceAll('\r', ''),
          ),
        ),
      )
      .toList();

  final preserveOriginalPage = List<bool>.filled(chapterHtmlList.length, false);
  for (int i = 0; i < chapterHtmlList.length; i++) {
    final originalHtml = chapterHtmlList[i];
    final md = i < markdownPages.length ? markdownPages[i] : '';
    if (HtmlProcessor.isImageOnlyContent(originalHtml) || md.trim().isEmpty) {
      preserveOriginalPage[i] = true;
    }
  }

  final nonEmptyPages = <String, String>{};
  for (int i = 0; i < markdownPages.length; i++) {
    if (preserveOriginalPage[i]) continue;
    final md = markdownPages[i].trim();
    if (md.isNotEmpty) {
      nonEmptyPages['p$i'] = markdownPages[i];
    }
  }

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

  // Use markdown-converted source for glossary matching because ruby
  // annotations are already flattened there.
  final batchJapaneseText = markdownPages.join(' ');
  final relevantGlossary = TranslationEngine.filterRelevantGlossary(
    japaneseText: batchJapaneseText,
    fullGlossary: glossary,
  );

  final isMultiPage = markdownPages.length > 1;

  final systemPrompt = _buildMarkdownSystemPromptImpl(
    glossary: relevantGlossary,
    overallSummary: overallSummary,
    priorChapterSummaries: priorChapterSummaries,
    isMultiPage: isMultiPage,
    chapterTitles: chapterTitles,
  );

  final String userContent;
  if (isMultiPage) {
    userContent = jsonEncode({'pages': nonEmptyPages});
  } else {
    userContent = jsonEncode({'content': nonEmptyPages['p0'] ?? ''});
  }

  final userPrompt =
      'Translate the following content from Japanese to English. Return ONLY valid JSON.\n\n$userContent';
  final toolUserPrompt =
      'Translate the following content from Japanese to English and submit '
      'the result by calling the $submitTranslationToolName tool.\n\n$userContent';

  List<Map<String, String>> messagesFor(String prompt) => [
        {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': prompt},
      ];

  TranslationResult? parsed;
  var inputTokenCount = 0;
  var outputTokenCount = 0;

  if (aiService.supportsToolCalls) {
    final tool = buildSubmitTranslationTool(
      isMultiPage: isMultiPage,
      pageKeys: nonEmptyPages.keys,
    );
    try {
      inputTokenCount =
          TranslationEngine._countTokens(systemPrompt, model: aiService.model) +
              TranslationEngine._countTokens(toolUserPrompt, model: aiService.model);
      final args = await aiService.generateWithToolCall(
        messages: messagesFor(toolUserPrompt),
        toolName: tool.name,
        toolDescription: tool.description,
        inputSchema: tool.inputSchema,
        maxTokens: translationMaxTokens,
        temperature: temperature,
        cancelToken: cancelToken,
      );
      outputTokenCount = TranslationEngine._countTokens(
        jsonEncode(args),
        model: aiService.model,
      );
      AppLogger().d('AI TRANSLATION TOOL CALL: ${jsonEncode(args)}');
      parsed = _translationResultFromObject(
        args,
        glossary: relevantGlossary,
        isMultiPage: isMultiPage,
        pageCount: markdownPages.length,
        originalMarkdownPages: markdownPages,
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      AppLogger().w('Translation tool call failed, falling back to text: $e');
    } catch (e) {
      AppLogger().w('Translation tool call failed, falling back to text: $e');
    }
  }

  if (parsed == null) {
    inputTokenCount =
        TranslationEngine._countTokens(systemPrompt, model: aiService.model) +
            TranslationEngine._countTokens(userPrompt, model: aiService.model);
    final stream = aiService.generateCompletionStream(
      messages: messagesFor(userPrompt),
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
    outputTokenCount =
        TranslationEngine._countTokens(completeResponse, model: aiService.model);
    AppLogger().d('COMPLETE AI MARKDOWN RESPONSE: $completeResponse');

    parsed = _parseMarkdownResponseImpl(
      completeResponse,
      glossary: relevantGlossary,
      isMultiPage: isMultiPage,
      pageCount: markdownPages.length,
      originalMarkdownPages: markdownPages,
    );
  }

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

TranslationResult _parseMarkdownResponseImpl(
  String response, {
  List<GlossaryEntry> glossary = const [],
  bool isMultiPage = false,
  int pageCount = 1,
  List<String> originalMarkdownPages = const [],
}) {
  response = response.replaceAll(RegExp(thinkTagPattern, multiLine: true), '');

  response = response.replaceAllMapped(
    RegExp(r'"([A-Za-z_][A-Za-z0-9_]*)\s*:"'),
    (m) => '"${m.group(1)}":',
  );

  response = _normalizeMalformedJsonEscapes(response);

  try {
    final parsed = _extractBestMarkdownResponseObject(response);
    if (parsed == null) {
      throw Exception('No valid JSON object found in markdown response');
    }
    return _translationResultFromObject(
      parsed,
      glossary: glossary,
      isMultiPage: isMultiPage,
      pageCount: pageCount,
      originalMarkdownPages: originalMarkdownPages,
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

/// Turns a decoded response object (from a tool call or from text) into a
/// [TranslationResult]. Throws when the object has no usable content.
TranslationResult _translationResultFromObject(
  Map<String, dynamic> parsed, {
  List<GlossaryEntry> glossary = const [],
  bool isMultiPage = false,
  int pageCount = 1,
  List<String> originalMarkdownPages = const [],
}) {
  const batchSummary = '';

  final glossaryEntries = <GlossaryEntry>[];
  final rawGlossaryEntries = parsed['glossary_entries'];
  if (rawGlossaryEntries is List) {
    for (final entry in rawGlossaryEntries) {
      if (entry is Map) {
        final term = entry['term'] as String?;
        var preferredEn = entry['preferred_en'] as String?;
        var notes = entry['notes'] as String?;
        if (term != null && preferredEn != null) {
          final parenMatch = RegExp(notesExtractPattern).firstMatch(preferredEn);
          if (parenMatch != null) {
            preferredEn = parenMatch.group(1)!.trim();
            final extractedNotes = parenMatch.group(2)!.trim();
            notes = notes?.isNotEmpty == true
                ? '$notes; $extractedNotes'
                : extractedNotes;
          }
          glossaryEntries.add(
            GlossaryEntry(
              term: term,
              preferredEnglish: preferredEn,
              notes: notes,
              priority: defaultGlossaryPriority,
            ),
          );
        }
      }
    }
  } else if (rawGlossaryEntries == null ||
      (rawGlossaryEntries is String && rawGlossaryEntries.trim().isEmpty)) {
    // Accept absent/empty glossary payloads.
  } else {
    AppLogger().w(
      'Ignoring invalid glossary_entries payload type: '
      '${rawGlossaryEntries.runtimeType}',
    );
  }

  String combinedXhtml;

  final pagesField = _extractPagesLikeField(parsed);
  final contentField = _extractContentLikeField(parsed);

  if (pagesField != null) {
    final pagesMap = pagesField;
    final xhtmlPages = <String>[];
    for (int i = 0; i < pageCount; i++) {
      final fromAi =
          _normalizeEscapedNewlines((pagesMap['p$i'] as String?) ?? '').trim();
      final fallback = i < originalMarkdownPages.length ? originalMarkdownPages[i] : '';
      var md = fromAi.isNotEmpty ? fromAi : fallback;
      md = TranslationEngine._normalizeQuotes(md);
      md = _normalizeModelMarkdownArtifacts(md);
      md = HtmlProcessor.repairImagePlaceholders(md);
      xhtmlPages.add(MarkdownConverter.markdownToXhtml(md));
    }
    combinedXhtml = pageCount == 1
        ? xhtmlPages[0]
        : xhtmlPages.join(batchPageSeparator);
  } else if (contentField is String) {
    var md = _normalizeEscapedNewlines(contentField);
    if (md.trim().isEmpty && originalMarkdownPages.isNotEmpty) {
      md = originalMarkdownPages.first;
    }
    md = TranslationEngine._normalizeQuotes(md);
    md = _normalizeModelMarkdownArtifacts(md);
    md = HtmlProcessor.repairImagePlaceholders(md);
    if (isMultiPage && batchPageSeparatorRegex.hasMatch(md)) {
      final parts = md.split(batchPageSeparatorRegex);
      combinedXhtml = parts
          .map(
            (part) => MarkdownConverter.markdownToXhtml(
              _normalizeModelMarkdownArtifacts(
                TranslationEngine._normalizeQuotes(part),
              ),
            ),
          )
          .join(batchPageSeparator);
    } else {
      combinedXhtml = MarkdownConverter.markdownToXhtml(md);
    }
  } else {
    throw Exception('No "content" or "pages" field in markdown response');
  }

  if (glossary.isNotEmpty) {
    combinedXhtml = GlossaryMatcher.fixCapitalizationInTranslation(
      combinedXhtml,
      glossary,
    );
  }

  final untranslatedSpans = TranslationEngine.findJapaneseSpans(combinedXhtml);

  return TranslationResult(
    translatedHtml: combinedXhtml,
    footnotes: const {},
    summary: batchSummary,
    glossaryEntries: glossaryEntries,
    untranslatedSpans: untranslatedSpans,
  );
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

String _normalizeModelMarkdownArtifacts(String text) {
  var normalized = text.replaceAll(r'\"', '"');
  normalized = _escapeRawAngleBracketsPreservingPageSeparators(normalized);
  return normalized;
}

String _escapeRawAngleBracketsPreservingPageSeparators(String text) {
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
