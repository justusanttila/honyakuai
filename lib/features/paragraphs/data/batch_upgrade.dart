import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../domain/batch_conversion.dart';

/// Reads what schema 26 stored of [bookId] from [db], as paragraphs. Raw
/// SQL, as the tables are no longer in the app's own schema: the upgrade
/// reads them from the app's database, and a book that only the cloud's
/// old log has from a database made for it.
Future<List<ConvertedChapter>> readStoredBatches(
  DatabaseConnectionUser db,
  String bookId,
) async {
  final of = [Variable.withString(bookId)];
  final chapters = [
    for (final row
        in await db
            .customSelect(
              'SELECT id, image_refs, translated_html FROM chapters '
              'WHERE book_id = ? ORDER BY chapter_index',
              variables: of,
            )
            .get())
      StoredChapter(
        id: row.read<int>('id'),
        imageRefs: _strings(row.read<String>('image_refs')),
        translatedHtml: row.readNullable<String>('translated_html'),
      ),
  ];
  final places = <int, List<({int chapterId, int part})>>{};
  for (final row
      in await db
          .customSelect(
            'SELECT j.batch_id, j.chapter_id, j.part_number '
            'FROM chapter_batch_junction j JOIN batches b '
            'ON b.id = j.batch_id WHERE b.book_id = ? '
            'ORDER BY j.batch_id, j.sequence_order, j.id',
            variables: of,
          )
          .get()) {
    (places[row.read<int>('batch_id')] ??= []).add((
      chapterId: row.read<int>('chapter_id'),
      part: row.readNullable<int>('part_number') ?? 0,
    ));
  }
  final batches = [
    for (final row
        in await db
            .customSelect(
              'SELECT * FROM batches WHERE book_id = ? '
              "AND batch_type <> 'metadata' ORDER BY batch_index",
              variables: of,
            )
            .get())
      StoredBatch(
        batchIndex: row.read<int>('batch_index'),
        chapters: places[row.read<int>('id')] ?? const [],
        originalText: row.read<String>('original_text'),
        translatedText: row.read<String>('translated_text'),
        isTranslated: row.read<int>('is_translated') == 1,
        sourceMarkdown: row.read<String>('source_markdown'),
        translatedMarkdown: row.read<String>('translated_markdown'),
        issues: row.read<String>('issues'),
      ),
  ];
  if (batches.isEmpty && chapters.every((c) => c.translatedHtml == null)) {
    return const [];
  }
  return Isolate.run(() => convertBatches(chapters, batches));
}

List<String> _strings(String json) {
  try {
    final list = jsonDecode(json);
    return list is List ? [for (final item in list) '$item'] : [];
  } on FormatException {
    return [];
  }
}

/// Writes [chapters] to the paragraph tables of [db], under the ids
/// [chapterIds] gives their chapters there (their own by default).
Future<void> writeConverted(
  DatabaseConnectionUser db,
  List<ConvertedChapter> chapters, {
  Map<int, int>? chapterIds,
}) async {
  final row = await db
      .customSelect('SELECT COALESCE(MAX(id), 0) AS last FROM paragraphs')
      .getSingle();
  var id = row.read<int>('last');
  await db.batch((batch) {
    for (final chapter in chapters) {
      final chapterId = chapterIds == null
          ? chapter.id
          : chapterIds[chapter.id];
      if (chapterId == null) continue;
      batch.customStatement(
        'UPDATE chapters SET paragraph_count = ?, image_refs = ? '
        'WHERE id = ?',
        [chapter.paragraphCount, jsonEncode(chapter.imageRefs), chapterId],
      );
      for (final (position, line) in chapter.lines.indexed) {
        id++;
        batch.customStatement(
          'INSERT INTO paragraphs (id, chapter_id, position, gap_before, '
          'joined, source, translation) VALUES (?, ?, ?, ?, ?, ?, ?)',
          [
            id,
            chapterId,
            position,
            line.gapBefore ? 1 : 0,
            line.joined ? 1 : 0,
            line.source,
            line.translation,
          ],
        );
        for (final note in line.notes) {
          batch.customStatement(
            'INSERT INTO paragraph_notes (paragraph_id, code, severity, '
            'origin, message, quote, suggestion) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [
              id,
              note.code,
              note.severity.name,
              note.origin.name,
              note.message,
              note.quote,
              note.suggestion,
            ],
          );
        }
      }
    }
  });
}

