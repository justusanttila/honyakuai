import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../core/database/app_database.dart';
import '../../../core/sync/sync_tables.dart';
import '../../paragraphs/data/batch_upgrade.dart';

/// A book's log from before its text was paragraphs: chapters, batches and
/// pictures. This device reads it for a book that no device has moved to
/// the new log yet, and never writes to it.
class OldBookLog {
  const OldBookLog(this.bookId, this.batches);

  final String bookId;

  /// The whole log, from its start.
  final List<LoggedBatch> batches;

  /// Writes the book in the log to [db] as paragraphs, as the upgrade does
  /// with the books on the device. The rows are this device's own, so they
  /// go to the book's new log. Returns false when the log has no chapters.
  Future<bool> writeTo(AppDatabase db) async {
    final old = OldBookDatabase();
    try {
      for (final statement in oldBookTables) {
        await old.customStatement(statement);
      }
      await old.customStatement('INSERT INTO books (id) VALUES (?)', [bookId]);
      final sync = RowSync(
        old,
        oldBookSyncTables,
        device: 'reader',
        log: _ReadOnlyLog(bookId, batches),
      );
      await sync.install();
      await sync.sync([bookId]);

      final converted = await readStoredBatches(old, bookId);
      final chapters = await old
          .customSelect('SELECT * FROM chapters ORDER BY chapter_index')
          .get();
      if (chapters.isEmpty) return false;
      final pictures = await old
          .customSelect('SELECT * FROM book_images')
          .get();
      await db.transaction(() async {
        final ids = <int, int>{};
        for (final chapter in chapters) {
          ids[chapter.read<int>('id')] = await db.customInsert(
            _insert('chapters', _chapterColumns),
            variables: _values(chapter, _chapterColumns),
          );
        }
        for (final picture in pictures) {
          await db.customInsert(
            _insert('book_images', _pictureColumns),
            variables: _values(picture, _pictureColumns),
          );
        }
        await writeConverted(db, converted, chapterIds: ids);
        await noteForRecheck(db, bookId);
      });
      db.notifyUpdates({
        TableUpdate.onTable(db.chapters),
        TableUpdate.onTable(db.paragraphs),
        TableUpdate.onTable(db.paragraphNotes),
        TableUpdate.onTable(db.bookImages),
      });
      return true;
    } finally {
      await old.close();
    }
  }

  static String _insert(String table, List<String> columns) =>
      'INSERT INTO $table (${columns.join(', ')}) '
      'VALUES (${List.filled(columns.length, '?').join(', ')})';

  static List<Variable> _values(QueryRow row, List<String> columns) => [
    for (final column in columns) Variable<Object>(row.data[column]),
  ];
}

const _chapterColumns = [
  'book_id',
  'chapter_index',
  'title',
  'translated_title',
  'html_prefix',
  'html_suffix',
  'source_href',
  'original_filename',
  'image_refs',
  'source_url',
];

const _pictureColumns = [
  'book_id',
  'path',
  'sha256',
  'media_type',
  'byte_size',
];

const _batchColumns = [
  'book_id',
  'batch_index',
  'batch_type',
  'original_text',
  'translated_text',
  'is_translated',
  'source_markdown',
  'translated_markdown',
  'issues',
];

/// The tables of database version 26, as far as a book's log fills them.
@visibleForTesting
const oldBookTables = [
  'CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY)',
  'CREATE TABLE chapters (id INTEGER PRIMARY KEY AUTOINCREMENT, uid TEXT, '
      'book_id TEXT NOT NULL, chapter_index INTEGER NOT NULL, '
      'title TEXT NOT NULL, translated_title TEXT NOT NULL, '
      'html_prefix TEXT NOT NULL, html_suffix TEXT NOT NULL, '
      'source_href TEXT NOT NULL, original_filename TEXT, '
      'image_refs TEXT NOT NULL, translated_html TEXT, source_url TEXT)',
  'CREATE TABLE batches (id INTEGER PRIMARY KEY AUTOINCREMENT, uid TEXT, '
      'book_id TEXT NOT NULL, batch_index INTEGER NOT NULL, '
      'batch_type TEXT NOT NULL, original_text TEXT NOT NULL, '
      'translated_text TEXT NOT NULL, is_translated INTEGER NOT NULL, '
      'source_markdown TEXT NOT NULL, translated_markdown TEXT NOT NULL, '
      'issues TEXT NOT NULL)',
  'CREATE TABLE chapter_batch_junction (id INTEGER PRIMARY KEY '
      'AUTOINCREMENT, uid TEXT, chapter_id INTEGER NOT NULL, '
      'batch_id INTEGER NOT NULL, sequence_order INTEGER NOT NULL, '
      'part_number INTEGER)',
  'CREATE TABLE book_images (id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'uid TEXT, book_id TEXT NOT NULL, path TEXT NOT NULL, '
      'sha256 TEXT NOT NULL, media_type TEXT, byte_size INTEGER)',
];

/// How those builds synced them. A web novel's Japanese came without its
/// `original_text`.
@visibleForTesting
const oldBookSyncTables = [
  SyncedTable(
    'books',
    uid: 'id',
    columns: [],
    scope: RowScope.fixed(libraryScope),
  ),
  SyncedTable(
    'chapters',
    columns: [..._chapterColumns, 'translated_html'],
    scope: RowScope.under('book_id'),
    references: {'book_id': 'books'},
    blanks: {},
    // A build from before chapters kept their page wrote none.
    localWhen: {'source_url': LocalWhen('0')},
  ),
  SyncedTable(
    'batches',
    columns: _batchColumns,
    scope: RowScope.under('book_id'),
    references: {'book_id': 'books'},
    blanks: {
      'is_translated': 0,
      'source_markdown': '[]',
      'translated_markdown': '[]',
      'issues': '[]',
    },
    blankTogether: {
      'translated_text',
      'is_translated',
      'source_markdown',
      'translated_markdown',
      'issues',
    },
    localWhen: {'original_text': LocalWhen('0', fill: '')},
  ),
  SyncedTable(
    'chapter_batch_junction',
    columns: ['chapter_id', 'batch_id', 'sequence_order', 'part_number'],
    scope: RowScope.via('batch_id'),
    references: {'chapter_id': 'chapters', 'batch_id': 'batches'},
  ),
  SyncedTable(
    'book_images',
    columns: _pictureColumns,
    scope: RowScope.under('book_id'),
    references: {'book_id': 'books'},
  ),
];

@visibleForTesting
class OldBookDatabase extends GeneratedDatabase {
  OldBookDatabase() : super(NativeDatabase.memory());

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  int get schemaVersion => 1;
}

class _ReadOnlyLog implements RowLog {
  const _ReadOnlyLog(this.bookId, this.batches);

  final String bookId;
  final List<LoggedBatch> batches;

  @override
  Future<int> commit(String scope, String id, Uint8List bytes) async => 0;

  @override
  Future<List<LoggedBatch>> after(String scope, int position) async =>
      scope == bookId
      ? [
          for (final batch in batches)
            if (batch.position > position) batch,
        ]
      : const [];
}
