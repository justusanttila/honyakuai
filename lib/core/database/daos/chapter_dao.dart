import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/chapter_summary_table.dart';
import '../tables/translated_chapter_table.dart';

part 'chapter_dao.g.dart';

@DriftAccessor(tables: [ChapterSummaries, TranslatedChapters])
class ChapterDao extends DatabaseAccessor<AppDatabase> with _$ChapterDaoMixin {
  ChapterDao(AppDatabase db) : super(db);
  
  // ========== Chapter Summaries ==========
  
  /// Insert or update chapter summary
  Future<int> upsertChapterSummary(ChapterSummariesCompanion summary) =>
    into(chapterSummaries).insertOnConflictUpdate(summary);
  
  /// Get all summaries for a book
  Future<List<ChapterSummaryData>> getSummariesForBook(String bookId) =>
    (select(chapterSummaries)
      ..where((t) => t.bookId.equals(bookId))
      ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
    .get();
  
  /// Get a specific chapter summary
  Future<ChapterSummaryData?> getChapterSummary(String bookId, int chapterIndex) =>
    (select(chapterSummaries)
      ..where((t) => t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
    .getSingleOrNull();
  
  /// Delete summaries for a book
  Future<void> deleteSummariesForBook(String bookId) =>
    (delete(chapterSummaries)..where((t) => t.bookId.equals(bookId))).go();
  
  // ========== Translated Chapters ==========
  
  /// Insert or update translated chapter
  Future<int> upsertTranslatedChapter(TranslatedChaptersCompanion chapter) =>
    into(translatedChapters).insertOnConflictUpdate(chapter);
  
  /// Get all translated chapters for a book
  Future<List<TranslatedChapterData>> getTranslatedChaptersForBook(String bookId) =>
    (select(translatedChapters)
      ..where((t) => t.bookId.equals(bookId))
      ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
    .get();
  
  /// Get a specific translated chapter
  Future<TranslatedChapterData?> getTranslatedChapter(String bookId, int chapterIndex) =>
    (select(translatedChapters)
      ..where((t) => t.bookId.equals(bookId) & t.chapterIndex.equals(chapterIndex)))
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
  Future<void> markChaptersAsExported(String bookId, List<int> chapterIndices) async {
    await batch((batch) {
      for (final index in chapterIndices) {
        batch.update(
          translatedChapters,
          TranslatedChaptersCompanion(isExported: const Value(true)),
          where: ($TranslatedChaptersTable t) => 
            t.bookId.equals(bookId) & t.chapterIndex.equals(index),
        );
      }
    });
  }
  
  /// Delete translated chapters for a book
  Future<void> deleteTranslatedChaptersForBook(String bookId) =>
    (delete(translatedChapters)..where((t) => t.bookId.equals(bookId))).go();
  
  /// Watch translated chapters for a book
  Stream<List<TranslatedChapterData>> watchTranslatedChaptersForBook(String bookId) =>
    (select(translatedChapters)
      ..where((t) => t.bookId.equals(bookId))
      ..orderBy([(t) => OrderingTerm.asc(t.chapterIndex)]))
    .watch();
  
  /// Get total cost for a book
  Future<double> getTotalCostForBook(String bookId) async {
    final query = selectOnly(translatedChapters)
      ..addColumns([translatedChapters.costUsd.sum()])
      ..where(translatedChapters.bookId.equals(bookId));
    
    final result = await query.getSingleOrNull();
    return result?.read(translatedChapters.costUsd.sum()) ?? 0.0;
  }
  
  /// Get total tokens used for a book
  Future<int> getTotalTokensForBook(String bookId) async {
    final query = selectOnly(translatedChapters)
      ..addColumns([translatedChapters.tokensUsed.sum()])
      ..where(translatedChapters.bookId.equals(bookId));
    
    final result = await query.getSingleOrNull();
    return result?.read(translatedChapters.tokensUsed.sum()) ?? 0;
  }
}