/// The steps of schema 27 between the new tables and the end of the old
/// ones: every book's batches become paragraphs, the old tables and
/// columns go, and sync starts a new log for each book.
Future<void> convertAllBatches(DatabaseConnectionUser db) async {
  final has = await _tables(db);
  await _detachSync(db, has);
  if (has.contains('batches')) {
    for (final book in await db.customSelect('SELECT id FROM books').get()) {
      await writeConverted(
        db,
        await readStoredBatches(db, book.read<String>('id')),
      );
    }
  }
  await db.customStatement('DROP TABLE IF EXISTS chapter_batch_junction');
  await db.customStatement('DROP TABLE IF EXISTS batches');
  await _dropColumn(db, 'chapters', 'translated_html');
  await _dropColumn(db, 'glossary_entries', 'last_seen_chapter');
  // The translator starts over from the paragraphs, and the assistant's
  // chats name paragraphs the old way: they stay to read, closed.
  if (has.contains('ai_sessions')) {
    await db.customStatement(
      "DELETE FROM ai_sessions WHERE kind = 'translator'",
    );
    await db.customStatement('UPDATE ai_sessions SET active = 0');
  }
}

/// In `sync_meta`: the books converted here whose new log this device has
/// not looked for yet, by [convertedKey]. The value is `edited` where
/// something written here had not reached the old log.
const convertedPrefix = 'converted:';
String convertedKey(String bookId) => '$convertedPrefix$bookId';

/// Takes the sync triggers off, as they name columns that go (the next
/// `install` makes today's), and forgets the books' old logs: their rows go
/// to new ones, whole.
Future<void> _detachSync(DatabaseConnectionUser db, Set<String> has) async {
  for (final row
      in await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'trigger' AND "
            "(name LIKE 'sync\\_%' ESCAPE '\\' "
            "OR name LIKE 'honyakuai\\_cover%' ESCAPE '\\')",
          )
          .get()) {
    await db.customStatement('DROP TRIGGER "${row.read<String>('name')}"');
  }
  if (!has.contains('sync_rows')) return;
  const perBook =
      "('chapters', 'batches', 'chapter_batch_junction', "
      "'book_images')";
  await db.customStatement('''
    INSERT OR REPLACE INTO sync_meta (key, value)
    SELECT '$convertedPrefix' || b.id, CASE
      WHEN EXISTS (SELECT 1 FROM sync_pending p WHERE p.scope = b.id)
        OR EXISTS (
          SELECT 1 FROM sync_outbox o WHERE o.tbl IN $perBook
          AND substr(o.uid, 1, length(b.id) + 1) = b.id || '/'
        )
      THEN 'edited' ELSE 'same' END
    FROM books b
    WHERE EXISTS (SELECT 1 FROM sync_rows r WHERE r.scope = b.id)
  ''');
  await db.customStatement('DELETE FROM sync_outbox WHERE tbl IN $perBook');
  for (final table in ['sync_clocks', 'sync_refs', 'sync_spared']) {
    if (!has.contains(table)) continue;
    await db.customStatement('DELETE FROM $table WHERE tbl IN $perBook');
  }
  for (final table in ['sync_rows', 'sync_tombstones']) {
    await db.customStatement('DELETE FROM $table WHERE tbl IN $perBook');
  }
  for (final table in ['sync_pending', 'sync_parked', 'sync_scopes']) {
    await db.customStatement("DELETE FROM $table WHERE scope <> 'library'");
  }
}

Future<Set<String>> _tables(DatabaseConnectionUser db) async => {
  for (final row
      in await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get())
    row.read<String>('name'),
};

Future<void> _dropColumn(
  DatabaseConnectionUser db,
  String table,
  String column,
) async {
  final columns = await db.customSelect('PRAGMA table_info($table)').get();
  if (columns.any((c) => c.read<String>('name') == column)) {
    await db.customStatement('ALTER TABLE $table DROP COLUMN $column');
  }
}
