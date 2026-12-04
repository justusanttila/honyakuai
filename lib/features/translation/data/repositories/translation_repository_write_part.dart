part of 'translation_repository.dart';

const String _batchPageSeparator = '\n\n<!-- PAGE_SEPARATOR -->\n\n';

class _TranslationRepositoryWriteService {
  final TranslationRepository _repo;

  const _TranslationRepositoryWriteService(this._repo);

  Future<void> saveBook({
    required String bookId,
    required String title,
    String? author,
    required String language,
    String? epubPath,
    String? yamlPath,
  }) async {
    final existing = await _repo.db.booksDao.getBook(bookId);
    final book = BooksCompanion.insert(
      id: bookId,
      title: title,
      author: Value(author),
      // A book keeps the language it was added with (detected, or chosen
      // by hand); only a new row takes [language].
      language: existing?.language ?? language,
      // Storing the chapters passes no path; the one the book was added
      // with stays.
      epubPath: Value(epubPath ?? existing?.epubPath),
      yamlPath: Value(yamlPath),
      translatedTitle: Value(existing?.translatedTitle),
      translatedAuthor: Value(existing?.translatedAuthor),
      createdAt: DateTime.now(),
      lastAccessedAt: DateTime.now(),
    );

    await _repo.db.booksDao.upsertBook(book);
  }

