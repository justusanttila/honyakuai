import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/chapters_table.dart';
import '../tables/batches_table.dart';
import '../tables/chapter_batch_junction_table.dart';

part 'chapter_batch_junction_dao.g.dart';

@DriftAccessor(tables: [ChapterBatchJunction, Chapters, Batches])
class ChapterBatchJunctionDao extends DatabaseAccessor<AppDatabase>
    with _$ChapterBatchJunctionDaoMixin {
  ChapterBatchJunctionDao(super.db);

  /// Link chapter to batch
  Future<int> insertJunction(ChapterBatchJunctionCompanion junction) async {
    return await into(chapterBatchJunction).insert(junction);
  }

  /// Get all chapters in a batch (with chapter details)
  Future<List<Chapter>> getChaptersForBatch(int batchId) async {
    final query = select(chapters).join([
      innerJoin(
        chapterBatchJunction,
        chapterBatchJunction.chapterId.equalsExp(chapters.id),
      ),
    ])
      ..where(chapterBatchJunction.batchId.equals(batchId))
      ..orderBy([OrderingTerm.asc(chapterBatchJunction.sequenceOrder)]);

    final results = await query.get();
    return results.map((row) => row.readTable(chapters)).toList();
  }

  /// Get all junction entries for a batch (with ordering info)
  Future<List<ChapterBatchJunctionData>> getJunctionsForBatch(
      int batchId) async {
    return (select(chapterBatchJunction)
          ..where((j) => j.batchId.equals(batchId))
          ..orderBy([(j) => OrderingTerm.asc(j.sequenceOrder)]))
        .get();
  }

  /// Get all batches for a chapter (with batch details)
  Future<List<TranslationBatch>> getBatchesForChapter(int chapterId) async {
    final query = select(batches).join([
      innerJoin(
        chapterBatchJunction,
        chapterBatchJunction.batchId.equalsExp(batches.id),
      ),
    ])
      ..where(chapterBatchJunction.chapterId.equals(chapterId))
      ..orderBy([OrderingTerm.asc(chapterBatchJunction.partNumber)]);

    final results = await query.get();
    return results.map((row) => row.readTable(batches)).toList();
  }

  /// Get all junction entries for a chapter (with part info)
  Future<List<ChapterBatchJunctionData>> getJunctionsForChapter(
      int chapterId) async {
    return (select(chapterBatchJunction)
          ..where((j) => j.chapterId.equals(chapterId))
          ..orderBy([(j) => OrderingTerm.asc(j.partNumber)]))
        .get();
  }

  /// Delete junction entry
  Future<void> deleteJunction(int junctionId) async {
    await (delete(chapterBatchJunction)..where((j) => j.id.equals(junctionId)))
        .go();
  }

  /// Delete all junctions for a chapter
  Future<void> deleteJunctionsByChapter(int chapterId) async {
    await (delete(chapterBatchJunction)
          ..where((j) => j.chapterId.equals(chapterId)))
        .go();
  }

  /// Delete all junctions for a batch
  Future<void> deleteJunctionsByBatch(int batchId) async {
    await (delete(chapterBatchJunction)
          ..where((j) => j.batchId.equals(batchId)))
        .go();
  }

  /// Delete all junctions for a book (by joining with chapters)
  Future<void> deleteJunctionsByBook(String bookId) async {
    // Retrieve chapter IDs for the book, then delete junctions matching those IDs.
    final chapterRows =
        await (select(chapters)..where((c) => c.bookId.equals(bookId))).get();
    final chapterIds = chapterRows.map((c) => c.id).toList();
    if (chapterIds.isEmpty) return;

    await (delete(chapterBatchJunction)
          ..where((j) => j.chapterId.isIn(chapterIds)))
        .go();
  }

  /// Check if a chapter is fully translated (all its batches are translated)
  Future<bool> isChapterFullyTranslated(int chapterId) async {
    final junctions = await getJunctionsForChapter(chapterId);
    if (junctions.isEmpty) return false;

    for (final junction in junctions) {
      final batch = await db.batchesDao.getBatch(junction.batchId);
      if (batch == null || !batch.isTranslated) {
        return false;
      }
    }
    return true;
  }
}
