part of 'translation_repository.dart';

Future<List<TranslationBatch>> getBatchesForBookImpl(
  TranslationRepository repo,
  String bookId,
) async {
  return repo.db.batchesDao.getBatchesByBook(bookId);
}

Future<List<model.TranslationBatch>> getBatchesForBookWithChaptersImpl(
  TranslationRepository repo,
  String bookId,
) async {
  final batches = await repo.getBatchesForBook(bookId);
  final fullBatches = <model.TranslationBatch>[];

  for (final batch in batches) {
    final junctions = await repo.getJunctionsForBatch(batch.id);
    final dbChapters = await repo.getChaptersForBatch(batch.id);
    final chapterMap = {for (final ch in dbChapters) ch.id: ch};

    final translatableChapters = <TranslatableChapter>[];
    for (final junction in junctions) {
      final dbChapter = chapterMap[junction.chapterId];
      if (dbChapter == null) continue;

      List<String> imageRefs = [];
      try {
        imageRefs = List<String>.from(jsonDecode(dbChapter.imageRefs));
      } catch (_) {
        // Use empty image refs on malformed data.
      }

      translatableChapters.add(
        TranslatableChapter(
          id: 'chapter_${dbChapter.chapterIndex}',
          title: dbChapter.title,
          htmlContent: '',
          htmlPrefix: dbChapter.htmlPrefix,
          htmlSuffix: dbChapter.htmlSuffix,
          imageRefs: imageRefs,
          originalFilename: dbChapter.originalFilename,
          pageType: 'chapter',
          sourceHref: dbChapter.sourceHref,
        ),
      );
    }

    fullBatches.add(
      model.TranslationBatch(
        id: batch.batchIndex,
        label: 'Batch ${batch.batchIndex + 1}',
        pageIds: translatableChapters.map((ch) => ch.id).toList(),
        chapters: translatableChapters,
        pageCount: translatableChapters.length,
        approxContentLength: translatableChapters.fold<int>(
          0,
          (sum, ch) => sum + ch.htmlContent.length,
        ),
        batchType: batch.batchType,
      ),
    );
  }

  return fullBatches;
}

Future<TranslationBatch?> getBatchByBookAndIndexImpl(
  TranslationRepository repo,
  String bookId,
  int batchIndex,
) async {
  return repo.db.batchesDao.getBatchByBookAndIndex(bookId, batchIndex);
}

Future<TranslationBatch?> getBatchByIdImpl(
  TranslationRepository repo,
  int batchId,
) async {
  return repo.db.batchesDao.getBatch(batchId);
}

Future<List<Chapter>> getChaptersForBatchImpl(
  TranslationRepository repo,
  int batchId,
) async {
  return repo.db.chapterBatchJunctionDao.getChaptersForBatch(batchId);
}

Future<List<Chapter>> getTranslatedChaptersForBatchImpl(
  TranslationRepository repo,
  int batchId,
) async {
  return getChaptersForBatchImpl(repo, batchId);
}

Future<List<TranslationBatch>> getBatchesForChapterImpl(
  TranslationRepository repo,
  int chapterId,
) async {
  return repo.db.chapterBatchJunctionDao.getBatchesForChapter(chapterId);
}

Future<List<ChapterBatchJunctionData>> getJunctionsForBatchImpl(
  TranslationRepository repo,
  int batchId,
) async {
  return repo.db.chapterBatchJunctionDao.getJunctionsForBatch(batchId);
}

Future<List<ChapterBatchJunctionData>> getJunctionsForChapterImpl(
  TranslationRepository repo,
  int chapterId,
) async {
  return repo.db.chapterBatchJunctionDao.getJunctionsForChapter(chapterId);
}

