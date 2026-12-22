part of 'translation_repository.dart';

class _TranslationRepositoryResetService {
  final TranslationRepository _repo;

  const _TranslationRepositoryResetService(this._repo);

  Future<void> resetBatchTranslationById(int batchId) {
    return _repo.db.batchesDao.resetBatchTranslation(batchId);
  }

  Future<void> resetChapterTranslation(String bookId, int chapterIndex) async {
    await _repo.db.transaction(() async {
      final chapter = await _repo.db.chaptersDao.getChapterByBookAndIndex(
        bookId,
        chapterIndex,
      );
      if (chapter == null) {
        return;
      }

      final batches = await _repo.db.chapterBatchJunctionDao.getBatchesForChapter(
        chapter.id,
      );
      for (final batch in batches) {
        await _repo.db.batchesDao.resetBatchTranslation(batch.id);
      }
    });
  }

  Future<void> resetChaptersTranslation(
    String bookId,
    List<int> chapterIndices,
  ) async {
    await _repo.db.transaction(() async {
      for (final chapterIndex in chapterIndices) {
        final chapter = await _repo.db.chaptersDao.getChapterByBookAndIndex(
          bookId,
          chapterIndex,
        );
        if (chapter == null) {
          continue;
        }

        final batches = await _repo.db.chapterBatchJunctionDao.getBatchesForChapter(
          chapter.id,
        );
        for (final batch in batches) {
          await _repo.db.batchesDao.resetBatchTranslation(batch.id);
        }
      }
    });
  }

  Future<void> resetAllTranslations(String bookId) async {
    await _repo.db.transaction(() async {
      await _repo.db.batchesDao.resetBatchesByBook(bookId);

      final chapters = await _repo.db.chaptersDao.getChaptersByBook(bookId);
      for (final chapter in chapters) {
        await _repo.db.chaptersDao.updateTranslatedTitle(chapter.id, '');
      }

      await resetMetadataBatch(bookId);
    });
  }

  Future<void> resetMetadataBatch(String bookId) async {
    final metadataBatch = await _repo.getBatchByBookAndIndex(bookId, 0);
    if (metadataBatch != null && metadataBatch.batchType == 'metadata') {
      await _repo.db.batchesDao.resetBatchTranslation(metadataBatch.id);
    }
  }

  Future<void> resetMetadataTranslation(String bookId) async {
    await _repo.db.transaction(() async {
      await resetMetadataBatch(bookId);
      await _repo.db.booksDao.clearTranslatedDetails(bookId);

      final chapters = await _repo.db.chaptersDao.getChaptersByBook(bookId);
      for (final chapter in chapters) {
        await _repo.db.chaptersDao.updateTranslatedTitle(chapter.id, '');
      }
    });
  }
}

Future<void> resetBatchTranslationByIdImpl(
  TranslationRepository repo,
  int batchId,
) {
  return repo._resetService.resetBatchTranslationById(batchId);
}

Future<void> resetChapterTranslationImpl(
  TranslationRepository repo,
  String bookId,
  int chapterIndex,
) {
  return repo._resetService.resetChapterTranslation(bookId, chapterIndex);
}

Future<void> resetChaptersTranslationImpl(
  TranslationRepository repo,
  String bookId,
  List<int> chapterIndices,
) {
  return repo._resetService.resetChaptersTranslation(bookId, chapterIndices);
}

Future<void> resetAllTranslationsImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._resetService.resetAllTranslations(bookId);
}

Future<void> resetMetadataBatchImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._resetService.resetMetadataBatch(bookId);
}

Future<void> resetMetadataTranslationImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._resetService.resetMetadataTranslation(bookId);
}
