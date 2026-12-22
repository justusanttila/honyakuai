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

  /// The original text of the book's first [limit] content batches, for
  /// working out what language it is in. Reads only that column.
  Future<List<String>> firstOriginalTexts(String bookId, {int limit = 3}) {
    final query = selectOnly(batches)
      ..addColumns([batches.originalText])
      ..where(
        batches.bookId.equals(bookId) & batches.batchType.equals('content'),
      )
      ..orderBy([OrderingTerm.asc(batches.batchIndex)])
      ..limit(limit);
    return query.map((row) => row.read(batches.originalText) ?? '').get();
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

  /// Stores a batch's translation with its Markdown and review result.
  /// [isTranslated] is false for a batch whose checks failed, so the next
  /// run translates it again.
  Future<void> saveReviewedTranslation(
    int batchId, {
    required String translatedText,
    required String sourceMarkdown,
    required String translatedMarkdown,
    required String reviewStatus,
    required String issues,
    required bool isTranslated,
    String chapterTitles = '[]',
  }) async {
    await customUpdate(
      'UPDATE batches SET translated_text = ?, source_markdown = ?, '
      'translated_markdown = ?, review_status = ?, issues = ?, '
      'is_translated = ?, translated_at = ?, chapter_titles = ?, '
      'revision = revision + 1 WHERE id = ?',
      variables: [
        Variable.withString(translatedText),
        Variable.withString(sourceMarkdown),
        Variable.withString(translatedMarkdown),
        Variable.withString(reviewStatus),
        Variable.withString(issues),
        Variable.withBool(isTranslated),
        Variable.withDateTime(DateTime.now()),
        Variable.withString(chapterTitles),
        Variable.withInt(batchId),
      ],
      updates: {batches},
    );
  }

  /// Replaces an edited translation. Returns false, changing nothing, when
  /// the batch's revision is no longer [expectedRevision].
  Future<bool> saveEditedTranslation(
    int batchId, {
    required int expectedRevision,
    required String translatedText,
    required String translatedMarkdown,
    required String reviewStatus,
    required String issues,
    required bool isTranslated,
  }) async {
    final changed = await customUpdate(
      'UPDATE batches SET translated_text = ?, translated_markdown = ?, '
      'review_status = ?, issues = ?, is_translated = ?, '
      'revision = revision + 1 '
      'WHERE id = ? AND revision = ?',
      variables: [
        Variable.withString(translatedText),
        Variable.withString(translatedMarkdown),
        Variable.withString(reviewStatus),
        Variable.withString(issues),
        Variable.withBool(isTranslated),
        Variable.withInt(batchId),
        Variable.withInt(expectedRevision),
      ],
      updates: {batches},
    );
    return changed == 1;
  }

  /// Saves a batch whose paragraphs were joined or split: its source changes too.
  /// Returns false, changing nothing, when the batch's revision is no
  /// longer [expectedRevision].
  Future<bool> saveJoinedParagraphs(
    int batchId, {
    required int expectedRevision,
    required String originalText,
    required String sourceMarkdown,
    required String translatedText,
    required String translatedMarkdown,
    required String reviewStatus,
    required String issues,
    required bool isTranslated,
  }) async {
    final changed = await customUpdate(
      'UPDATE batches SET original_text = ?, source_markdown = ?, '
      'translated_text = ?, translated_markdown = ?, '
      'review_status = ?, issues = ?, is_translated = ?, '
      'revision = revision + 1 '
      'WHERE id = ? AND revision = ?',
      variables: [
        Variable.withString(originalText),
        Variable.withString(sourceMarkdown),
        Variable.withString(translatedText),
        Variable.withString(translatedMarkdown),
        Variable.withString(reviewStatus),
        Variable.withString(issues),
        Variable.withBool(isTranslated),
        Variable.withInt(batchId),
        Variable.withInt(expectedRevision),
      ],
      updates: {batches},
    );
    return changed == 1;
  }

  /// Replaces a batch's issues and status without touching its text.
  Future<void> saveReview(
    int batchId, {
    required String reviewStatus,
    required String issues,
  }) async {
    await (update(batches)..where((b) => b.id.equals(batchId))).write(
      BatchesCompanion(
        reviewStatus: Value(reviewStatus),
        issues: Value(issues),
      ),
    );
  }

  Stream<List<TranslationBatch>> watchBatchesByBook(String bookId) {
    return (select(batches)
          ..where((b) => b.bookId.equals(bookId))
          ..orderBy([(b) => OrderingTerm.asc(b.batchIndex)]))
        .watch();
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
        sourceMarkdown: Value('[]'),
        translatedMarkdown: Value('[]'),
        reviewStatus: Value('pending'),
        issues: Value('[]'),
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
        sourceMarkdown: Value('[]'),
        translatedMarkdown: Value('[]'),
        reviewStatus: Value('pending'),
        issues: Value('[]'),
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
