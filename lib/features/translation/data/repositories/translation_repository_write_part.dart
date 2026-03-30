part of 'translation_repository.dart';

Future<void> saveBookImpl(
  TranslationRepository repo, {
  required String bookId,
  required String title,
  String? author,
  required String language,
  String? epubPath,
  String? yamlPath,
}) async {
  final book = BooksCompanion.insert(
    id: bookId,
    title: title,
    author: Value(author),
    language: language,
    epubPath: Value(epubPath),
    yamlPath: Value(yamlPath),
    createdAt: DateTime.now(),
    lastAccessedAt: DateTime.now(),
  );

  await repo.db.booksDao.upsertBook(book);
}

Future<int> saveChapterImpl(
  TranslationRepository repo, {
  required String bookId,
  required int chapterIndex,
  required String title,
  required String translatedTitle,
  required String originalContent,
  required String htmlPrefix,
  required String htmlSuffix,
  required String sourceHref,
  String? originalFilename,
  required List<String> imageRefs,
}) async {
  final existing = await repo.db.chaptersDao.getChapterByBookAndIndex(
    bookId,
    chapterIndex,
  );
  if (existing != null) {
    return existing.id;
  }

  final chapter = ChaptersCompanion.insert(
    bookId: bookId,
    chapterIndex: chapterIndex,
    title: title,
    translatedTitle: translatedTitle,
    htmlPrefix: htmlPrefix,
    htmlSuffix: htmlSuffix,
    sourceHref: sourceHref,
    originalFilename: Value(originalFilename),
    imageRefs: jsonEncode(imageRefs),
  );

  return repo.db.chaptersDao.insertChapter(chapter);
}

Future<int> saveBatchImpl(
  TranslationRepository repo, {
  required String bookId,
  required int batchIndex,
  required String batchType,
  required String originalText,
  required String translatedText,
  required bool isTranslated,
}) async {
  final batch = BatchesCompanion.insert(
    bookId: bookId,
    batchIndex: batchIndex,
    batchType: batchType,
    originalText: originalText,
    translatedText: translatedText,
    isTranslated: Value(isTranslated),
    translatedAt: Value(isTranslated ? DateTime.now() : null),
    isExported: const Value(false),
  );

  return repo.db.batchesDao.insertBatch(batch);
}

Future<void> linkChapterToBatchImpl(
  TranslationRepository repo,
  int chapterId,
  int batchId,
  int sequenceOrder,
  int? partNumber,
) async {
  final junction = ChapterBatchJunctionCompanion.insert(
    chapterId: chapterId,
    batchId: batchId,
    sequenceOrder: sequenceOrder,
    partNumber: Value(partNumber),
  );

  await repo.db.chapterBatchJunctionDao.insertJunction(junction);
}

Future<void> saveTranslatedBatchImpl(
  TranslationRepository repo,
  int batchId,
  String translatedText, {
  String summary = '',
  String chapterTitles = '[]',
}) async {
  await repo.db.batchesDao.markBatchAsTranslated(
    batchId,
    translatedText,
    summary: summary,
    chapterTitles: chapterTitles,
  );
}

Future<void> updateChapterTranslatedTitleImpl(
  TranslationRepository repo,
  int chapterId,
  String translatedTitle,
) async {
  await repo.db.chaptersDao.updateTranslatedTitle(chapterId, translatedTitle);
}

Future<void> updateChapterTranslatedHtmlImpl(
  TranslationRepository repo,
  int chapterId,
  String html,
) async {
  await repo.db.chaptersDao.updateTranslatedHtml(chapterId, html);
}

Future<void> updateTranslatedMetadataImpl(
  TranslationRepository repo,
  String bookId,
  String translatedTitle,
  String translatedAuthor,
) async {
  await repo.db.booksDao.updateTranslatedMetadata(
    bookId,
    translatedTitle,
    translatedAuthor,
  );
}

Future<void> markBatchAsTranslatedImpl(
  TranslationRepository repo,
  int batchId,
  String translatedText,
) async {
  await repo.db.batchesDao.markBatchAsTranslated(batchId, translatedText);
}

Future<void> markBatchesAsExportedImpl(
  TranslationRepository repo,
  List<int> batchIds,
) async {
  await repo.db.batchesDao.markBatchesAsExported(batchIds);
}

Future<void> deleteBookImpl(TranslationRepository repo, String bookId) async {
  try {
    await repo.db.chapterBatchJunctionDao.deleteJunctionsByBook(bookId);
    await repo.db.chaptersDao.deleteChaptersByBook(bookId);
    await repo.db.batchesDao.deleteBatchesByBook(bookId);

    try {
      await repo.db.metadataDao.deleteBook(bookId);
    } catch (_) {
      // Ignore if old table does not exist.
    }

    await repo.db.booksDao.deleteBook(bookId);
    await repo.db.glossaryDao.deleteAllUserEntries();
  } catch (e) {
    AppLogger().e('Error deleting book $bookId: $e');
    rethrow;
  }
}

Future<void> saveBookMetadataImpl(
  TranslationRepository repo, {
  required String bookId,
  required String title,
  String? author,
  required String language,
  required int totalChapters,
  String? epubPath,
  String? yamlPath,
}) async {
  final book = BookMetadataCompanion.insert(
    id: bookId,
    title: title,
    author: Value(author),
    language: language,
    totalChapters: totalChapters,
    epubPath: Value(epubPath),
    yamlPath: Value(yamlPath),
    createdAt: DateTime.now(),
    lastAccessedAt: DateTime.now(),
  );

  await repo.db.metadataDao.upsertBookMetadata(book);
}
