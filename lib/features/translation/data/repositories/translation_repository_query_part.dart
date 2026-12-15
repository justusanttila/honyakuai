part of 'translation_repository.dart';

class _TranslationRepositoryQueryService {
  final TranslationRepository _repo;

  const _TranslationRepositoryQueryService(this._repo);

  Future<List<TranslationBatch>> getBatchesForBook(String bookId) {
    return _repo.db.batchesDao.getBatchesByBook(bookId);
  }

  Future<List<model.TranslationBatch>> getBatchesForBookWithChapters(
    String bookId,
  ) async {
    final rows = await _repo.db.customSelect(
      '''
      SELECT
        b.id AS batch_id,
        b.batch_index,
        b.batch_type,
        c.id AS chapter_id,
        c.chapter_index,
        c.title,
        c.html_prefix,
        c.html_suffix,
        c.source_href,
        c.original_filename,
        c.image_refs
      FROM batches b
      LEFT JOIN chapter_batch_junction j ON j.batch_id = b.id
      LEFT JOIN chapters c ON c.id = j.chapter_id
      WHERE b.book_id = ?
      ORDER BY b.batch_index ASC, j.sequence_order ASC
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {
        _repo.db.batches,
        _repo.db.chapterBatchJunction,
        _repo.db.chapters,
      },
    ).get();

    final grouped = <int, _BatchAggregate>{};
    for (final row in rows) {
      final batchId = row.read<int>('batch_id');
      final batch = grouped.putIfAbsent(
        batchId,
        () => _BatchAggregate(
          batchIndex: row.read<int>('batch_index'),
          batchType: row.read<String>('batch_type'),
        ),
      );

      final chapterId = row.read<int?>('chapter_id');
      if (chapterId == null) {
        continue;
      }

      final chapterIndex = row.read<int>('chapter_index');
      final chapter = TranslatableChapter(
        id: 'chapter_$chapterIndex',
        title: row.read<String>('title'),
        htmlContent: '',
        htmlPrefix: row.read<String>('html_prefix'),
        htmlSuffix: row.read<String>('html_suffix'),
        imageRefs: _decodeImageRefs(row.read<String>('image_refs')),
        originalFilename: row.read<String?>('original_filename'),
        pageType: 'chapter',
        sourceHref: row.read<String>('source_href'),
      );
      batch.chapters.add(chapter);
    }

    return grouped.values
        .map(
          (batch) => model.TranslationBatch(
            id: batch.batchIndex,
            label: 'Batch ${batch.batchIndex + 1}',
            pageIds: batch.chapters.map((chapter) => chapter.id).toList(),
            chapters: batch.chapters,
            pageCount: batch.chapters.length,
            approxContentLength: batch.chapters.fold<int>(
              0,
              (sum, chapter) => sum + chapter.htmlContent.length,
            ),
            batchType: batch.batchType,
          ),
        )
        .toList();
  }

  Future<TranslationBatch?> getBatchByBookAndIndex(
    String bookId,
    int batchIndex,
  ) {
    return _repo.db.batchesDao.getBatchByBookAndIndex(bookId, batchIndex);
  }

  Future<TranslationBatch?> getBatchById(int batchId) {
    return _repo.db.batchesDao.getBatch(batchId);
  }

  Future<List<Chapter>> getChaptersForBatch(int batchId) {
    return _repo.db.chapterBatchJunctionDao.getChaptersForBatch(batchId);
  }

  Future<List<Chapter>> getTranslatedChaptersForBatch(int batchId) {
    return getChaptersForBatch(batchId);
  }

  Future<List<TranslationBatch>> getBatchesForChapter(int chapterId) {
    return _repo.db.chapterBatchJunctionDao.getBatchesForChapter(chapterId);
  }

  Future<List<ChapterBatchJunctionData>> getJunctionsForBatch(int batchId) {
    return _repo.db.chapterBatchJunctionDao.getJunctionsForBatch(batchId);
  }

  Future<List<ChapterBatchJunctionData>> getJunctionsForChapter(int chapterId) {
    return _repo.db.chapterBatchJunctionDao.getJunctionsForChapter(chapterId);
  }

  Future<TranslationProgress> getTranslationProgress(String bookId) async {
    final row = await _repo.db.customSelect(
      '''
      SELECT
        COUNT(*) AS total_batches,
        COALESCE(SUM(CASE WHEN is_translated = 1 THEN 1 ELSE 0 END), 0) AS translated_batches
      FROM batches
      WHERE book_id = ?
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {_repo.db.batches},
    ).getSingle();

    return TranslationProgress(
      totalBatches: row.read<int>('total_batches'),
      translatedBatches: row.read<int>('translated_batches'),
    );
  }

