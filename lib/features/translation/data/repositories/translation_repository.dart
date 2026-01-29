import 'package:drift/drift.dart';
import '../../../../core/database/app_database.dart';

/// Repository for managing translated chapters in the database
class TranslationRepository {
  final AppDatabase db;

  TranslationRepository({required this.db});

  /// Save a translated chapter to the database
  Future<void> saveTranslatedChapter({
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required String originalContent,
    required String translatedContent,
    required int tokensUsed,
    required double costUsd,
    required String aiModel,
  }) async {
    final chapter = TranslatedChaptersCompanion.insert(
      bookId: bookId,
      chapterIndex: chapterIndex,
      chapterTitle: chapterTitle,
      originalContent: originalContent,
      translatedContent: translatedContent,
      tokensUsed: tokensUsed,
      costUsd: costUsd,
      aiModel: aiModel,
      translatedAt: DateTime.now(),
      isExported: const Value(false),
    );

    // Use upsert by (bookId, chapterIndex) to avoid UNIQUE constraint errors
    await db.chapterDao.upsertTranslatedChapterByBookAndIndex(chapter);
  }

  /// Get a translated chapter by book ID and chapter index
  Future<TranslatedChapterData?> getTranslatedChapter(
      String bookId, int chapterIndex) async {
    return await db.chapterDao.getTranslatedChapter(bookId, chapterIndex);
  }

  /// Get all translated chapters for a book
  Future<List<TranslatedChapterData>> getTranslatedChaptersForBook(
      String bookId) async {
    return await db.chapterDao.getTranslatedChaptersForBook(bookId);
  }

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
  }

  /// Get all chapter summaries for a book
  Future<List<ChapterSummaryData>> getChapterSummaries(String bookId) async {
    return await db.chapterDao.getSummariesForBook(bookId);
  }

  /// Get total tokens used for a book
  Future<int> getTotalTokensForBook(String bookId) async {
    return await db.chapterDao.getTotalTokensForBook(bookId);
  }

  /// Get total cost for a book
  Future<double> getTotalCostForBook(String bookId) async {
    return await db.chapterDao.getTotalCostForBook(bookId);
  }

  /// Save book metadata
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
  }

  /// Get book metadata by ID
  Future<BookMetadataData?> getBookMetadata(String bookId) async {
    return await db.metadataDao.getBook(bookId);
  }

  /// Delete all translated chapters for a book
  Future<void> deleteAllChaptersForBook(String bookId) async {
    await db.chapterDao.deleteTranslatedChaptersForBook(bookId);
  }

  /// Delete a single translated chapter
  Future<void> deleteTranslatedChapter(String bookId, int chapterIndex) async {
    await db.chapterDao.deleteTranslatedChapter(bookId, chapterIndex);
  }

  /// Delete multiple translated chapters by indices
  Future<void> deleteTranslatedChapters(
      String bookId, List<int> chapterIndices) async {
    await db.chapterDao
        .deleteTranslatedChaptersByIndices(bookId, chapterIndices);
  }

  /// Get translated chapter indices for a book
  Future<Set<int>> getTranslatedChapterIndices(String bookId) async {
    final chapters = await db.chapterDao.getTranslatedChaptersForBook(bookId);
    return chapters.map((ch) => ch.chapterIndex).toSet();
  }

  /// Check if a specific chapter index is translated
  Future<bool> isChapterIndexTranslated(String bookId, int chapterIndex) async {
    final chapter =
        await db.chapterDao.getTranslatedChapter(bookId, chapterIndex);
    return chapter != null;
  }

  /// Delete book and all its chapters
  Future<void> deleteBook(String bookId) async {
    await db.metadataDao.deleteBook(bookId);
    await db.chapterDao.deleteTranslatedChaptersForBook(bookId);
    await db.chapterDao.deleteSummariesForBook(bookId);
  }

  /// Delete summaries for a book
  Future<void> deleteSummariesForBook(String bookId) async {
    await db.chapterDao.deleteSummariesForBook(bookId);
  }
  
  /// Delete multiple chapter summaries by indices
  Future<void> deleteChapterSummariesByIndices(String bookId, List<int> chapterIndices) async {
    await db.chapterDao.deleteChapterSummariesByIndices(bookId, chapterIndices);
  }

  /// Get translation progress for a book
  Future<Map<String, dynamic>> getTranslationProgress(String bookId) async {
    final summaries = await db.chapterDao.getSummariesForBook(bookId);
    final translated = await db.chapterDao.getTranslatedChaptersForBook(bookId);

    final totalChapters = summaries.length;
    final completedChapters = translated.length;
    final percentage = totalChapters > 0
        ? (completedChapters / totalChapters * 100).toInt()
        : 0;

    return {
      'total_chapters': totalChapters,
      'completed_chapters': completedChapters,
      'percentage': percentage,
      'is_complete': totalChapters > 0 && completedChapters == totalChapters,
    };
  }

  /// Get list of all books with translation progress
  Future<List<Map<String, dynamic>>> getAllBooksWithProgress() async {
    final books = await db.metadataDao.getAllBooks();
    final result = <Map<String, dynamic>>[];

    for (final book in books) {
      final progress = await getTranslationProgress(book.id);
      result.add({
        'book': book,
        'progress': progress,
      });
    }

    return result;
  }

  /// Check if a chapter has been translated
  Future<bool> isChapterTranslated({
    required String bookId,
    required int chapterIndex,
  }) async {
    final chapter = await getTranslatedChapter(bookId, chapterIndex);
    return chapter != null;
  }

  /// Get total character count for a book's translated chapters
  Future<int> getTranslatedCharacterCount(String bookId) async {
    final chapters = await db.chapterDao.getTranslatedChaptersForBook(bookId);
    return chapters.fold<int>(
      0,
      (sum, ch) => sum + ch.translatedContent.length,
    );
  }

  /// Stream of all translated chapters for a book (reactive)
  Stream<List<TranslatedChapterData>> watchTranslatedChapters(String bookId) {
    return db.chapterDao.watchTranslatedChaptersForBook(bookId);
  }
}
