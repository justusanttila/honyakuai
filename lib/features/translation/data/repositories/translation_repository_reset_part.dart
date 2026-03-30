part of 'translation_repository.dart';

Future<void> resetBatchTranslationByIdImpl(
  TranslationRepository repo,
  int batchId,
) async {
  await repo.db.batchesDao.resetBatchTranslation(batchId);
}

Future<void> resetChapterTranslationImpl(
  TranslationRepository repo,
  String bookId,
  int chapterIndex,
) async {
  await repo.db.transaction(() async {
    final chapter = await repo.db.chaptersDao.getChapterByBookAndIndex(
      bookId,
      chapterIndex,
    );
    if (chapter == null) return;

    final batches = await repo.db.chapterBatchJunctionDao.getBatchesForChapter(chapter.id);
    for (final batch in batches) {
      await repo.db.batchesDao.resetBatchTranslation(batch.id);
    }
  });
}

Future<void> resetChaptersTranslationImpl(
  TranslationRepository repo,
  String bookId,
  List<int> chapterIndices,
) async {
  await repo.db.transaction(() async {
    for (final chapterIndex in chapterIndices) {
      final chapter = await repo.db.chaptersDao.getChapterByBookAndIndex(
        bookId,
        chapterIndex,
      );
      if (chapter == null) continue;

      final batches = await repo.db.chapterBatchJunctionDao.getBatchesForChapter(chapter.id);
      for (final batch in batches) {
        await repo.db.batchesDao.resetBatchTranslation(batch.id);
      }
    }
  });
}

Future<void> resetAllTranslationsImpl(
  TranslationRepository repo,
  String bookId,
) async {
  await repo.db.transaction(() async {
    await repo.db.batchesDao.resetBatchesByBook(bookId);

    final chapters = await repo.db.chaptersDao.getChaptersByBook(bookId);
    for (final chapter in chapters) {
      await repo.db.chaptersDao.updateTranslatedTitle(chapter.id, '');
    }

    await resetMetadataBatchImpl(repo, bookId);
  });
}

Future<void> resetMetadataBatchImpl(
  TranslationRepository repo,
  String bookId,
) async {
  final metadataBatch = await repo.getBatchByBookAndIndex(bookId, 0);
  if (metadataBatch != null && metadataBatch.batchType == 'metadata') {
    await repo.db.batchesDao.resetBatchTranslation(metadataBatch.id);
  }
}

Future<void> resetMetadataTranslationImpl(
  TranslationRepository repo,
  String bookId,
) async {
  await repo.db.transaction(() async {
    await resetMetadataBatchImpl(repo, bookId);

    final chapters = await repo.db.chaptersDao.getChaptersByBook(bookId);
    for (final chapter in chapters) {
      await repo.db.chaptersDao.updateTranslatedTitle(chapter.id, '');
    }
  });
}