  Future<bool> isChapterFullyTranslated(int chapterId) {
    return _repo.db.chapterBatchJunctionDao.isChapterFullyTranslated(chapterId);
  }

  Future<List<Chapter>> getChaptersByBook(String bookId) {
    return _repo.db.chaptersDao.getChaptersByBook(bookId);
  }

  Future<Chapter?> getChapterByBookAndTitle(String bookId, String title) {
    return _repo.db.chaptersDao.getChapterByBookAndTitle(bookId, title);
  }

  Future<Chapter?> getChapterByBookAndIndex(String bookId, int chapterIndex) {
    return _repo.db.chaptersDao.getChapterByBookAndIndex(bookId, chapterIndex);
  }

  Future<Book?> getBook(String bookId) {
    return _repo.db.booksDao.getBook(bookId);
  }

  Future<List<Book>> getAllBooks() {
    return _repo.db.booksDao.getAllBooks();
  }

  Future<Map<String, String>?> getTranslatedMetadata(String bookId) {
    return _repo.db.booksDao.getTranslatedMetadata(bookId);
  }

  Future<List<Chapter>> getTranslatedChaptersForBook(String bookId) {
    return getFullyTranslatedChapters(bookId);
  }

  Future<List<BookWithProgress>> getAllBooksWithProgress() async {
    final books = await _repo.db.booksDao.getAllBooks();
    if (books.isEmpty) {
      return const <BookWithProgress>[];
    }

    final rows = await _repo.db.customSelect(
      '''
      SELECT
        book_id,
        COUNT(*) AS total_batches,
        COALESCE(SUM(CASE WHEN is_translated = 1 THEN 1 ELSE 0 END), 0) AS translated_batches
      FROM batches
      WHERE book_id IN (${_inClauseVars(books.length)})
      GROUP BY book_id
      ''',
      variables: books.map((book) => Variable.withString(book.id)).toList(),
      readsFrom: {_repo.db.batches},
    ).get();

    final progressByBookId = <String, TranslationProgress>{};
    for (final row in rows) {
      progressByBookId[row.read<String>('book_id')] = TranslationProgress(
        totalBatches: row.read<int>('total_batches'),
        translatedBatches: row.read<int>('translated_batches'),
      );
    }

    return books
        .map(
          (book) => BookWithProgress(
            book: book,
            progress: progressByBookId[book.id] ?? TranslationProgress.empty(),
          ),
        )
        .toList();
  }

  Future<int> getTranslatedCharacterCount(String bookId) async {
    final batches = await _repo.db.batchesDao.getBatchesByBook(bookId);
    return batches.fold<int>(
      0,
      (sum, batch) => sum + (batch.isTranslated ? batch.translatedText.length : 0),
    );
  }

  Stream<List<Chapter>> watchTranslatedChapters(String bookId) async* {
    final chaptersStream = _repo.db.chaptersDao.watchChaptersByBook(bookId);
    final batchesStream = _repo.db.batchesDao.watchAllBatches();
    final mergedStream = StreamGroup.merge([chaptersStream, batchesStream]);

    await for (final _ in mergedStream) {
      yield await getFullyTranslatedChapters(bookId);
    }
  }

  Stream<List<TranslationBatch>> watchTranslatedBatches(String bookId) {
    return _repo.db.batchesDao.watchTranslatedBatches(bookId);
  }

