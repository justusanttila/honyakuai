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
}) async {
  if (batch.id == 0 && batch.batchType == 'metadata') {
    final metadataTokens = await orchestrator.translateMetadataBatch(
      batch,
      bookId,
      bookMetadata,
      cancelToken,
      temperature: temperature,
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

  final chapterHtmlList = batchPageSeparatorRegex.hasMatch(dbBatch.originalText)
      ? dbBatch.originalText.split(batchPageSeparatorRegex)
      : [dbBatch.originalText];

  final batchTranslationResult = await TranslationEngine.translateChaptersMarkdown(
    aiService: orchestrator.aiService,
    chapterHtmlList: chapterHtmlList,
    glossary: glossary,
    overallSummary: overallSummary,
    priorChapterSummaries: priorChapterSummaries,
    chapterTitles: translatedChapterTitles,
    cancelToken: cancelToken,
    temperature: temperature,
  );

  if (batchTranslationResult.translatedHtml.isEmpty) {
    throw Exception('No translation result received');
  }

  final rawTranslated = batchTranslationResult.translatedHtml;
  final translatedParts = batchPageSeparatorRegex.hasMatch(rawTranslated)
      ? rawTranslated.split(batchPageSeparatorRegex)
      : rawTranslated.split('\n\n\n');

  final translatedTextParts = <String>[];
  final chapterResults = <ChapterTranslationResult>[];

  for (int i = 0; i < batchChapters.length; i++) {
    final originalChapter = batchChapters[i];
    final translatedHtml =
        batchChapters.length == 1 ? rawTranslated : (i < translatedParts.length ? translatedParts[i] : '');

    final (chapterIndex, _) = parseChapterPart(originalChapter.id);

    translatedTextParts.add(translatedHtml);

    chapterResults.add(
      ChapterTranslationResult(
        chapterIndex: chapterIndex ?? 0,
        title: originalChapter.title,
      ),
    );
  }

  final combinedTranslatedText = batchChapters.length == 1
      ? translatedTextParts.first
      : translatedTextParts.join(batchPageSeparator);

  final chapterTitlesJson = jsonEncode(batchChapters.map((ch) => ch.title).toList());

  final batchToUpdate = await orchestrator.translationRepository.getBatchByBookAndIndex(
    bookId,
    batch.batchIndex!,
  );
  if (batchToUpdate != null) {
    await orchestrator.translationRepository.saveTranslatedBatch(
      batchToUpdate.id,
      combinedTranslatedText,
      chapterTitles: chapterTitlesJson,
    );
  } else {
    AppLogger().w(
      'Could not find batch in database: bookId=$bookId, batchIndex=${batch.batchIndex}',
    );
  }

  if (batchTranslationResult.glossaryEntries.isNotEmpty) {
    try {
      final glossaryManager = ref.read(glossaryManagerProvider.notifier);
      for (final entry in batchTranslationResult.glossaryEntries) {
        await glossaryManager.addEntry(entry);
      }
      AppLogger().i(
        'Saved ${batchTranslationResult.glossaryEntries.length} AI-generated glossary entries',
      );
    } catch (e) {
      AppLogger().e('Failed to save AI-generated glossary entries', error: e);
    }
  }

  return BatchTranslationResult(
    batchId: batch.id,
    chapterResults: chapterResults,
    sentTokens: batchTranslationResult.inputTokens,
    receivedTokens: batchTranslationResult.outputTokens,
  );
}
