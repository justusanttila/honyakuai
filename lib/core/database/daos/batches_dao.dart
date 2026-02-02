import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/batches_table.dart';

part 'batches_dao.g.dart';

@DriftAccessor(tables: [Batches])
class BatchesDao extends DatabaseAccessor<AppDatabase> with _$BatchesDaoMixin {
  BatchesDao(super.db);

  /// Insert new batch
  Future<int> insertBatch(BatchesCompanion batch) async {
    return await into(batches).insert(batch);
  }

  /// Update existing batch
  Future<void> updateBatch(BatchesCompanion batch) async {
    await update(batches).replace(batch);
  }

  /// Get batch by ID
  Future<TranslationBatch?> getBatch(int batchId) async {
    return (select(batches)..where((b) => b.id.equals(batchId)))
        .getSingleOrNull();
  }

  /// Get all batches for a book
  Future<List<TranslationBatch>> getBatchesByBook(String bookId) async {
    return (select(batches)
          ..where((b) => b.bookId.equals(bookId))
          ..orderBy([(b) => OrderingTerm.asc(b.batchIndex)]))
        .get();
  }

  /// Get specific batch by book and index
  Future<TranslationBatch?> getBatchByBookAndIndex(
      String bookId, int batchIndex) async {
    return (select(batches)
          ..where(
              (b) => b.bookId.equals(bookId) & b.batchIndex.equals(batchIndex)))
        .getSingleOrNull();
  }

  /// Mark batch as translated
  Future<void> markBatchAsTranslated(int batchId, String translatedText, {String summary = '', String chapterTitles = '[]'}) async {
    await (update(batches)..where((b) => b.id.equals(batchId))).write(
      BatchesCompanion(
        translatedText: Value(translatedText),
        isTranslated: const Value(true),
        translatedAt: Value(DateTime.now()),
        summary: Value(summary),
        chapterTitles: Value(chapterTitles),
      ),
    );
  }

  /// Mark batches as exported
  Future<void> markBatchesAsExported(List<int> batchIds) async {
    for (final batchId in batchIds) {
      await (update(batches)..where((b) => b.id.equals(batchId)))
          .write(const BatchesCompanion(isExported: Value(true)));
    }
  }

  /// Reset batch translation (set isTranslated to false, clear translatedText, null translatedAt, reset isExported, clear summaries)
  Future<void> resetBatchTranslation(int batchId) async {
    await (update(batches)..where((b) => b.id.equals(batchId))).write(
      const BatchesCompanion(
        isTranslated: Value(false),
        translatedText: Value(''),
        translatedAt: Value(null),
        isExported: Value(false),
        summary: Value(''),
        chapterTitles: Value('[]'),
      ),
    );
  }

  /// Reset all batches for a book
  Future<void> resetBatchesByBook(String bookId) async {
    await (update(batches)..where((b) => b.bookId.equals(bookId))).write(
      const BatchesCompanion(
        isTranslated: Value(false),
        translatedText: Value(''),
        translatedAt: Value(null),
        isExported: Value(false),
        summary: Value(''),
        chapterTitles: Value('[]'),
      ),
    );
  }

  /// Get untranslated batches for a book
  Future<List<TranslationBatch>> getUntranslatedBatches(String bookId) async {
    return (select(batches)
          ..where((b) => b.bookId.equals(bookId) & b.isTranslated.equals(false))
          ..orderBy([(b) => OrderingTerm.asc(b.batchIndex)]))
        .get();
  }

  /// Delete batch
  Future<void> deleteBatch(int batchId) async {
    await (delete(batches)..where((b) => b.id.equals(batchId))).go();
  }

  /// Delete all batches for a book
  Future<void> deleteBatchesByBook(String bookId) async {
    await (delete(batches)..where((b) => b.bookId.equals(bookId))).go();
  }

  /// Get translation progress (count of translated batches)
  Future<int> getTranslatedBatchCount(String bookId) async {
    final result = await (selectOnly(batches)
          ..addColumns([batches.id.count()])
          ..where(batches.bookId.equals(bookId) &
              batches.isTranslated.equals(true)))
        .getSingle();
    return result.read(batches.id.count()) ?? 0;
  }

  /// Get total batch count for a book
  Future<int> getTotalBatchCount(String bookId) async {
    final result = await (selectOnly(batches)
          ..addColumns([batches.id.count()])
          ..where(batches.bookId.equals(bookId)))
        .getSingle();
    return result.read(batches.id.count()) ?? 0;
  }

  /// Watch translated batches for a book
  Stream<List<TranslationBatch>> watchTranslatedBatches(String bookId) {
    return (select(batches)
          ..where((b) => b.bookId.equals(bookId) & b.isTranslated.equals(true))
          ..orderBy([(b) => OrderingTerm.asc(b.batchIndex)]))
        .watch();
  }

  /// Watch all batches (for reactive chapter translation status)
  Stream<List<TranslationBatch>> watchAllBatches() {
    return select(batches).watch();
  }
}