  Future<List<Chapter>> getFullyTranslatedChapters(String bookId) async {
    final rows = await _repo.db.customSelect(
      '''
      SELECT c.*
      FROM chapters c
      WHERE c.book_id = ?
        AND EXISTS (
          SELECT 1
          FROM chapter_batch_junction j
          WHERE j.chapter_id = c.id
        )
        AND NOT EXISTS (
          SELECT 1
          FROM chapter_batch_junction j
          INNER JOIN batches b ON b.id = j.batch_id
          WHERE j.chapter_id = c.id
            AND b.is_translated = 0
        )
      ORDER BY c.chapter_index ASC
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {
        _repo.db.chapters,
        _repo.db.chapterBatchJunction,
        _repo.db.batches,
      },
    ).get();

    return rows.map((row) => _repo.db.chapters.map(row.data)).toList();
  }
}

class _BatchAggregate {
  final int batchIndex;
  final String batchType;
  final List<TranslatableChapter> chapters = <TranslatableChapter>[];

  _BatchAggregate({required this.batchIndex, required this.batchType});
}

/// A chapter whose stored image list can't be read is still translated,
/// without its images; the log says which list was unreadable.
List<String> _decodeImageRefs(String encodedImageRefs) {
  if (encodedImageRefs.trim().isEmpty) return const <String>[];
  try {
    return List<String>.from(jsonDecode(encodedImageRefs) as List);
  } catch (e, stack) {
    AppLogger().w(
      'Unreadable image refs on a chapter, translating it without images: '
      '$encodedImageRefs',
      error: e,
      stackTrace: stack,
    );
    return const <String>[];
  }
}

String _inClauseVars(int length) {
  return List<String>.filled(length, '?').join(',');
}

Future<List<TranslationBatch>> getBatchesForBookImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getBatchesForBook(bookId);
}

Future<List<model.TranslationBatch>> getBatchesForBookWithChaptersImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getBatchesForBookWithChapters(bookId);
}

Future<TranslationBatch?> getBatchByBookAndIndexImpl(
  TranslationRepository repo,
  String bookId,
  int batchIndex,
) {
  return repo._queryService.getBatchByBookAndIndex(bookId, batchIndex);
}

Future<TranslationBatch?> getBatchByIdImpl(
  TranslationRepository repo,
  int batchId,
) {
  return repo._queryService.getBatchById(batchId);
}

Future<List<Chapter>> getChaptersForBatchImpl(
  TranslationRepository repo,
  int batchId,
) {
  return repo._queryService.getChaptersForBatch(batchId);
}

Future<List<Chapter>> getTranslatedChaptersForBatchImpl(
  TranslationRepository repo,
  int batchId,
) {
  return repo._queryService.getTranslatedChaptersForBatch(batchId);
}

Future<List<TranslationBatch>> getBatchesForChapterImpl(
  TranslationRepository repo,
  int chapterId,
) {
  return repo._queryService.getBatchesForChapter(chapterId);
}

Future<List<ChapterBatchJunctionData>> getJunctionsForBatchImpl(
  TranslationRepository repo,
  int batchId,
) {
  return repo._queryService.getJunctionsForBatch(batchId);
}

Future<List<ChapterBatchJunctionData>> getJunctionsForChapterImpl(
  TranslationRepository repo,
  int chapterId,
) {
  return repo._queryService.getJunctionsForChapter(chapterId);
}

Future<TranslationProgress> getTranslationProgressImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getTranslationProgress(bookId);
}

Future<bool> isChapterFullyTranslatedImpl(
  TranslationRepository repo,
  int chapterId,
) {
  return repo._queryService.isChapterFullyTranslated(chapterId);
}

Future<List<Chapter>> getChaptersByBookImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getChaptersByBook(bookId);
}

Future<Chapter?> getChapterByBookAndTitleImpl(
  TranslationRepository repo,
  String bookId,
  String title,
) {
  return repo._queryService.getChapterByBookAndTitle(bookId, title);
}

Future<Chapter?> getChapterByBookAndIndexImpl(
  TranslationRepository repo,
  String bookId,
  int chapterIndex,
) {
  return repo._queryService.getChapterByBookAndIndex(bookId, chapterIndex);
}

Future<Book?> getBookImpl(TranslationRepository repo, String bookId) {
  return repo._queryService.getBook(bookId);
}

Future<List<Book>> getAllBooksImpl(TranslationRepository repo) {
  return repo._queryService.getAllBooks();
}

Future<Map<String, String>?> getTranslatedMetadataImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getTranslatedMetadata(bookId);
}

Future<List<Chapter>> getTranslatedChaptersForBookImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getTranslatedChaptersForBook(bookId);
}

Future<List<BookWithProgress>> getAllBooksWithProgressImpl(
  TranslationRepository repo,
) {
  return repo._queryService.getAllBooksWithProgress();
}

Future<int> getTranslatedCharacterCountImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getTranslatedCharacterCount(bookId);
}

Stream<List<Chapter>> watchTranslatedChaptersImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.watchTranslatedChapters(bookId);
}

Stream<List<TranslationBatch>> watchTranslatedBatchesImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.watchTranslatedBatches(bookId);
}

Future<List<Chapter>> getFullyTranslatedChaptersImpl(
  TranslationRepository repo,
  String bookId,
) {
  return repo._queryService.getFullyTranslatedChapters(bookId);
}