  Future<int> saveChapter({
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
    final existing = await _repo.db.chaptersDao.getChapterByBookAndIndex(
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

    return _repo.db.chaptersDao.insertChapter(chapter);
  }

  Future<Map<int, int>> saveChaptersBulk({
    required String bookId,
    required List<TranslatableChapter> chapters,
    required Map<String, String> bookMetadata,
  }) async {
    await saveBook(
      bookId: bookId,
      title: bookMetadata['title']!,
      author: bookMetadata['author'],
      language: Languages.unknown,
      epubPath: null,
      yamlPath: null,
    );

    return _repo.db.transaction(() async {
      final existingChapters = await _repo.db.chaptersDao.getChaptersByBook(
        bookId,
      );
      final chapterIdMap = <int, int>{
        for (final chapter in existingChapters)
          chapter.chapterIndex: chapter.id,
      };

      for (int i = 0; i < chapters.length; i++) {
        final chapter = chapters[i];
        final chapterIndex = _parseStoredChapterIndex(chapter.id, i);
        final existingId = chapterIdMap[chapterIndex];
        if (existingId != null) {
          continue;
        }

        final insertedId = await _repo.db.chaptersDao.insertChapter(
          ChaptersCompanion.insert(
            bookId: bookId,
            chapterIndex: chapterIndex,
            title: chapter.title,
            translatedTitle: '',
            htmlPrefix: chapter.htmlPrefix,
            htmlSuffix: chapter.htmlSuffix,
            sourceHref: chapter.sourceHref,
            originalFilename: Value(chapter.originalFilename),
            imageRefs: jsonEncode(chapter.imageRefs),
            sourceUrl: Value(chapter.sourceUrl),
          ),
        );
        chapterIdMap[chapterIndex] = insertedId;
      }
      await _fillBookSourceUrl(bookId, bookMetadata['sourceUrl']);

      return chapterIdMap;
    });
  }

  Future<void> _fillBookSourceUrl(String bookId, String? url) async {
    if (url == null || url.isEmpty) return;
    await (_repo.db.update(_repo.db.books)
          ..where((b) => b.id.equals(bookId) & b.sourceUrl.isNull()))
        .write(BooksCompanion(sourceUrl: Value(url)));
  }

  /// Notes the site pages of a web novel stored before they were kept:
  /// the book's from [bookUrl], each chapter's from the chapter parsed
  /// from the same file at its place. Only empty ones are filled.
  Future<void> fillSourceUrls({
    required String bookId,
    String? bookUrl,
    required List<TranslatableChapter> chapters,
  }) => _repo.db.transaction(() async {
    await _fillBookSourceUrl(bookId, bookUrl);
    for (var i = 0; i < chapters.length; i++) {
      final url = chapters[i].sourceUrl;
      if (url == null) continue;
      final index = _parseStoredChapterIndex(chapters[i].id, i);
      await (_repo.db.update(_repo.db.chapters)..where(
            (c) =>
                c.bookId.equals(bookId) &
                c.chapterIndex.equals(index) &
                c.sourceUrl.isNull(),
          ))
          .write(ChaptersCompanion(sourceUrl: Value(url)));
    }
  });

  Future<int> saveBatch({
    required String bookId,
    required int batchIndex,
    required String batchType,
    required String originalText,
    required String translatedText,
    required bool isTranslated,
  }) {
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

    return _repo.db.batchesDao.insertBatch(batch);
  }

  Future<void> saveBatchesBulk({
    required String bookId,
    required List<model.TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) async {
    await _repo.db.transaction(() async {
      final existingBatches = await _repo.db.batchesDao.getBatchesByBook(
        bookId,
      );
      if (existingBatches.isNotEmpty) {
        final hasPersistedProgress = existingBatches.any(
          (b) => b.isTranslated || b.isExported,
        );

        // Keep existing structure when this book already has translation
        // progress, to avoid wiping user results.
        if (hasPersistedProgress) {
          return;
        }

        // If the stored batch count differs from the generated structure,
        // refresh un-translated batches so split-part batches are not lost.
        if (existingBatches.length != batches.length) {
          AppLogger().i(
            'Refreshing batch structure for $bookId '
            '(existing=${existingBatches.length}, generated=${batches.length})',
          );
          await _repo.db.batchesDao.deleteBatchesByBook(bookId);
        } else {
          return;
        }
      }

      await _insertBatches(bookId, batches, chapterIdMap, firstIndex: 0);
    });
  }

  /// Adds [batches] after the book's last batch, for chapters added to a
  /// book that already has a structure. Existing batches and their
  /// translations are not touched; metadata batches in [batches] are
  /// skipped (the book keeps its own).
  Future<void> appendBatches({
    required String bookId,
    required List<model.TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) async {
    await _repo.db.transaction(() async {
      final existing = await _repo.db.batchesDao.getBatchesByBook(bookId);
      final next = existing.isEmpty
          ? 0
          : existing.map((b) => b.batchIndex).reduce((a, b) => a > b ? a : b) +
                1;
      await _insertBatches(
        bookId,
        [
          for (final b in batches)
            if (b.batchType != 'metadata') b,
        ],
        chapterIdMap,
        firstIndex: next,
      );
    });
  }

  Future<void> _insertBatches(
    String bookId,
    List<model.TranslationBatch> batches,
    Map<int, int> chapterIdMap, {
    required int firstIndex,
  }) async {
    final junctionRows = <ChapterBatchJunctionCompanion>[];
    for (int batchIdx = 0; batchIdx < batches.length; batchIdx++) {
      final batch = batches[batchIdx];
      final originalText = batch.chapters
          .map((chapter) => chapter.htmlContent)
          .join(_batchPageSeparator);

      final insertedBatchId = await _repo.db.batchesDao.insertBatch(
        BatchesCompanion.insert(
          bookId: bookId,
          batchIndex: firstIndex + batchIdx,
          batchType: batch.batchType,
          originalText: originalText,
          translatedText: '',
          isTranslated: const Value(false),
          translatedAt: const Value(null),
          isExported: const Value(false),
        ),
      );

      for (
        int sequenceOrder = 0;
        sequenceOrder < batch.chapters.length;
        sequenceOrder++
      ) {
        final chapterInBatch = batch.chapters[sequenceOrder];
        final (chapterIndex, partNumber) = _parseChapterPart(chapterInBatch.id);
        if (chapterIndex == null) {
          continue;
        }

        final chapterId = chapterIdMap[chapterIndex];
        if (chapterId == null) {
          AppLogger().w(
            'Could not find chapter ID for chapter index $chapterIndex while saving batch structure',
          );
          continue;
        }

        junctionRows.add(
          ChapterBatchJunctionCompanion.insert(
            chapterId: chapterId,
            batchId: insertedBatchId,
            sequenceOrder: sequenceOrder,
            partNumber: Value(partNumber),
          ),
        );
      }
    }

    if (junctionRows.isNotEmpty) {
      await _repo.db.batch((batch) {
        batch.insertAll(
          _repo.db.chapterBatchJunction,
          junctionRows,
          mode: InsertMode.insertOrIgnore,
        );
      });
    }
  }

  Future<void> linkChapterToBatch(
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

    await _repo.db.chapterBatchJunctionDao.insertJunction(junction);
  }

  Future<void> saveTranslatedBatch(
    int batchId,
    String translatedText, {
    String summary = '',
    String chapterTitles = '[]',
  }) async {
    await _repo.db.batchesDao.markBatchAsTranslated(
      batchId,
      translatedText,
      summary: summary,
      chapterTitles: chapterTitles,
    );
  }

  Future<void> updateChapterTranslatedTitle(
    int chapterId,
    String translatedTitle,
  ) {
    return _repo.db.chaptersDao.updateTranslatedTitle(
      chapterId,
      translatedTitle,
    );
  }

  Future<void> updateChapterTranslatedHtml(int chapterId, String html) {
    return _repo.db.chaptersDao.updateTranslatedHtml(chapterId, html);
  }

  Future<void> updateTranslatedMetadata(
    String bookId,
    String translatedTitle,
    String translatedAuthor,
  ) {
    return _repo.db.booksDao.updateTranslatedMetadata(
      bookId,
      translatedTitle,
      translatedAuthor,
    );
  }

  Future<void> markBatchAsTranslated(int batchId, String translatedText) {
    return _repo.db.batchesDao.markBatchAsTranslated(batchId, translatedText);
  }

  Future<void> markBatchesAsExported(List<int> batchIds) {
    return _repo.db.batchesDao.markBatchesAsExported(batchIds);
  }

  Future<void> deleteBook(String bookId) async {
    try {
      await _repo.db.chapterBatchJunctionDao.deleteJunctionsByBook(bookId);
      await _repo.db.chaptersDao.deleteChaptersByBook(bookId);
      await _repo.db.batchesDao.deleteBatchesByBook(bookId);

      await (_repo.db.delete(
        _repo.db.aiSessions,
      )..where((s) => s.bookId.equals(bookId))).go();
      await (_repo.db.delete(
        _repo.db.bookImages,
      )..where((i) => i.bookId.equals(bookId))).go();
      // The glossary belongs to the project, not to the book, so it stays.
      await _repo.db.booksDao.deleteBook(bookId);
    } catch (e) {
      AppLogger().e('Error deleting book $bookId: $e');
      rethrow;
    }
  }
}

int _parseStoredChapterIndex(String chapterId, int fallbackIndex) {
  final (chapterIndex, _) = _parseChapterPart(chapterId);
  return chapterIndex ?? fallbackIndex;
}

(int?, int?) _parseChapterPart(String chapterId) {
  final partMatch = RegExp(
    r'(?:ch_|chapter[-_])(\d+)_part_(\d+)',
  ).firstMatch(chapterId);
  if (partMatch != null) {
    final chapterIndex = int.parse(partMatch.group(1)!);
    final partNumber = int.parse(partMatch.group(2)!);
    return (chapterIndex, partNumber);
  }

  final chMatch = RegExp(r'ch_(\d+)').firstMatch(chapterId);
  if (chMatch != null) {
    return (int.parse(chMatch.group(1)!), null);
  }

  final chapterMatch = RegExp(r'chapter[-_](\d+)').firstMatch(chapterId);
  if (chapterMatch != null) {
    return (int.parse(chapterMatch.group(1)!), null);
  }

  if (chapterId.startsWith('front_')) {
    final frontMatch = RegExp(r'front_(\d+)').firstMatch(chapterId);
    if (frontMatch != null) {
      return (-(int.parse(frontMatch.group(1)!) + 1), null);
    }
    return (null, null);
  }

  return (null, null);
}

Future<void> saveBookImpl(
  TranslationRepository repo, {
  required String bookId,
  required String title,
  String? author,
  required String language,
  String? epubPath,
  String? yamlPath,
}) {
  return repo._writeService.saveBook(
    bookId: bookId,
    title: title,
    author: author,
    language: language,
    epubPath: epubPath,
    yamlPath: yamlPath,
  );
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
}) {
  return repo._writeService.saveChapter(
    bookId: bookId,
    chapterIndex: chapterIndex,
    title: title,
    translatedTitle: translatedTitle,
    originalContent: originalContent,
    htmlPrefix: htmlPrefix,
    htmlSuffix: htmlSuffix,
    sourceHref: sourceHref,
    originalFilename: originalFilename,
    imageRefs: imageRefs,
  );
}

Future<Map<int, int>> saveChaptersBulkImpl(
  TranslationRepository repo, {
  required String bookId,
  required List<TranslatableChapter> chapters,
  required Map<String, String> bookMetadata,
}) {
  return repo._writeService.saveChaptersBulk(
    bookId: bookId,
    chapters: chapters,
    bookMetadata: bookMetadata,
  );
}

Future<int> saveBatchImpl(
  TranslationRepository repo, {
  required String bookId,
  required int batchIndex,
  required String batchType,
  required String originalText,
  required String translatedText,
  required bool isTranslated,
}) {
  return repo._writeService.saveBatch(
    bookId: bookId,
    batchIndex: batchIndex,
    batchType: batchType,
    originalText: originalText,
    translatedText: translatedText,
    isTranslated: isTranslated,
  );
}

Future<void> saveBatchesBulkImpl(
  TranslationRepository repo, {
  required String bookId,
  required List<model.TranslationBatch> batches,
  required Map<int, int> chapterIdMap,
}) {
  return repo._writeService.saveBatchesBulk(
    bookId: bookId,
    batches: batches,
    chapterIdMap: chapterIdMap,
  );
}

Future<void> linkChapterToBatchImpl(
  TranslationRepository repo,
  int chapterId,
  int batchId,
  int sequenceOrder,
  int? partNumber,
) {
  return repo._writeService.linkChapterToBatch(
    chapterId,
    batchId,
    sequenceOrder,
    partNumber,
  );
}

Future<void> saveTranslatedBatchImpl(
  TranslationRepository repo,
  int batchId,
  String translatedText, {
  String summary = '',
  String chapterTitles = '[]',
}) {
  return repo._writeService.saveTranslatedBatch(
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
) {
  return repo._writeService.updateChapterTranslatedTitle(
    chapterId,
    translatedTitle,
  );
}

Future<void> updateChapterTranslatedHtmlImpl(
  TranslationRepository repo,
  int chapterId,
  String html,
) {
  return repo._writeService.updateChapterTranslatedHtml(chapterId, html);
}

Future<void> updateTranslatedMetadataImpl(
  TranslationRepository repo,
  String bookId,
  String translatedTitle,
  String translatedAuthor,
) {
  return repo._writeService.updateTranslatedMetadata(
    bookId,
    translatedTitle,
    translatedAuthor,
  );
}

Future<void> markBatchAsTranslatedImpl(
  TranslationRepository repo,
  int batchId,
  String translatedText,
) {
  return repo._writeService.markBatchAsTranslated(batchId, translatedText);
}

Future<void> markBatchesAsExportedImpl(
  TranslationRepository repo,
  List<int> batchIds,
) {
  return repo._writeService.markBatchesAsExported(batchIds);
}

Future<void> deleteBookImpl(TranslationRepository repo, String bookId) {
  return repo._writeService.deleteBook(bookId);
}
