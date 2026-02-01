import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/chapter_summary_table.dart';

part 'chapter_dao.g.dart';

@DriftAccessor(tables: [ChapterSummaries])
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
}
