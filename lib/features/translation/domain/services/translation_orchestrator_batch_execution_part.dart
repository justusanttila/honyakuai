part of 'translation_orchestrator.dart';

Future<BatchTranslationResult> translateBatchImpl(
  TranslationOrchestrator orchestrator,
  Map<String, String> bookMetadata,
  TranslationBatch batch,
  List<GlossaryEntry> glossary,
  String bookId,
  String filePath,
  CancelToken? cancelToken,
  Ref ref, {
  double temperature = 0.3,
  /// The project whose glossary takes new terms; the open one when null.
  int? projectId,
}) async {
  final languages = await languagesOfBook(
    orchestrator.translationRepository.db,
    bookId,
    ref.read(targetLanguageProvider),
  );
  if (batch.id == 0 && batch.batchType == 'metadata') {
    final metadataTokens = await orchestrator.translateMetadataBatch(
      batch,
      bookId,
      bookMetadata,
      glossary,
      cancelToken,
      temperature: temperature,
      languages: languages,
    );
    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: [],
      sentTokens: metadataTokens.$1,
      receivedTokens: metadataTokens.$2,
    );
  }

  if (cancelToken?.isCancelled ?? false) {
    throw DioException(
      requestOptions: RequestOptions(path: ''),
      type: DioExceptionType.cancel,
    );
  }

  final dbBatch = await orchestrator.translationRepository.getBatchByBookAndIndex(
    bookId,
    batch.batchIndex!,
  );
  if (dbBatch != null && dbBatch.isTranslated) {
    AppLogger().i('Batch ${batch.label} is already translated, skipping.');
    return BatchTranslationResult(
      batchId: batch.id,
      chapterResults: [],
      sentTokens: 0,
      receivedTokens: 0,
    );
  }

  const overallSummary = '';
  const priorChapterSummaries = <String>[];

  final batchChapters = batch.chapters;

  if (batchChapters.isEmpty) {
    throw Exception('No chapters found for batch ${batch.id}');
  }

  final allChaptersDb = await orchestrator.translationRepository.getChaptersByBook(bookId);
  final translatedTitleByIndex = <int, String>{
    for (final ch in allChaptersDb)
      if (ch.translatedTitle.trim().isNotEmpty) ch.chapterIndex: ch.translatedTitle.trim(),
  };

  final batchChapterIndices = <int>{};
  for (final chapter in batchChapters) {
    final (chapterIndex, _) = parseChapterPart(chapter.id);
    if (chapterIndex != null) {
      batchChapterIndices.add(chapterIndex);
    }
  }

  final translatedChapterTitles = batchChapterIndices
      .map((index) => translatedTitleByIndex[index])
      .whereType<String>()
      .toList();

  final matchedByText = <String>{};
  final sourceBatchText = dbBatch!.originalText;
  for (final ch in allChaptersDb) {
    final translated = ch.translatedTitle.trim();
    final sourceTitle = ch.title.trim();
    if (translated.isEmpty || sourceTitle.isEmpty) continue;

    if (sourceBatchText.contains(sourceTitle)) {
      matchedByText.add(translated);
    }
  }

  for (final title in matchedByText) {
    if (!translatedChapterTitles.contains(title)) {
      translatedChapterTitles.add(title);
    }
  }

  final settings = ref.read(translationContextSettingsProvider);
  final useSession = settings.longContext && orchestrator.aiService.supportsToolCalls;

  final TranslationResult batchTranslationResult;
  if (useSession) {
    batchTranslationResult = await TranslationSessionService(
      aiService: orchestrator.aiService,
      db: orchestrator.translationRepository.db,
    ).translateBatch(
      bookId: bookId,
      batchIndex: batch.batchIndex!,
      batchText: dbBatch.originalText,
      glossary: glossary,
      settings: settings,
      chapterTitles: translatedChapterTitles,
      cancelToken: cancelToken,
      temperature: temperature,
      languages: languages,
    );
  } else {
    final chapterHtmlList = batchPageSeparatorRegex.hasMatch(dbBatch.originalText)
        ? dbBatch.originalText.split(batchPageSeparatorRegex)
        : [dbBatch.originalText];
    batchTranslationResult = await TranslationEngine.translateChaptersMarkdown(
      aiService: orchestrator.aiService,
      chapterHtmlList: chapterHtmlList,
      glossary: glossary,
      overallSummary: overallSummary,
      priorChapterSummaries: priorChapterSummaries,
      chapterTitles: translatedChapterTitles,
      cancelToken: cancelToken,
      temperature: temperature,
      batchIndex: batch.batchIndex!,
      contextLength: settings.contextLength,
      languages: languages,
    );
  }

  final output = batchTranslationResult.output;
  if (output == null && batchTranslationResult.translatedHtml.isEmpty) {
    throw Exception('No translation result received');
  }

  final chapterResults = <ChapterTranslationResult>[
    for (final chapter in batchChapters)
      ChapterTranslationResult(
        chapterIndex: parseChapterPart(chapter.id).$1 ?? 0,
        title: chapter.title,
      ),
  ];

  final chapterTitlesJson = jsonEncode(batchChapters.map((ch) => ch.title).toList());

  if (output != null) {
    await orchestrator.translationRepository.db.batchesDao.saveReviewedTranslation(
      dbBatch.id,
      translatedText: output.translatedHtml,
      sourceMarkdown: BatchDocument.encodePages(output.document.sourcePages),
      translatedMarkdown: BatchDocument.encodePages(output.document.translatedPages),
      reviewStatus: output.status,
      issues: TranslationIssue.encodeList(output.issues),
      isTranslated: !output.hasErrors,
      chapterTitles: chapterTitlesJson,
    );
  } else {
    await orchestrator.translationRepository.saveTranslatedBatch(
      dbBatch.id,
      batchTranslationResult.translatedHtml,
      chapterTitles: chapterTitlesJson,
    );
  }

  // A rejected answer's terms may be as wrong as the answer itself.
  final answerAccepted = output == null || !output.hasErrors;
  if (answerAccepted && batchTranslationResult.glossaryEntries.isNotEmpty) {
    try {
      final glossaryManager = ref.read(glossaryManagerProvider.notifier);
      // `glossary` is the same List instance across all batches.
      final existingTerms = glossary.map((e) => e.term).toSet();
      int saved = 0;
      final incomingByTerm = <String, GlossaryEntry>{};
      for (final entry in batchTranslationResult.glossaryEntries) {
        if (entry.term.trim().isEmpty) continue;
        final existing = incomingByTerm[entry.term];
        if (existing == null ||
            _hasMoreGlossaryInfo(existing: existing, incoming: entry)) {
          incomingByTerm[entry.term] = entry;
        }
      }

      for (final entry in incomingByTerm.values) {
        if (entry.term.isEmpty) continue;

        // Existing term: its English stays as it is (it may be one typed by
        // hand, and earlier batches already use it); the model may only
        // add notes. A different English it suggests is logged.
        if (existingTerms.contains(entry.term)) {
          final idx = glossary.indexWhere((e) => e.term == entry.term);
          if (idx >= 0) {
            final existing = glossary[idx];
            final mergedNotes = _mergeGlossaryNotes(existing.notes, entry.notes);
            if (entry.preferredEnglish.trim().isNotEmpty &&
                _normalizeGlossaryText(existing.preferredEnglish) !=
                    _normalizeGlossaryText(entry.preferredEnglish)) {
              AppLogger().i(
                'Glossary: kept "${existing.term}" → '
                '"${existing.preferredEnglish}"; the model suggested '
                '"${entry.preferredEnglish}".',
              );
            }
            final notesChanged =
                _normalizeGlossaryText(existing.notes) != _normalizeGlossaryText(mergedNotes);

            if (notesChanged && existing.id != null) {
              final updated = GlossaryEntry(
                id: existing.id,
                term: existing.term,
                preferredEnglish: existing.preferredEnglish,
                reading: existing.reading,
                partOfSpeech: existing.partOfSpeech,
                notes: mergedNotes,
                priority: existing.priority,
                aliases: existing.aliases,
                lastSeenChapter: existing.lastSeenChapter,
                isSystem: existing.isSystem,
              );
              await glossaryManager.updateEntry(existing.id!, updated);
              glossary[idx] = updated;
              saved++;
              AppLogger().d('Glossary: updated existing term "${entry.term}"');
            }
          }
          continue;
        }

        // New entry is a partial name already covered by an existing full
        // ・-separated name  (e.g. "野中" while "野中・柚希" is known) – skip.
        if (_isSubsumedByFullName(entry.term, existingTerms)) continue;

        // New entry is a full ・-name that supersedes an existing partial
        // entry (e.g. "野中・柚希" while "野中" is known) – upgrade in place.
        // Only when the full name keeps the partial's English: otherwise the
        // model would rename a name already in use.
        final partial = _findPartialToUpgrade(entry.term, glossary);
        if (partial != null &&
            partial.id != null &&
            _normalizeGlossaryText(entry.preferredEnglish).contains(
              _normalizeGlossaryText(partial.preferredEnglish),
            )) {
          final upgraded = GlossaryEntry(
            id: partial.id,
            term: entry.term,
            preferredEnglish: entry.preferredEnglish,
            reading: partial.reading,
            partOfSpeech: partial.partOfSpeech,
            notes: _mergeGlossaryNotes(partial.notes, entry.notes),
            priority: partial.priority > entry.priority ? partial.priority : entry.priority,
            aliases: partial.aliases,
            lastSeenChapter: partial.lastSeenChapter,
            isSystem: partial.isSystem,
          );
          await glossaryManager.updateEntry(partial.id!, upgraded);
          existingTerms.remove(partial.term);
          existingTerms.add(entry.term);
          final idx = glossary.indexWhere((e) => e.term == partial.term);
          if (idx >= 0) glossary[idx] = upgraded;
          AppLogger().d(
            'Glossary: upgraded "${partial.term}" → "${entry.term}"',
          );
        } else {
          await glossaryManager.addEntry(entry, projectId: projectId);
          existingTerms.add(entry.term);
          glossary.add(entry);
        }
        saved++;
      }
      if (saved > 0) {
        AppLogger().i('Saved $saved new AI-generated glossary entries');
      }
    } catch (e) {
      AppLogger().e('Failed to save AI-generated glossary entries', error: e);
    }
  }

  if (output != null && output.hasErrors) {
    throw BatchChecksFailedException(
      batchLabel: batch.label,
      issues: output.issues.where((i) => i.severity == IssueSeverity.error).toList(),
      sentTokens: batchTranslationResult.inputTokens,
      receivedTokens: batchTranslationResult.outputTokens,
    );
  }

  return BatchTranslationResult(
    batchId: batch.id,
    chapterResults: chapterResults,
    sentTokens: batchTranslationResult.inputTokens,
    receivedTokens: batchTranslationResult.outputTokens,
  );
}

