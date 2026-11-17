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

  /// The book's batches with their chapters, in order, without the text:
  /// what the chapter list shows. One query, so a book of a thousand
  /// chapters loads quickly and does not read the whole novel's text.
  Future<List<BatchOutlineRow>> getBatchOutline(String bookId) async {
    final rows = await customSelect(
      '''
      SELECT b.id AS batch_id, b.batch_index, b.batch_type,
             length(b.original_text) AS original_length,
             c.chapter_index, c.title, c.translated_title, c.html_prefix,
             c.html_suffix, c.source_href, c.original_filename, c.image_refs
      FROM batches b
      LEFT JOIN chapter_batch_junction j ON j.batch_id = b.id
      LEFT JOIN chapters c ON c.id = j.chapter_id
      WHERE b.book_id = ?
      ORDER BY b.batch_index ASC, j.sequence_order ASC
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {batches, chapterBatchJunction, chapters},
    ).get();
    return [
      for (final row in rows)
        BatchOutlineRow(
          batchId: row.read<int>('batch_id'),
          batchIndex: row.read<int>('batch_index'),
          batchType: row.read<String>('batch_type'),
          originalLength: row.read<int?>('original_length') ?? 0,
          chapterIndex: row.read<int?>('chapter_index'),
          title: row.read<String?>('title') ?? '',
          translatedTitle: row.read<String?>('translated_title') ?? '',
          htmlPrefix: row.read<String?>('html_prefix') ?? '',
          htmlSuffix: row.read<String?>('html_suffix') ?? '',
          sourceHref: row.read<String?>('source_href') ?? '',
          originalFilename: row.read<String?>('original_filename'),
          imageRefs: row.read<String?>('image_refs') ?? '[]',
        ),
    ];
  }

  /// The chapter titles of each of the book's batches, by batch id, in
  /// chapter order: the translated title where there is one, else the
  /// original. Batches without linked chapters are left out.
  Selectable<(int, String)> _batchTitles(String bookId) {
    return customSelect(
      '''
      SELECT j.batch_id, c.title, c.translated_title
      FROM batches b
      JOIN chapter_batch_junction j ON j.batch_id = b.id
      JOIN chapters c ON c.id = j.chapter_id
      WHERE b.book_id = ?
      ORDER BY j.batch_id ASC, j.sequence_order ASC
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {batches, chapterBatchJunction, chapters},
    ).map((row) {
      final translated = (row.read<String?>('translated_title') ?? '').trim();
      return (
        row.read<int>('batch_id'),
        translated.isNotEmpty ? translated : row.read<String?>('title') ?? '',
      );
    });
  }

  static Map<int, List<String>> _byBatch(List<(int, String)> rows) {
    final titles = <int, List<String>>{};
    for (final (batchId, title) in rows) {
      (titles[batchId] ??= []).add(title);
    }
    return titles;
  }

  /// See [_batchTitles].
  Future<Map<int, List<String>>> getChapterTitlesByBatch(String bookId) async =>
      _byBatch(await _batchTitles(bookId).get());

  /// [getChapterTitlesByBatch], again whenever a batch, link or chapter
  /// changes, such as a title translated or edited by hand.
  Stream<Map<int, List<String>>> watchChapterTitlesByBatch(String bookId) =>
      _batchTitles(bookId).watch().map(_byBatch);

  /// Whether the book has any chapters stored.
  Future<bool> bookHasChapters(String bookId) async {
    final row = await customSelect(
      'SELECT EXISTS(SELECT 1 FROM chapters WHERE book_id = ?) AS has',
      variables: [Variable.withString(bookId)],
      readsFrom: {chapters},
    ).getSingle();
    return row.read<bool>('has');
  }

  /// The indices of the book's chapters whose batches are all translated.
  /// Reads only the indices, so it is cheap to run after every change.
  Stream<Set<int>> watchTranslatedChapterIndices(String bookId) {
    return customSelect(
      '''
      SELECT c.chapter_index
      FROM chapters c
      WHERE c.book_id = ?
        AND EXISTS (
          SELECT 1 FROM chapter_batch_junction j WHERE j.chapter_id = c.id
        )
        AND NOT EXISTS (
          SELECT 1
          FROM chapter_batch_junction j
          INNER JOIN batches b ON b.id = j.batch_id
          WHERE j.chapter_id = c.id AND b.is_translated = 0
        )
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {chapters, chapterBatchJunction, batches},
    ).watch().map(
      (rows) => {for (final row in rows) row.read<int>('chapter_index')},
    );
  }

  /// Per book: the chapters stored and how many of them are translated.
  /// Books with no chapters stored yet are left out.
  Stream<Map<String, ({int stored, int translated})>> watchChapterCounts() {
    return customSelect(
      '''
      SELECT c.book_id AS book_id,
        COUNT(*) AS stored,
        SUM(CASE WHEN EXISTS (
            SELECT 1 FROM chapter_batch_junction j WHERE j.chapter_id = c.id
          ) AND NOT EXISTS (
            SELECT 1
            FROM chapter_batch_junction j
            INNER JOIN batches b ON b.id = j.batch_id
            WHERE j.chapter_id = c.id AND b.is_translated = 0
          ) THEN 1 ELSE 0 END) AS translated
      FROM chapters c
      GROUP BY c.book_id
      ''',
      readsFrom: {chapters, chapterBatchJunction, batches},
    ).watch().map(
      (rows) => {
        for (final row in rows)
          row.read<String>('book_id'): (
            stored: row.read<int>('stored'),
            translated: row.read<int>('translated'),
          ),
      },
    );
  }

  /// The indices of the book's translated batches, without their text.
  Stream<Set<int>> watchTranslatedBatchIndices(String bookId) {
    return customSelect(
      'SELECT batch_index FROM batches '
      'WHERE book_id = ? AND is_translated = 1',
      variables: [Variable.withString(bookId)],
      readsFrom: {batches},
    ).watch().map(
      (rows) => {for (final row in rows) row.read<int>('batch_index')},
    );
  }

  /// Whether any content batch of the book is translated.
  Stream<bool> watchHasTranslatedContent(String bookId) {
    return customSelect(
      '''
      SELECT EXISTS(
        SELECT 1 FROM batches
        WHERE book_id = ? AND batch_type = 'content' AND is_translated = 1
      ) AS has
      ''',
      variables: [Variable.withString(bookId)],
      readsFrom: {batches},
    ).watchSingle().map((row) => row.read<bool>('has'));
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
    final row = await customSelect(
      '''
      SELECT
        COUNT(*) AS total_links,
        COALESCE(SUM(CASE WHEN b.is_translated = 1 THEN 1 ELSE 0 END), 0) AS translated_links
      FROM chapter_batch_junction j
      INNER JOIN batches b ON b.id = j.batch_id
      WHERE j.chapter_id = ?
      ''',
      variables: [Variable.withInt(chapterId)],
      readsFrom: {chapterBatchJunction, batches},
    ).getSingle();

    final totalLinks = row.read<int>('total_links');
    final translatedLinks = row.read<int>('translated_links');
    return totalLinks > 0 && translatedLinks == totalLinks;
  }
}

/// One chapter of one batch in [ChapterBatchJunctionDao.getBatchOutline].
/// A batch without chapters has one row with a null [chapterIndex].
class BatchOutlineRow {
  const BatchOutlineRow({
    required this.batchId,
    required this.batchIndex,
    required this.batchType,
    required this.originalLength,
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    required this.htmlPrefix,
    required this.htmlSuffix,
    required this.sourceHref,
    required this.originalFilename,
    required this.imageRefs,
  });

  final int batchId;
  final int batchIndex;
  final String batchType;
  final int originalLength;
  final int? chapterIndex;
  final String title;
  final String translatedTitle;
  final String htmlPrefix;
  final String htmlSuffix;
  final String sourceHref;
  final String? originalFilename;
  final String imageRefs;
}
