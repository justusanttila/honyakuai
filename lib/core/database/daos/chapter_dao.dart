import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/chapter_summary_table.dart';
import '../tables/translated_chapter_table.dart';

part 'chapter_dao.g.dart';

@DriftAccessor(tables: [ChapterSummaries, TranslatedChapters])
class ChapterDao extends DatabaseAccessor<AppDatabase> with _$ChapterDaoMixin {
  ChapterDao(super.db);

  // ========== Chapter Summaries ==========

  /// Insert or update chapter summary
  Future<int> upsertChapterSummary(ChapterSummariesCompanion summary) =>
      into(chapterSummaries).insertOnConflictUpdate(summary);

  /// Insert or update chapter summary by (bookId, chapterIndex) unique key.
  /// Handles cases where the unique key may cause a conflict with a different primary key.
  Future<int> upsertChapterSummaryByBookAndIndex(
      ChapterSummariesCompanion summary) async {
    final bookId = summary.bookId.value;
    final chapterIndex = summary.chapterIndex.value;

    final existing = await getChapterSummary(bookId, chapterIndex);
    if (existing != null) {
      await (update(chapterSummaries)
            ..where((t) =>
                t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
          .write(summary);
      return existing.id;
    } else {
      return into(chapterSummaries).insert(summary);
    }
  }

  /// Get all summaries for a book
  Future<List<ChapterSummaryData>> getSummariesForBook(String bookId) =>
      (select(chapterSummaries)
            ..where((t) => t.bookId.equals(bookId))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .get();

  /// Get a specific chapter summary
  Future<ChapterSummaryData?> getChapterSummary(
          String bookId, int chapterIndex) =>
      (select(chapterSummaries)
            ..where((t) =>
                t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
          .getSingleOrNull();

  /// Delete summaries for a book
  Future<void> deleteSummariesForBook(String bookId) =>
      (delete(chapterSummaries)..where((t) => t.bookId.equals(bookId))).go();

  /// Delete multiple chapter summaries by indices
  Future<void> deleteChapterSummariesByIndices(
      String bookId, List<int> chapterIndices) async {
    await batch((batch) {
      for (final index in chapterIndices) {
        batch.deleteWhere<$ChapterSummariesTable, ChapterSummaryData>(
          chapterSummaries,
          (t) => t.bookId.equals(bookId) & t.chapterIndex.equals(index),
        );
      }
    });
  }

  // ========== Translated Chapters ==========

  /// Insert or update translated chapter (by primary key)
  Future<int> upsertTranslatedChapter(TranslatedChaptersCompanion chapter) =>
      into(translatedChapters).insertOnConflictUpdate(chapter);

  /// Insert or update translated chapter by (bookId, chapterIndex) unique key.
  /// This handles the case where an INSERT would violate the unique constraint
  /// on (bookId, chapterIndex) but the primary key `id` differs.
  Future<int> upsertTranslatedChapterByBookAndIndex(
      TranslatedChaptersCompanion chapter) async {
    final bookId = chapter.bookId.value;
    final chapterIndex = chapter.chapterIndex.value;

    final existing = await getTranslatedChapter(bookId, chapterIndex);
    if (existing != null) {
      // Update existing row
      await (update(translatedChapters)
            ..where((t) =>
                t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
          .write(chapter);

      return existing.id;
    } else {
      // Insert new row
      return into(translatedChapters).insert(chapter);
    }
  }

  /// Get all translated chapters for a book
  Future<List<TranslatedChapterData>> getTranslatedChaptersForBook(
          String bookId) =>
      (select(translatedChapters)
            ..where((t) => t.bookId.equals(bookId))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .get();

  /// Get a specific translated chapter
  Future<TranslatedChapterData?> getTranslatedChapter(
          String bookId, int chapterIndex) =>
      (select(translatedChapters)
            ..where((t) =>
                t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
          .getSingleOrNull();

  /// Get all translated chapters (across all books)
  Future<List<TranslatedChapterData>> getAllTranslatedChapters() =>
      select(translatedChapters).get();

  /// Get translated chapters that haven't been exported
  Future<List<TranslatedChapterData>> getUnexportedChapters(String bookId) =>
      (select(translatedChapters)
            ..where((t) => t.bookId.equals(bookId) & t.isExported.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .get();

  /// Mark chapters as exported
  Future<void> markChaptersAsExported(
      String bookId, List<int> chapterIndices) async {
    await batch((batch) {
      for (final index in chapterIndices) {
        batch.update(
          translatedChapters,
          const TranslatedChaptersCompanion(isExported: Value(true)),
          where: ($TranslatedChaptersTable t) =>
              t.bookId.equals(bookId) & t.chapterIndex.equals(index),
        );
      }
    });
  }

  /// Delete translated chapters for a book
  Future<void> deleteTranslatedChaptersForBook(String bookId) =>
      (delete(translatedChapters)..where((t) => t.bookId.equals(bookId))).go();

  /// Delete a single translated chapter
  Future<void> deleteTranslatedChapter(String bookId, int chapterIndex) =>
      (delete(translatedChapters)
            ..where((t) =>
                t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
          .go();

  /// Delete multiple translated chapters by indices
  Future<void> deleteTranslatedChaptersByIndices(
      String bookId, List<int> chapterIndices) async {
    await batch((batch) {
      for (final index in chapterIndices) {
        batch.deleteWhere<$TranslatedChaptersTable, TranslatedChapterData>(
          translatedChapters,
          (t) => t.bookId.equals(bookId) & t.chapterIndex.equals(index),
        );
      }
    });
  }

  /// Watch translated chapters for a book
  Stream<List<TranslatedChapterData>> watchTranslatedChaptersForBook(
          String bookId) =>
      (select(translatedChapters)
            ..where((t) => t.bookId.equals(bookId))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .watch();

  /// Mark a chapter as translated
  Future<void> markChapterAsTranslated(String bookId, int chapterIndex) async {
    await (update(translatedChapters)
          ..where((t) =>
              t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
        .write(const TranslatedChaptersCompanion(isTranslated: Value(true)));
  }

  /// Get untranslated chapters for a book
  Future<List<TranslatedChapterData>> getUntranslatedChapters(String bookId) =>
      (select(translatedChapters)
            ..where(
                (t) => t.bookId.equals(bookId) & t.isTranslated.equals(false))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .get();

  /// Get translated chapters for a book (only where is_translated = true)
  Future<List<TranslatedChapterData>> getTranslatedChaptersTranslatedOnly(
          String bookId) =>
      (select(translatedChapters)
            ..where(
                (t) => t.bookId.equals(bookId) & t.isTranslated.equals(true))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .get();

  /// Watch translated chapters for a book (only where is_translated = true)
  Stream<List<TranslatedChapterData>> watchTranslatedChaptersTranslatedOnly(
          String bookId) =>
      (select(translatedChapters)
            ..where(
                (t) => t.bookId.equals(bookId) & t.isTranslated.equals(true))
            ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
          .watch();
}