String _normalizeGlossaryText(String? value) {
  return (value ?? '').trim().toLowerCase();
}

String? _mergeGlossaryNotes(String? existingNotes, String? incomingNotes) {
  final existing = existingNotes?.trim() ?? '';
  final incoming = incomingNotes?.trim() ?? '';

  if (incoming.isEmpty) return existing.isEmpty ? null : existing;
  if (existing.isEmpty) return incoming;
  if (_normalizeGlossaryText(existing) == _normalizeGlossaryText(incoming)) {
    return existing;
  }

  if (_normalizeGlossaryText(existing).contains(_normalizeGlossaryText(incoming))) {
    return existing;
  }
  if (_normalizeGlossaryText(incoming).contains(_normalizeGlossaryText(existing))) {
    return incoming;
  }

  return '$existing; $incoming';
}

bool _hasMoreGlossaryInfo({
  required GlossaryEntry existing,
  required GlossaryEntry incoming,
}) {
  final existingPreferred = _normalizeGlossaryText(existing.preferredEnglish);
  final incomingPreferred = _normalizeGlossaryText(incoming.preferredEnglish);
  final existingNotes = _normalizeGlossaryText(existing.notes);
  final incomingNotes = _normalizeGlossaryText(incoming.notes);

  if (incomingPreferred != existingPreferred && incomingPreferred.isNotEmpty) {
    return true;
  }
  if (incomingNotes.length > existingNotes.length) {
    return true;
  }
  return false;
}

/// Returns true when [term] is already covered by an existing ・-separated
/// full-name entry in [existingTerms].
/// Example: "野中" is subsumed by "野中・柚希".
bool _isSubsumedByFullName(String term, Iterable<String> existingTerms) {
  for (final existing in existingTerms) {
    if (existing.contains('・') && existing.split('・').contains(term)) {
      return true;
    }
  }
  return false;
}

/// If [newTerm] is a ・-separated full name and one of its parts exactly
/// matches an existing partial entry in [glossary], returns that entry.
/// Example: newTerm="野中・柚希" finds existing entry with term="野中".
GlossaryEntry? _findPartialToUpgrade(
  String newTerm,
  List<GlossaryEntry> glossary,
) {
  if (!newTerm.contains('・')) return null;
  final parts = newTerm.split('・');
  for (final existing in glossary) {
    if (existing.term.isNotEmpty && parts.contains(existing.term)) {
      return existing;
    }
  }
  return null;
}