Future<Map<String, dynamic>> getTranslationProgressImpl(
  TranslationRepository repo,
  String bookId,
) async {
  final totalBatches = await repo.db.batchesDao.getTotalBatchCount(bookId);
  final translatedBatches = await repo.db.batchesDao.getTranslatedBatchCount(bookId);
  final percentage =
      totalBatches > 0 ? (translatedBatches / totalBatches * 100).toInt() : 0;

  return {
    'total_batches': totalBatches,
    'translated_batches': translatedBatches,
    'percentage': percentage,
    'is_complete': totalBatches > 0 && translatedBatches == totalBatches,
  };
}

Future<bool> isChapterFullyTranslatedImpl(
  TranslationRepository repo,
  int chapterId,
) async {
  return repo.db.chapterBatchJunctionDao.isChapterFullyTranslated(chapterId);
}

Future<List<Chapter>> getChaptersByBookImpl(
  TranslationRepository repo,
  String bookId,
) async {
  return repo.db.chaptersDao.getChaptersByBook(bookId);
}

Future<Chapter?> getChapterByBookAndTitleImpl(
  TranslationRepository repo,
  String bookId,
  String title,
) async {
  return repo.db.chaptersDao.getChapterByBookAndTitle(bookId, title);
}

Future<Chapter?> getChapterByBookAndIndexImpl(
  TranslationRepository repo,
  String bookId,
  int chapterIndex,
) async {
  return repo.db.chaptersDao.getChapterByBookAndIndex(bookId, chapterIndex);
}

Future<Book?> getBookImpl(TranslationRepository repo, String bookId) async {
  return repo.db.booksDao.getBook(bookId);
}

Future<List<Book>> getAllBooksImpl(TranslationRepository repo) async {
  return repo.db.booksDao.getAllBooks();
}

Future<Map<String, String>?> getTranslatedMetadataImpl(
  TranslationRepository repo,
  String bookId,
) async {
  return repo.db.booksDao.getTranslatedMetadata(bookId);
}

Future<List<Chapter>> getTranslatedChaptersForBookImpl(
  TranslationRepository repo,
  String bookId,
) async {
  return getFullyTranslatedChaptersImpl(repo, bookId);
}

Future<BookMetadataData?> getBookMetadataImpl(
  TranslationRepository repo,
  String bookId,
) async {
  return repo.db.metadataDao.getBook(bookId);
}

Future<List<Map<String, dynamic>>> getAllBooksWithProgressImpl(
  TranslationRepository repo,
) async {
  final newBooks = await repo.db.booksDao.getAllBooks();
  final result = <Map<String, dynamic>>[];

  for (final book in newBooks) {
    final progress = await repo.getTranslationProgress(book.id);
    result.add({'book': book, 'progress': progress});
  }

  return result;
}

Future<int> getTranslatedCharacterCountImpl(
  TranslationRepository repo,
  String bookId,
) async {
  final batches = await repo.db.batchesDao.getBatchesByBook(bookId);
  return batches.fold<int>(
    0,
    (sum, batch) => sum + (batch.isTranslated ? batch.translatedText.length : 0),
  );
}

Stream<List<Chapter>> watchTranslatedChaptersImpl(
  TranslationRepository repo,
  String bookId,
) async* {
  final chaptersStream = repo.db.chaptersDao.watchChaptersByBook(bookId);
  final batchesStream = repo.db.batchesDao.watchAllBatches();
  final mergedStream = StreamGroup.merge([chaptersStream, batchesStream]);

  await for (final _ in mergedStream) {
    yield await getFullyTranslatedChaptersImpl(repo, bookId);
  }
}

Stream<List<TranslationBatch>> watchTranslatedBatchesImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo.db.batchesDao.watchTranslatedBatches(bookId);
}

Future<List<Chapter>> getFullyTranslatedChaptersImpl(
  TranslationRepository repo,
  String bookId,
) async {
  final allChapters = await repo.db.chaptersDao.getChaptersByBook(bookId);
  final translatedChapters = <Chapter>[];

  for (final chapter in allChapters) {
    final isFullyTranslated =
        await repo.db.chapterBatchJunctionDao.isChapterFullyTranslated(chapter.id);
    if (isFullyTranslated) {
      translatedChapters.add(chapter);
    }
  }

  return translatedChapters;
}
