part of 'translation_orchestrator.dart';

Future<Map<int, int>> saveChaptersToDatabaseImpl(
  TranslationOrchestrator orchestrator, {
  required String bookId,
  required List<dynamic> chapters,
  required Map<String, String> bookMetadata,
}) async {
  await orchestrator.translationRepository.saveBook(
    bookId: bookId,
    title: bookMetadata['title']!,
    author: bookMetadata['author'],
    language: 'ja',
    epubPath: null,
    yamlPath: null,
  );

  final chapterIdMap = <int, int>{};

  for (int i = 0; i < chapters.length; i++) {
    final chapter = chapters[i] as TranslatableChapter;
    final (parsedChapterIndex, _) = parseChapterPart(chapter.id);
    final chapterIndex = parsedChapterIndex ?? i;

    final chapterId = await orchestrator.translationRepository.saveChapter(
      bookId: bookId,
      chapterIndex: chapterIndex,
      title: chapter.title,
      originalContent: chapter.htmlContent,
      htmlPrefix: chapter.htmlPrefix,
      htmlSuffix: chapter.htmlSuffix,
      sourceHref: chapter.sourceHref,
      originalFilename: chapter.originalFilename,
      imageRefs: chapter.imageRefs,
    );

    chapterIdMap[chapterIndex] = chapterId;
  }

  return chapterIdMap;
}

Future<void> saveBatchesToDatabaseImpl(
  TranslationOrchestrator orchestrator, {
  required String bookId,
  required List<TranslationBatch> batches,
  required Map<int, int> chapterIdMap,
}) async {
  final existingBatches =
      await orchestrator.translationRepository.getBatchesForBook(bookId);
  if (existingBatches.isNotEmpty) {
    return;
  }

  for (int batchIdx = 0; batchIdx < batches.length; batchIdx++) {
    final batch = batches[batchIdx];

    final originalText =
        batch.chapters.map((c) => c.htmlContent).join(batchPageSeparator);

    final batchId = await orchestrator.translationRepository.saveBatch(
      bookId: bookId,
      batchIndex: batchIdx,
      batchType: batch.batchType,
      originalText: originalText,
      translatedText: '',
      isTranslated: false,
    );

    for (int seqIdx = 0; seqIdx < batch.chapters.length; seqIdx++) {
      final chapterInBatch = batch.chapters[seqIdx];
      final (chapterIndex, partNumber) = parseChapterPart(chapterInBatch.id);
      if (chapterIndex == null) continue;

      final chapterId = chapterIdMap[chapterIndex];
      if (chapterId == null) {
        AppLogger().w('Could not find chapter ID for chapter index $chapterIndex');
        continue;
      }

      await orchestrator.translationRepository.linkChapterToBatch(
        chapterId,
        batchId,
        seqIdx,
        partNumber,
      );
    }
  }
}
