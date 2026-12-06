import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:drift_row_sync/testing/memory_row_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/sync/sync_tables.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import '../helpers/tiny_epub.dart';

/// One device: its own database, syncing through the shared [log].
class _Device {
  _Device._(this.db, this.sync);

  final AppDatabase db;
  final RowSync sync;

  static Future<_Device> open(String name, RowLog log) async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final sync = RowSync(db, honyakuSyncTables(), device: name, log: log);
    await sync.install();
    return _Device._(db, sync);
  }

  Future<List<Map<String, Object?>>> rows(String sql) async => [
    for (final row in await db.customSelect(sql).get()) row.data,
  ];
}

void main() {
  late Directory tmp;
  late MemoryRowLog log;
  final devices = <_Device>[];

  setUp(() async {
    BookPaths.clear();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tmp = await Directory.systemTemp.createTemp('sync_tables_test');
    log = MemoryRowLog();
  });
  tearDown(() async {
    for (final d in devices) {
      await d.db.close();
    }
    devices.clear();
    await tmp.delete(recursive: true);
  });

  Future<_Device> device(String name) async {
    final d = await _Device.open(name, log);
    devices.add(d);
    return d;
  }

  /// Imports the tiny EPUB on [d] into a series named "Saga", with a
  /// glossary term, and translates its first content batch. Every import
  /// in a test is the same file, so the same book.
  Future<Book> importBook(_Device d) async {
    final existing = File('${tmp.path}/tiny.epub');
    final file = await existing.exists()
        ? existing
        : await writeTinyEpub(existing.path);
    final project = await d.db.projectsDao.createProject('Saga');
    final book = await ProjectLibrary(
      d.db,
    ).addOrOpenFile(projectId: project, path: file.path);
    await BookStructure(
      repository: TranslationRepository(db: d.db),
      images: BookImageStore(
        d.db,
        directory: () async => Directory('${tmp.path}/images_a'),
      ),
    ).storeFromFile(bookId: book.id, path: file.path, maxBatchChars: 10000);
    await d.db.glossaryDao.batchInsertEntries([
      GlossaryEntriesCompanion.insert(
        term: '勇者',
        preferredEn: 'Hero',
        aliases: [],
        updatedAt: DateTime(2026),
        projectId: Value(project),
      ),
    ]);
    await d.db.customStatement(
      "UPDATE batches SET translated_text = 'Morning came.', "
      "is_translated = 1 WHERE book_id = ? AND batch_type = 'content'",
      [book.id],
    );
    return book;
  }

  /// The book's content as every device must see it: rows by what they
  /// are, not by local ids.
  Future<Map<String, Object?>> contentOf(_Device d, String bookId) async => {
    'book': await d.rows(
      "SELECT b.title, p.name AS series FROM books b "
      "JOIN projects p ON p.id = b.project_id WHERE b.id = '$bookId'",
    ),
    'chapters': await d.rows(
      'SELECT chapter_index, title FROM chapters '
      "WHERE book_id = '$bookId' ORDER BY chapter_index",
    ),
    'batches': await d.rows(
      'SELECT batch_index, original_text, translated_text, is_translated '
      "FROM batches WHERE book_id = '$bookId' ORDER BY batch_index",
    ),
    'junction': await d.rows(
      'SELECT c.chapter_index, b.batch_index, j.sequence_order '
      'FROM chapter_batch_junction j '
      'JOIN chapters c ON c.id = j.chapter_id '
      'JOIN batches b ON b.id = j.batch_id '
      "WHERE b.book_id = '$bookId' "
      'ORDER BY b.batch_index, j.sequence_order',
    ),
    'images': await d.rows(
      "SELECT path, sha256 FROM book_images WHERE book_id = '$bookId'",
    ),
    'glossary': await d.rows(
      'SELECT g.term, g.preferred_en, p.name AS series '
      'FROM glossary_entries g JOIN projects p ON p.id = g.project_id '
      'WHERE g.is_system = 0 ORDER BY g.term',
    ),
  };

  test(
    'a book and its series reach another device, one log per book',
    () async {
      final a = await device('a');
      final b = await device('b');
      final book = await importBook(a);

      await a.sync.sync([libraryScope, book.id]);
      expect(log.length(libraryScope), greaterThan(0));
      expect(log.length(book.id), greaterThan(0));

      await b.sync.sync([libraryScope, book.id]);
      final onA = await contentOf(a, book.id);
      expect(await contentOf(b, book.id), onA);
      expect(onA['chapters'], isNotEmpty);
      expect(onA['junction'], isNotEmpty);
      expect(onA['images'], hasLength(1));
      expect(
        (onA['batches']! as List).map((r) => (r as Map)['translated_text']),
        contains('Morning came.'),
      );

      // The built-in honorifics are one row each on both devices.
      for (final d in [a, b]) {
        final counts = await d.rows(
          'SELECT term, count(*) AS n FROM glossary_entries '
          'WHERE is_system = 1 GROUP BY term HAVING n > 1',
        );
        expect(counts, isEmpty);
      }
    },
  );

  test(
    'an edit on one device reaches the other, and so does a delete',
    () async {
      final a = await device('a');
      final b = await device('b');
      final book = await importBook(a);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);

      await b.db.customStatement(
        "UPDATE batches SET translated_text = 'Dawn broke.', revision = 1 "
        "WHERE book_id = ? AND translated_text = 'Morning came.'",
        [book.id],
      );
      await b.db.customStatement(
        "UPDATE glossary_entries SET preferred_en = 'the Brave' "
        "WHERE term = '勇者'",
      );
      await b.sync.sync([libraryScope, book.id]);
      await a.sync.sync([libraryScope, book.id]);
      expect(await contentOf(a, book.id), await contentOf(b, book.id));
      expect(
        await a.rows(
          "SELECT 1 FROM batches WHERE translated_text = 'Dawn broke.'",
        ),
        hasLength(1),
      );

      await ProjectLibrary(a.db).deleteBook(book.id);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);
      expect(await b.db.booksDao.getBook(book.id), isNull);
      expect(await b.rows('SELECT 1 FROM chapters'), isEmpty);
      expect(await b.rows('SELECT 1 FROM batches'), isEmpty);
      expect(await b.rows('SELECT 1 FROM chapter_batch_junction'), isEmpty);
      expect(await b.rows('SELECT 1 FROM book_images'), isEmpty);
    },
  );

  test('the same book imported on two devices before they synced comes '
      'together as one', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    final again = await importBook(b);
    expect(again.id, book.id, reason: 'a book id names the book');
    // b translated the same batch its own way.
    await b.db.customStatement(
      "UPDATE batches SET translated_text = 'Dawn came.' "
      "WHERE book_id = ? AND translated_text = 'Morning came.'",
      [book.id],
    );

    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    final onA = await contentOf(a, book.id);
    expect(await contentOf(b, book.id), onA);
    expect(onA['chapters'], isNotEmpty);
    for (final d in [a, b]) {
      expect(
        await d.rows(
          "SELECT 1 FROM batches WHERE translated_text = 'Dawn came.'",
        ),
        hasLength(1),
        reason: 'the later translation wins on both',
      );
    }
  });

  test(
    'a book deleted and imported again comes back on the other device',
    () async {
      final a = await device('a');
      final b = await device('b');
      final book = await importBook(a);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);
      final before = await contentOf(b, book.id);

      await ProjectLibrary(a.db).deleteBook(book.id);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);
      expect(await b.db.booksDao.getBook(book.id), isNull);

      await importBook(a);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);
      expect(await b.db.booksDao.getBook(book.id), isNotNull);
      final after = await contentOf(b, book.id);
      expect(after['chapters'], before['chapters']);
      expect(after['batches'], before['batches']);
      expect(after['junction'], before['junction']);
      expect(after['images'], before['images']);
    },
  );

  test('moving a book to another series is a change to the book', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);

    final other = await a.db.projectsDao.createProject('Side stories');
    await a.db.booksDao.setProject(book.id, other);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);

    expect(
      await b.rows(
        'SELECT p.name FROM books b JOIN projects p ON p.id = b.project_id',
      ),
      [
        {'name': 'Side stories'},
      ],
    );
  });

  test('the registry names only columns the database has', () async {
    final d = await device('a');
    for (final table in honyakuSyncTables()) {
      final columns = {
        for (final row in await d.rows('PRAGMA table_info(${table.name})'))
          row['name'],
      };
      expect(
        columns,
        containsAll({...table.columns, table.uid, table.key}),
        reason: table.name,
      );
      // A row from another device carries only the synced columns, so
      // every column it must have is one of them.
      final required = {
        for (final row in await d.rows('PRAGMA table_info(${table.name})'))
          if (row['notnull'] == 1 &&
              row['dflt_value'] == null &&
              row['pk'] == 0)
            row['name'],
      };
      expect(table.columns, containsAll(required), reason: table.name);
    }
  });

  test('a database from before sync ids gets them', () async {
    final file = File('${tmp.path}/v19.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.projectsDao.createProject('Saga');
    await first.close();

    const tables = [
      'projects',
      'glossary_entries',
      'chapters',
      'batches',
      'chapter_batch_junction',
      'book_images',
    ];
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) {
            for (final table in tables) {
              raw.execute('ALTER TABLE $table DROP COLUMN uid');
            }
            raw.execute('PRAGMA user_version = 19');
          },
        ),
      ),
    );
    addTearDown(db.close);

    expect((await db.projectsDao.getProjects()).single.name, 'Saga');
    for (final table in tables) {
      final columns = await db.customSelect('PRAGMA table_info($table)').get();
      expect(
        columns.map((c) => c.read<String>('name')),
        contains('uid'),
        reason: table,
      );
    }
    final honorifics = await db
        .customSelect(
          'SELECT term, uid FROM glossary_entries WHERE is_system = 1',
        )
        .get();
    expect(honorifics, isNotEmpty);
    for (final row in honorifics) {
      expect(row.read<String>('uid'), 'honorific-${row.read<String>('term')}');
    }
  });

  test('shelves, what is on them and read as is reach the other device; '
      'a shelf made on both by the same name is one shelf', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    final reading = await a.db.shelvesDao.createShelf('Reading');
    await a.db.shelvesDao.addToShelf(reading, book.projectId!);
    await a.db.booksDao.setReadAsIs(book.id, true);
    // b made a shelf of the same name before they synced.
    await b.db.shelvesDao.createShelf('reading');
    await b.db.shelvesDao.createShelf('To read');

    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);

    for (final d in [a, b]) {
      final names = [
        for (final s in await d.db.shelvesDao.getShelves())
          s.name.toLowerCase(),
      ];
      expect(names..sort(), ['reading', 'to read']);
      final onShelf = await d.rows(
        'SELECT s.name, p.name AS series FROM shelf_series e '
        'JOIN shelves s ON s.id = e.shelf_id '
        'JOIN projects p ON p.id = e.project_id',
      );
      expect(onShelf, hasLength(1));
      expect(onShelf.single['series'], 'Saga');
      expect((await d.db.booksDao.getBook(book.id))!.readAsIs, isTrue);
    }

    // Taking the series off the shelf on b takes it off on a.
    final onB = await b.db.shelvesDao.getShelves();
    final shelfOnB = onB.firstWhere((s) => s.name.toLowerCase() == 'reading');
    final seriesOnB = (await b.db.booksDao.getBook(book.id))!.projectId!;
    await b.db.shelvesDao.removeFromShelf(shelfOnB.id, seriesOnB);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    expect(await a.rows('SELECT 1 FROM shelf_series'), isEmpty);
  });
}
