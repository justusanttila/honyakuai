import 'package:drift/drift.dart';
import 'dart:convert';
import '../../../../core/database/app_database.dart';
import '../../../../services/app_logger.dart';

/// Repository for managing translated chapters in the database
class TranslationRepository {
  final AppDatabase db;

  TranslationRepository({required this.db});

  // ========== New Methods for Normalized Schema ==========

  /// Save book metadata
  Future<void> saveBook({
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

    await db.booksDao.upsertBook(book);
    AppLogger().d('Saved book: "$title" by $author');
  }

  /// Save chapter metadata and return the chapter ID
  Future<int> saveChapter({
    required String bookId,
    required int chapterIndex,
    required String title,
    String translatedTitle = '',
    required String htmlPrefix,
    required String htmlSuffix,
    required String sourceHref,
    String? originalFilename,
    required List<String> imageRefs,
  }) async {
    // If a chapter with this bookId and chapterIndex already exists,
    // return its id to avoid UNIQUE constraint failures.
    final existing =
        await db.chaptersDao.getChapterByBookAndIndex(bookId, chapterIndex);
    if (existing != null) {
      AppLogger().d(
          'Chapter $chapterIndex for book $bookId already exists with ID ${existing.id}');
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

    final chapterId = await db.chaptersDao.insertChapter(chapter);
    AppLogger().d('Saved chapter $chapterIndex: "$title" with ID $chapterId');
    return chapterId;
  }

  /// Save batch with original text and return the batch ID
  Future<int> saveBatch({
    required String bookId,
    required int batchIndex,
    required String batchType,
    required String originalText,
    String translatedText = '',
    bool isTranslated = false,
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

    final batchId = await db.batchesDao.insertBatch(batch);
    AppLogger()
        .d('Saved batch $batchIndex (type: $batchType) with ID $batchId');
    return batchId;
  }

  /// Link chapter to batch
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

    await db.chapterBatchJunctionDao.insertJunction(junction);
    AppLogger().d(
      'Linked chapter $chapterId to batch $batchId '
      '(sequence: $sequenceOrder, part: $partNumber)',
    );
  }

  /// Save translated batch
  Future<void> saveTranslatedBatch(int batchId, String translatedText) async {
    await db.batchesDao.markBatchAsTranslated(batchId, translatedText);
    AppLogger().d('Saved translation for batch $batchId');
  }

  /// Get all batches for a book
  Future<List<TranslationBatch>> getBatchesForBook(String bookId) async {
    return await db.batchesDao.getBatchesByBook(bookId);
  }

  /// Get specific batch by book ID and batch index
  Future<TranslationBatch?> getBatchByBookAndIndex(
      String bookId, int batchIndex) async {
    return await db.batchesDao.getBatchByBookAndIndex(bookId, batchIndex);
  }

  /// Get batch by its primary key ID
  Future<TranslationBatch?> getBatchById(int batchId) async {
    return await db.batchesDao.getBatch(batchId);
  }

  /// Get chapters in a batch via junction
  Future<List<Chapter>> getChaptersForBatch(int batchId) async {
    return await db.chapterBatchJunctionDao.getChaptersForBatch(batchId);
  }

  /// Get batches for a chapter via junction
  Future<List<TranslationBatch>> getBatchesForChapter(int chapterId) async {
    return await db.chapterBatchJunctionDao.getBatchesForChapter(chapterId);
  }

  /// Get junction entries for a batch
  Future<List<ChapterBatchJunctionData>> getJunctionsForBatch(
      int batchId) async {
    return await db.chapterBatchJunctionDao.getJunctionsForBatch(batchId);
  }

  /// Get junction entries for a chapter
  Future<List<ChapterBatchJunctionData>> getJunctionsForChapter(
      int chapterId) async {
    return await db.chapterBatchJunctionDao.getJunctionsForChapter(chapterId);
  }

  /// Get translation progress based on translated batches
  Future<Map<String, dynamic>> getTranslationProgress(String bookId) async {
    final totalBatches = await db.batchesDao.getTotalBatchCount(bookId);
    final translatedBatches =
        await db.batchesDao.getTranslatedBatchCount(bookId);
    final percentage =
        totalBatches > 0 ? (translatedBatches / totalBatches * 100).toInt() : 0;

    return {
      'total_batches': totalBatches,
      'translated_batches': translatedBatches,
      'percentage': percentage,
      'is_complete': totalBatches > 0 && translatedBatches == totalBatches,
    };
  }

  /// Check if a chapter is fully translated
  Future<bool> isChapterFullyTranslated(int chapterId) async {
    return await db.chapterBatchJunctionDao.isChapterFullyTranslated(chapterId);
  }

  /// Mark batches as exported
  Future<void> markBatchesAsExported(List<int> batchIds) async {
    await db.batchesDao.markBatchesAsExported(batchIds);
    AppLogger().d('Marked ${batchIds.length} batches as exported');
  }

  /// Get chapters by book
  Future<List<Chapter>> getChaptersByBook(String bookId) async {
    return await db.chaptersDao.getChaptersByBook(bookId);
  }

  /// Get chapter by book and index
  Future<Chapter?> getChapterByBookAndIndex(
      String bookId, int chapterIndex) async {
    return await db.chaptersDao.getChapterByBookAndIndex(bookId, chapterIndex);
  }

  /// Update chapter translated title
  Future<void> updateChapterTranslatedTitle(
      int chapterId, String translatedTitle) async {
    await db.chaptersDao.updateTranslatedTitle(chapterId, translatedTitle);
    AppLogger().d('Updated translated title for chapter $chapterId');
  }

  /// Get book by ID
  Future<Book?> getBook(String bookId) async {
    return await db.booksDao.getBook(bookId);
  }

  /// Get all books
  Future<List<Book>> getAllBooks() async {
    return await db.booksDao.getAllBooks();
  }

  /// Delete book (cascade delete chapters, batches, junctions)
  Future<void> deleteBook(String bookId) async {
    try {
      // Delete in order to avoid foreign key constraint violations
      // 1. Delete chapter-batch junctions first
      await db.chapterBatchJunctionDao.deleteJunctionsByBook(bookId);

      // 2. Delete translated chapters
      await db.chapterDao.deleteTranslatedChaptersForBook(bookId);

      // 3. Delete chapter summaries
      await db.chapterDao.deleteSummariesForBook(bookId);

      // 4. Delete chapters
      await db.chaptersDao.deleteChaptersByBook(bookId);

      // 5. Delete batches
      await db.batchesDao.deleteBatchesByBook(bookId);

      // 6. Delete book metadata
      try {
        await db.metadataDao.deleteBook(bookId);
      } catch (e) {
        // Ignore if old table doesn't exist
      }

      // 7. Finally delete the book itself
      await db.booksDao.deleteBook(bookId);

      AppLogger().d('Deleted book $bookId and all related data');
    } catch (e) {
      AppLogger().e('Error deleting book $bookId: $e');
      rethrow;
    }
  }

  // ========== Legacy Methods (kept for compatibility during transition) ==========

  /// Save a translated chapter to the database (DEPRECATED - use new schema methods)
  @Deprecated(
      'Use saveBook, saveChapter, saveBatch, and linkChapterToBatch instead')
  Future<void> saveTranslatedChapter({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    String translatedTitle = '',
    required String originalContent,
    required String translatedContent,
  }) async {
    final chapter = TranslatedChaptersCompanion.insert(
      bookId: bookId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      translatedTitle: Value(translatedTitle),
      originalContent: originalContent,
      translatedContent: translatedContent,
      isTranslated: const Value(true),
      translatedAt: DateTime.now(),
      isExported: const Value(false),
    );

    // Use upsert by (bookId, chapterIndex) to avoid UNIQUE constraint errors
    await db.chapterDao.upsertTranslatedChapterByBookAndIndex(chapter);
    AppLogger().d(
        'Saved translated chapter $chapterIndex: "$chapterTitle" to database');
  }

  /// Save an original chapter to the database (on load, before translation) (DEPRECATED)
  @Deprecated(
      'Use saveBook, saveChapter, saveBatch, and linkChapterToBatch instead')
  Future<void> saveOriginalChapter({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required String originalContent,
    required List<String> imageRefs,
    required String htmlPrefix,
    required String htmlSuffix,
    required String sourceHref,
    required String originalFilename,
  }) async {
    final chapter = TranslatedChaptersCompanion.insert(
      bookId: bookId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      translatedTitle: const Value(''),
      originalContent: originalContent,
      translatedContent: '',
      isTranslated: const Value(false),
      imageRefs: Value(jsonEncode(imageRefs)),
      htmlPrefix: Value(htmlPrefix),
      htmlSuffix: Value(htmlSuffix),
      sourceHref: Value(sourceHref),
      originalFilename: Value(originalFilename),
      translatedAt: DateTime.now(),
      isExported: const Value(false),
    );

    // Use upsert by (bookId, chapterIndex) to avoid UNIQUE constraint errors
    await db.chapterDao.upsertTranslatedChapterByBookAndIndex(chapter);
    AppLogger()
        .d('Saved original chapter $chapterIndex: "$chapterTitle" to database');
  }

  /// Get a translated chapter by book ID and chapter index (DEPRECATED)
  @Deprecated('Use getChapterByBookAndIndex and getBatchesForChapter instead')
  Future<TranslatedChapterData?> getTranslatedChapter(
      String bookId, int chapterIndex) async {
    return await db.chapterDao.getTranslatedChapter(bookId, chapterIndex);
  }

  /// Get all translated chapters for a book (DEPRECATED)
  @Deprecated('Use getChaptersByBook instead')
  Future<List<TranslatedChapterData>> getTranslatedChaptersForBook(
      String bookId) async {
    return await db.chapterDao.getTranslatedChaptersForBook(bookId);
  }

  /// Delete all translated chapters for a book (DEPRECATED)
  @Deprecated('Use deleteBook instead')
  Future<void> deleteAllChaptersForBook(String bookId) async {
    await db.chapterDao.deleteTranslatedChaptersForBook(bookId);
  }

  /// Delete a single translated chapter (DEPRECATED)
  @Deprecated('Use new schema methods instead')
  Future<void> deleteTranslatedChapter(String bookId, int chapterIndex) async {
    await db.chapterDao.deleteTranslatedChapter(bookId, chapterIndex);
  }

  /// Delete multiple translated chapters by indices (DEPRECATED)
  @Deprecated('Use new schema methods instead')
  Future<void> deleteTranslatedChapters(
      String bookId, List<int> chapterIndices) async {
    await db.chapterDao
        .deleteTranslatedChaptersByIndices(bookId, chapterIndices);
  }

  /// Get translated chapter indices for a book (DEPRECATED)
  @Deprecated('Use getTranslationProgress instead')
  Future<Set<int>> getTranslatedChapterIndices(String bookId) async {
    final chapters =
        await db.chapterDao.getTranslatedChaptersTranslatedOnly(bookId);
    return chapters.map((ch) => ch.chapterIndex).toSet();
  }

  /// Check if a specific chapter index is translated (DEPRECATED)
  @Deprecated('Use isChapterFullyTranslated instead')
  Future<bool> isChapterIndexTranslated(String bookId, int chapterIndex) async {
    final chapter =
        await db.chapterDao.getTranslatedChapter(bookId, chapterIndex);
    return chapter != null;
  }

  // ========== Chapter Summary Methods (still valid) ==========

  /// Save chapter summary (TOC entry)
  Future<void> saveChapterSummary({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required String summary,
    required int wordCount,
    required int estimatedTokens,
  }) async {
    final chapterSummary = ChapterSummariesCompanion.insert(
      bookId: bookId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      summary: summary,
      wordCount: wordCount,
      estimatedTokens: estimatedTokens,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    // Use upsert by (bookId, chapterIndex) to avoid UNIQUE constraint errors
    await db.chapterDao.upsertChapterSummaryByBookAndIndex(chapterSummary);
    AppLogger()
        .d('Saved chapter summary for chapter $chapterIndex: "$chapterTitle"');
  }

  /// Get all chapter summaries for a book
  Future<List<ChapterSummaryData>> getChapterSummaries(String bookId) async {
    return await db.chapterDao.getSummariesForBook(bookId);
  }

  /// Delete summaries for a book
  Future<void> deleteSummariesForBook(String bookId) async {
    await db.chapterDao.deleteSummariesForBook(bookId);
  }

  /// Delete multiple chapter summaries by indices
  Future<void> deleteChapterSummariesByIndices(
      String bookId, List<int> chapterIndices) async {
    await db.chapterDao.deleteChapterSummariesByIndices(bookId, chapterIndices);
  }

  // ========== Book Metadata Methods (still valid for old schema) ==========

  /// Save book metadata (old schema)
  Future<void> saveBookMetadata({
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

    await db.metadataDao.upsertBookMetadata(book);
    AppLogger().d(
        'Saved book metadata: "$title" by $author ($totalChapters chapters)');
  }

  /// Get book metadata by ID (old schema)
  Future<BookMetadataData?> getBookMetadata(String bookId) async {
    return await db.metadataDao.getBook(bookId);
  }

  /// Mark chapters as exported (DEPRECATED)
  @Deprecated('Use markBatchesAsExported instead')
  Future<void> markChaptersAsExported(
      String bookId, List<int> chapterIndices) async {
    await db.chapterDao.markChaptersAsExported(bookId, chapterIndices);
    AppLogger().d(
        'Marked ${chapterIndices.length} chapters as exported for book $bookId');
  }

  /// Get list of all books with translation progress
  Future<List<Map<String, dynamic>>> getAllBooksWithProgress() async {
    // Try new schema first
    final newBooks = await db.booksDao.getAllBooks();
    if (newBooks.isNotEmpty) {
      final result = <Map<String, dynamic>>[];
      for (final book in newBooks) {
        final progress = await getTranslationProgress(book.id);
        result.add({
          'book': book,
          'progress': progress,
        });
      }
      return result;
    }

    // Fall back to old schema
    final books = await db.metadataDao.getAllBooks();
    final result = <Map<String, dynamic>>[];

    for (final book in books) {
      final summaries = await db.chapterDao.getSummariesForBook(book.id);
      final translated =
          await db.chapterDao.getTranslatedChaptersTranslatedOnly(book.id);

      final totalChapters = summaries.length;
      final completedChapters = translated.length;
      final percentage = totalChapters > 0
          ? (completedChapters / totalChapters * 100).toInt()
          : 0;

      result.add({
        'book': book,
        'progress': {
          'total_chapters': totalChapters,
          'completed_chapters': completedChapters,
          'percentage': percentage,
          'is_complete':
              totalChapters > 0 && completedChapters == totalChapters,
        },
      });
    }

    return result;
  }

  /// Check if a chapter has been translated (DEPRECATED)
  @Deprecated('Use isChapterFullyTranslated instead')
  Future<bool> isChapterTranslated({
    required String bookId,
    required int chapterIndex,
  }) async {
    final chapter = await getTranslatedChapter(bookId, chapterIndex);
    return chapter != null && chapter.isTranslated;
  }

  /// Get total character count for a book's translated chapters
  Future<int> getTranslatedCharacterCount(String bookId) async {
    // Try new schema first
    final batches = await db.batchesDao.getBatchesByBook(bookId);
    if (batches.isNotEmpty) {
      return batches.fold<int>(
        0,
        (sum, batch) =>
            sum + (batch.isTranslated ? batch.translatedText.length : 0),
      );
    }

    // Fall back to old schema
    final chapters = await db.chapterDao.getTranslatedChaptersForBook(bookId);
    return chapters.fold<int>(
      0,
      (sum, ch) => sum + ch.translatedContent.length,
    );
  }

  /// Stream of all translated chapters for a book (reactive)
  /// A chapter is considered translated when ALL of its batches are translated
  Stream<List<Chapter>> watchTranslatedChapters(String bookId) async* {
    // Watch for changes in both chapters and batches tables
    final chaptersStream = db.chaptersDao.watchChaptersByBook(bookId);
    final batchesStream = db.batchesDao.watchAllBatches();

    await for (final _ in chaptersStream) {
      yield await getFullyTranslatedChapters(bookId);
    }

    await for (final _ in batchesStream) {
      yield await getFullyTranslatedChapters(bookId);
    }
  }

  /// Stream of all translated batches for a book (reactive)
  Stream<List<TranslationBatch>> watchTranslatedBatches(String bookId) {
    return db.batchesDao.watchTranslatedBatches(bookId);
  }

  /// Get all fully translated chapters for a book (using junction table logic)
  Future<List<Chapter>> getFullyTranslatedChapters(String bookId) async {
    final allChapters = await db.chaptersDao.getChaptersByBook(bookId);
    final translatedChapters = <Chapter>[];

    for (final chapter in allChapters) {
      final isFullyTranslated =
          await db.chapterBatchJunctionDao.isChapterFullyTranslated(chapter.id);
      if (isFullyTranslated) {
        translatedChapters.add(chapter);
      }
    }

    return translatedChapters;
  }
}
