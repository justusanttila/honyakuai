import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/tables/translated_chapter_table.dart';
import '../../../core/database/tables/chapter_summary_table.dart';
import '../../../core/database/tables/book_metadata_table.dart';

/// Repository for managing translated chapters in the database
class TranslationRepository {
  final AppDatabase db;

  TranslationRepository({required this.db});

  /// Save a translated chapter to the database
  Future<void> saveTranslatedChapter({
    required String bookId,
    required String chapterId,
    required String chapterTitle,
    required String originalHtml,
    required String translatedHtml,
    required String sourceHref,
    int? chapterIndex,
  }) async {
    final chapter = TranslatedChaptersCompanion.insert(
      bookId: bookId,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      originalHtml: originalHtml,
      translatedHtml: translatedHtml,
      sourceHref: sourceHref,
      chapterIndex: Value(chapterIndex),
      translatedAt: DateTime.now(),
    );

    await db.chapterDao.saveTranslatedChapter(chapter);
  }

  /// Get a translated chapter by book and chapter ID
  Future<TranslatedChapter?> getTranslatedChapter({
    required String bookId,
    required String chapterId,
  }) async {
    return await db.chapterDao.getTranslatedChapter(
      bookId: bookId,
      chapterId: chapterId,
    );
  }

  /// Get all translated chapters for a book
  Future<List<TranslatedChapter>> getTranslatedChaptersForBook(
    String bookId,
  ) async {
    return await db.chapterDao.getTranslatedChaptersForBook(bookId);
  }

  /// Save chapter summary (TOC entry)
  Future<void> saveChapterSummary({
    required String bookId,
    required String chapterId,
    required String chapterTitle,
    required String sourceHref,
    int? chapterIndex,
    String? translatedTitle,
  }) async {
    final summary = ChapterSummariesCompanion.insert(
      bookId: bookId,
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      sourceHref: sourceHref,
      chapterIndex: Value(chapterIndex),
      translatedTitle: Value(translatedTitle),
    );

    await db.chapterDao.saveChapterSummary(summary);
  }

  /// Get all chapter summaries for a book
  Future<List<ChapterSummary>> getChapterSummaries(String bookId) async {
    return await db.chapterDao.getChapterSummariesForBook(bookId);
  }

  /// Save book metadata
  Future<void> saveBookMetadata({
    required String bookId,
    required String title,
    required String author,
    String? coverImagePath,
    String? sourceLanguage,
    String? targetLanguage,
    Map<String, dynamic>? metadata,
  }) async {
    final book = BookMetadataCompanion.insert(
      bookId: bookId,
      title: title,
      author: author,
      coverImagePath: Value(coverImagePath),
      sourceLanguage: Value(sourceLanguage),
      targetLanguage: Value(targetLanguage),
      metadata: Value(metadata),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await db.metadataDao.saveBookMetadata(book);
  }

  /// Get book metadata by ID
  Future<BookMetadata?> getBookMetadata(String bookId) async {
    return await db.metadataDao.getBookMetadata(bookId);
  }

  /// Update book metadata
  Future<void> updateBookMetadata({
    required String bookId,
    String? title,
    String? author,
    String? coverImagePath,
    Map<String, dynamic>? metadata,
  }) async {
    await db.metadataDao.updateBookMetadata(
      bookId: bookId,
      title: title,
      author: author,
      coverImagePath: coverImagePath,
      metadata: metadata,
    );
  }

  /// Delete a translated chapter
  Future<void> deleteTranslatedChapter({
    required String bookId,
    required String chapterId,
  }) async {
    await db.chapterDao.deleteTranslatedChapter(
      bookId: bookId,
      chapterId: chapterId,
    );
  }

  /// Delete all translated chapters for a book
  Future<void> deleteAllChaptersForBook(String bookId) async {
    await db.chapterDao.deleteAllChaptersForBook(bookId);
  }

  /// Delete book and all its chapters
  Future<void> deleteBook(String bookId) async {
    await db.metadataDao.deleteBook(bookId);
    await db.chapterDao.deleteAllChaptersForBook(bookId);
  }

  /// Get translation progress for a book
  Future<Map<String, dynamic>> getTranslationProgress(String bookId) async {
    final summaries = await db.chapterDao.getChapterSummariesForBook(bookId);
    final translated =
        await db.chapterDao.getTranslatedChaptersForBook(bookId);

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
      final progress = await getTranslationProgress(book.bookId);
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
    required String chapterId,
  }) async {
    final chapter = await getTranslatedChapter(
      bookId: bookId,
      chapterId: chapterId,
    );
    return chapter != null;
  }

  /// Get total character count for a book's translated chapters
  Future<int> getTranslatedCharacterCount(String bookId) async {
    final chapters = await db.chapterDao.getTranslatedChaptersForBook(bookId);
    return chapters.fold<int>(
      0,
      (sum, ch) => sum + ch.translatedHtml.length,
    );
  }

  /// Stream of all translated chapters for a book (reactive)
  Stream<List<TranslatedChapter>> watchTranslatedChapters(String bookId) {
    return db.chapterDao.watchTranslatedChaptersForBook(bookId);
  }

  /// Stream of chapter summaries for a book (reactive)
  Stream<List<ChapterSummary>> watchChapterSummaries(String bookId) {
    return db.chapterDao.watchChapterSummariesForBook(bookId);
  }

  /// Stream of book metadata (reactive)
  Stream<BookMetadata?> watchBookMetadata(String bookId) {
    return db.metadataDao.watchBookMetadata(bookId);
  }
}
