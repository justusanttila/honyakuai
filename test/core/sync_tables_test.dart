import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:drift_row_sync/testing/memory_row_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/sync/lost_series.dart';
import 'package:honyakuai/core/sync/sync_tables.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import '../helpers/texts.dart';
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
  /// glossary term, and translates a line of it. Every import
  /// in a test is the same file, so the same book.
  Future<Book> importBook(_Device d) async {
    final existing = File('${tmp.path}/tiny.epub');
    final file = await existing.exists()
        ? existing
        : await writeTinyEpub(existing.path);
    final project = await d.db.projectsDao.createProject('Saga');
    final book = await ProjectLibrary(
      d.db,
    ).addOrOpen(projectId: project, path: file.path);
    await BookStructure(
      repository: TranslationRepository(db: d.db),
      images: BookImageStore(
        d.db,
        directory: () async => Directory('${tmp.path}/images_a'),
      ),
    ).storeFromFile(bookId: book.id, path: file.path);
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
      "UPDATE paragraphs SET translation = 'Morning came.' "
      "WHERE source = '朝が来た。'",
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
    'paragraphs': await d.rows(
      'SELECT c.chapter_index, p.position, p.source, p.translation '
      'FROM paragraphs p JOIN chapters c ON c.id = p.chapter_id '
      "WHERE c.book_id = '$bookId' ORDER BY c.chapter_index, p.position",
    ),
    'notes': await d.rows(
      'SELECT p.uid, n.code, n.message FROM paragraph_notes n '
      'JOIN paragraphs p ON p.id = n.paragraph_id ORDER BY p.uid, n.code',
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
      expect(onA['images'], hasLength(1));
      expect(
        (onA['paragraphs']! as List).map((r) => (r as Map)['translation']),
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
        "UPDATE paragraphs SET translation = 'Dawn broke.' "
        "WHERE translation = 'Morning came.'",
      );
      await b.db.customStatement(
        'INSERT INTO paragraph_notes (paragraph_id, code, severity, origin, '
        "message) SELECT id, 'review', 'warning', 'review', 'Flat' "
        "FROM paragraphs WHERE translation = 'Dawn broke.'",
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
          "SELECT 1 FROM paragraphs WHERE translation = 'Dawn broke.'",
        ),
        hasLength(1),
      );
      expect(await a.rows('SELECT 1 FROM paragraph_notes'), hasLength(1));

      await ProjectLibrary(a.db).deleteBook(book.id);
      await a.sync.sync([libraryScope, book.id]);
      await b.sync.sync([libraryScope, book.id]);
      expect(await b.db.booksDao.getBook(book.id), isNull);
      expect(await b.rows('SELECT 1 FROM chapters'), isEmpty);
      expect(await b.rows('SELECT 1 FROM paragraphs'), isEmpty);
      expect(await b.rows('SELECT 1 FROM paragraph_notes'), isEmpty);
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
    // b translated the same line its own way.
    await b.db.customStatement(
      "UPDATE paragraphs SET translation = 'Dawn came.' "
      "WHERE translation = 'Morning came.'",
    );

    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    // a lost its series to b's and folded it into that one, which b hears.
    await b.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      expect(await d.rows("SELECT 1 FROM projects"), hasLength(1));
    }
    final onA = await contentOf(a, book.id);
    expect(await contentOf(b, book.id), onA);
    expect(onA['chapters'], isNotEmpty);
    for (final d in [a, b]) {
      expect(
        await d.rows(
          "SELECT 1 FROM paragraphs WHERE translation = 'Dawn came.'",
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
      expect(after['paragraphs'], before['paragraphs']);
      expect(after['images'], before['images']);
    },
  );

  test('a web novel sends its lines once they are translated, with the '
      'original, and its joined lines', () async {
    const novel = 'syosetu-n0001aa';
    final a = await device('a');
    final b = await device('b');
    await a.db.seedBook(novel);
    await a.db.seedChapter(
      novel,
      0,
      [('一。', 'One.'), ('二、', 'Two and three.'), ('三。', null), ('四。', null)],
      joined: {3},
    );
    await a.sync.sync([libraryScope, novel]);
    await b.sync.sync([libraryScope, novel]);

    final text = (await b.db.chapterTexts(novel)).single;
    expect(
      [for (final p in text.paragraphs) (p.alias, p.source, p.translation)],
      [('c1.1', '一。', 'One.'), ('c1.2', '二、三。', 'Two and three.')],
    );
    final counts = (await b.db.paragraphsDao.countsOf(novel)).single;
    expect(counts.lacksSource, isTrue, reason: 'the site has the rest');
    expect(counts.isTranslated, isFalse);
  });

  test('what the checks find on two devices is one note', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      await d.db.customStatement(
        'INSERT INTO paragraph_notes (paragraph_id, code, severity, origin, '
        "message, quote) SELECT id, 'glossary', 'warning', 'check', "
        "'Not as in the glossary', '勇者' FROM paragraphs "
        "WHERE translation = 'Morning came.'",
      );
    }
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      expect(await d.rows('SELECT 1 FROM paragraph_notes'), hasLength(1));
    }
  });

  test('a bookmark, a series\' honorifics and a suggested title reach the '
      'other device; the same line marked on both is one bookmark', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      await d.db.bookmarksDao.addBookmark(book.id, 0, 0);
    }
    await a.db.customStatement("UPDATE projects SET honorifics = 'drop'");
    await a.db.customStatement(
      "UPDATE chapters SET suggested_title = 'Dawn' WHERE chapter_index = 0",
    );
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      expect(await d.rows('SELECT 1 FROM bookmarks'), hasLength(1));
    }
    expect((await b.db.projectsDao.getProjects()).single.honorifics, 'drop');
    expect(
      (await b.db.chaptersDao.getChapterByBookAndIndex(
        book.id,
        0,
      ))!.suggestedTitle,
      'Dawn',
    );

    // Taken off on one, it goes from the other.
    final placed = await b.db.bookmarksDao.watchBookmarks(book.id).first;
    await b.db.bookmarksDao.removeBookmarks(placed.map((m) => m.id));
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    expect(await a.rows('SELECT 1 FROM bookmarks'), isEmpty);
  });

  test('lines that moved for one the author added move on the other device '
      'too, and the new one is a row of its own', () async {
    final a = await device('a');
    final b = await device('b');
    await a.db.seedBook('file-1');
    final chapter = await a.db.seedChapter('file-1', 0, [
      ('一。', 'One.'),
      ('三。', 'Three.'),
      ('四。', 'Four.'),
    ]);
    await a.sync.sync([libraryScope, 'file-1']);
    await b.sync.sync([libraryScope, 'file-1']);
    final rows = await a.db.paragraphsDao.rowsOf(chapter);
    await a.db.paragraphsDao.renumber({rows[1].id: 2, rows[2].id: 3});
    await a.db.paragraphsDao.insertLines(chapter, [
      for (final line in ['一。', '二。', '三。', '四。'])
        (text: line, gapBefore: false),
    ]);
    await a.sync.sync([libraryScope, 'file-1']);
    await b.sync.sync([libraryScope, 'file-1']);
    expect(await b.db.translationsOf('file-1', 0), [
      'One.',
      '',
      'Three.',
      'Four.',
    ]);
  });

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

    const tables = ['projects', 'glossary_entries', 'chapters', 'book_images'];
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

  test(
    'a database from version 27 gets bookmarks, and keeps its text',
    () async {
      final file = File('${tmp.path}/v27.sqlite');
      final first = AppDatabase.connect(
        DatabaseConnection(NativeDatabase(file)),
      );
      await first.projectsDao.createProject('Saga');
      await first.seedBook('book');
      await first.seedChapter('book', 0, [('一。', 'One.')]);
      await first.close();

      final db = AppDatabase.connect(
        DatabaseConnection(
          NativeDatabase(
            file,
            setup: (raw) => raw.execute('''
            DROP TABLE summary_lines;
            DROP TABLE bookmarks;
            ALTER TABLE books DROP COLUMN followed_at;
            ALTER TABLE books DROP COLUMN seen_chapters;
            ALTER TABLE books DROP COLUMN chapters_read;
            ALTER TABLE projects DROP COLUMN honorifics;
            ALTER TABLE chapters DROP COLUMN suggested_title;
            ALTER TABLE chapters DROP COLUMN site_number;
            PRAGMA user_version = 27;
          '''),
          ),
        ),
      );
      addTearDown(db.close);
      await db.bookmarksDao.addBookmark('book', 0, 0);
      expect(await db.bookmarksDao.watchBookmarks('book').first, hasLength(1));
      expect((await db.projectsDao.getProjects()).single.honorifics, isNull);
      final text = (await db.chapterTexts('book')).single;
      expect(text.paragraphs.single.translation, 'One.');
    },
  );

  test(
    'a database from version 28 gets summaries, and keeps its text',
    () async {
      final file = File('${tmp.path}/v28.sqlite');
      final first = AppDatabase.connect(
        DatabaseConnection(NativeDatabase(file)),
      );
      await first.seedBook('book');
      await first.seedChapter('book', 0, [('一。', 'One.')]);
      await first.close();

      final db = AppDatabase.connect(
        DatabaseConnection(
          NativeDatabase(
            file,
            setup: (raw) => raw.execute(
              'DROP TABLE summary_lines; '
              'ALTER TABLE books DROP COLUMN followed_at; '
              'ALTER TABLE books DROP COLUMN seen_chapters; '
              'ALTER TABLE books DROP COLUMN chapters_read; '
              'ALTER TABLE chapters DROP COLUMN site_number; '
              'PRAGMA user_version = 28;',
            ),
          ),
        ),
      );
      addTearDown(db.close);
      final text = (await db.chapterTexts('book')).single;
      expect(text.paragraphs.single.translation, 'One.');
      await db.summariesDao.setLine(text.paragraphs.single.id, 'It begins.');
      expect((await db.summariesDao.linesOf('book')).single.text, 'It begins.');
    },
  );

  test('a database from version 29 can follow novels, and what is followed '
      'and seen reaches the other device', () async {
    final file = File('${tmp.path}/v29.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.seedBook('book');
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'ALTER TABLE books DROP COLUMN followed_at; '
            'ALTER TABLE books DROP COLUMN seen_chapters; '
            'ALTER TABLE books DROP COLUMN chapters_read; '
            'ALTER TABLE chapters DROP COLUMN site_number; '
            'PRAGMA user_version = 29;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    expect((await db.booksDao.getBook('book'))!.followedAt, isNull);
    await db.seedChapter('book', 0, [('一。', null)]);
    expect(
      (await db.chaptersDao.getChaptersByBook('book')).single.siteNumber,
      isNull,
    );
    await db.booksDao.setFollowed('book', true, seen: 3);
    expect((await db.booksDao.getBook('book'))!.seenChapters, 3);

    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.db.booksDao.setFollowed(book.id, true, seen: 7);
    await a.sync.sync([libraryScope]);
    await b.sync.sync([libraryScope]);
    var there = (await b.db.booksDao.getBook(book.id))!;
    expect(there.followedAt, isNotNull);
    expect(there.seenChapters, 7);
    await b.db.booksDao.saveDetails(book.id, totalChapters: 9);
    await b.db.booksDao.markChaptersSeen(book.id);
    await b.sync.sync([libraryScope]);
    await a.sync.sync([libraryScope]);
    there = (await a.db.booksDao.getBook(book.id))!;
    expect(there.seenChapters, 9);
  });

  test('a database from version 31 counts as read what comes before the '
      'chapter the reader is in', () async {
    final file = File('${tmp.path}/v31.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    for (final (id, place) in [
      ('read', '{"chapter":"c9","chapterIndex":4,"at":1}'),
      ('older', '{"chapter":"c9","at":1}'),
      ('new', null),
    ]) {
      await first.seedBook(id);
      await first.customStatement(
        'UPDATE books SET reading_place = ? WHERE id = ?',
        [place, id],
      );
    }
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'ALTER TABLE books DROP COLUMN chapters_read; '
            'PRAGMA user_version = 31;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    expect((await db.booksDao.getBook('read'))!.chaptersRead, 4);
    expect((await db.booksDao.getBook('older'))!.chaptersRead, isNull);
    expect((await db.booksDao.getBook('new'))!.chaptersRead, isNull);
  });

  test('a database from version 32 keeps titles that may be the user\'s, and '
      'a title chosen by hand is so on the other device', () async {
    final file = File('${tmp.path}/v32.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.seedBook('book');
    await first.seedChapter('book', 0, [
      ('一。', 'One.'),
    ], translatedTitle: 'Read');
    await first.seedChapter('book', 1, [
      ('二。', null),
    ], translatedTitle: 'Not read');
    await first.seedChapter('book', 2, [('三。', 'Three.')]);
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'ALTER TABLE chapters DROP COLUMN title_by_hand; '
            'PRAGMA user_version = 32;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    expect(
      [
        for (final c in await db.chaptersDao.getChaptersByBook('book'))
          c.titleByHand,
      ],
      [true, false, false],
    );

    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    Future<Chapter> on(_Device d) async =>
        (await d.db.chaptersDao.getChapterByBookAndIndex(book.id, 0))!;
    expect((await on(b)).titleByHand, isFalse);
    await a.db.chaptersDao.setTranslatedTitleByHand((await on(a)).id, 'Mine');
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    expect((await on(b)).translatedTitle, 'Mine');
    expect((await on(b)).titleByHand, isTrue);
  });

  test('how far a book is read follows the device that read last, also '
      'back', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope]);
    await b.sync.sync([libraryScope]);
    Future<int?> readOn(_Device d) async =>
        (await d.db.booksDao.getBook(book.id))!.chaptersRead;

    await a.db.booksDao.setChaptersRead(book.id, 50);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.db.booksDao.setChaptersRead(book.id, 31);
    await b.sync.sync([libraryScope]);
    for (var i = 0; i < 2; i++) {
      await a.sync.sync([libraryScope]);
      await b.sync.sync([libraryScope]);
    }
    expect(await readOn(a), 31);
    expect(await readOn(b), 31);
  });

  test('summary lines reach the other device; one written on both for the '
      'same paragraph is one line, and one deleted goes from both', () async {
    final a = await device('a');
    final b = await device('b');
    final book = await importBook(a);
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    for (final d in [a, b]) {
      final row = (await d.db.chapterTexts(book.id)).first.paragraphs.first.id;
      await d.db.summariesDao.setLine(row, 'Seen on ${d == a ? 'a' : 'b'}.');
    }
    await a.sync.sync([libraryScope, book.id]);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    final onA = await a.db.summariesDao.linesOf(book.id);
    final onB = await b.db.summariesDao.linesOf(book.id);
    expect(onA, hasLength(1));
    expect(onB.map((l) => l.text), onA.map((l) => l.text));

    await b.db.summariesDao.setLine(onB.single.rowId, null);
    await b.sync.sync([libraryScope, book.id]);
    await a.sync.sync([libraryScope, book.id]);
    expect(await a.db.summariesDao.linesOf(book.id), isEmpty);
  });

  test('how names are said reaches the other device, and goes with a series '
      'that is folded into another', () async {
    final a = await device('a');
    final b = await device('b');
    final series = (await importBook(a)).projectId!;
    await a.sync.sync([libraryScope]);
    await b.sync.sync([libraryScope]);
    final onB = (await b.db.projectsDao.getProjects()).single.id;

    // Both asked the AI for the same name before they synced again.
    await a.db.wordReadingsDao.learn(series, {'Ysolde': 'ɪzˈOldə'});
    await b.db.wordReadingsDao.learn(onB, {'YSOLDE': 'ɪzˈOld', 'Kael': ''});
    for (final d in [a, b, a]) {
      await d.sync.sync([libraryScope]);
    }
    for (final (d, id) in [(a, series), (b, onB)]) {
      final said = await d.db.wordReadingsDao.ofSeries(id);
      expect([for (final r in said) r.word.toLowerCase()], ['kael', 'ysolde']);
    }

    // The user's own stays when the AI is asked again.
    await a.db.wordReadingsDao.correct(
      series,
      'Ysolde',
      symbols: 'ˈIzOld',
      respelling: 'EYE-zold',
    );
    await a.db.wordReadingsDao.learn(series, {'ysolde': 'x'});
    final other = await a.db.projectsDao.createProject('Other');
    expect(await foldEmptySeries(a.db, from: other, into: series), isTrue);
    final empty = await a.db.projectsDao.createProject('Empty');
    await a.db.wordReadingsDao.learn(empty, {'Ysolde': 'y', 'Ren': 'ɹˈɛn'});
    expect(await foldEmptySeries(a.db, from: empty, into: series), isTrue);
    expect(
      {
        for (final r in await a.db.wordReadingsDao.ofSeries(series))
          r.word.toLowerCase(): r.symbols,
      },
      {'kael': '', 'ren': 'ɹˈɛn', 'ysolde': 'ˈIzOld'},
    );
    expect(await a.db.wordReadingsDao.ofSeries(empty), isEmpty);
  });

  test('a database from version 33 can learn how names are said', () async {
    final file = File('${tmp.path}/v33.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.projectsDao.createProject('Saga');
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'DROP TABLE word_readings; PRAGMA user_version = 33;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    await db.wordReadingsDao.learn(1, {'Kael': 'kˈAl'});
    expect((await db.wordReadingsDao.ofSeries(1)).single.symbols, 'kˈAl');
  });

  test('how a word is said in every book reaches the other device, once '
      'when both have it', () async {
    final a = await device('a');
    final b = await device('b');
    await a.db.wordReadingsDao.correctCommon('Lyra', 'lie-ra');
    await b.db.wordReadingsDao.correctCommon('lyra', 'leer-a');
    await b.db.wordReadingsDao.correctCommon('Kael', 'kale');
    for (final d in [a, b, a]) {
      await d.sync.sync([libraryScope]);
    }
    final onA = await a.db.wordReadingsDao.common();
    expect([for (final r in onA) r.word.toLowerCase()], ['kael', 'lyra']);
    expect(
      [for (final r in await b.db.wordReadingsDao.common()) r.respelling],
      [for (final r in onA) r.respelling],
    );

    await a.db.wordReadingsDao.removeCommon(onA.last.id);
    await a.sync.sync([libraryScope]);
    await b.sync.sync([libraryScope]);
    expect((await b.db.wordReadingsDao.common()).single.word, 'Kael');
  });

  test('a database from version 34 can keep words for every book', () async {
    final file = File('${tmp.path}/v34.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.projectsDao.createProject('Saga');
    await first.wordReadingsDao.correct(
      1,
      'Omui',
      symbols: '',
      respelling: 'oh-moo-ee',
    );
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'DROP TABLE common_readings; PRAGMA user_version = 34;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    await db.wordReadingsDao.correctCommon('Lyra', 'lie-ra');
    expect((await db.wordReadingsDao.common()).single.respelling, 'lie-ra');
    expect((await db.wordReadingsDao.ofSeries(1)).single.word, 'Omui');
  });

  test('the words of a voice with its own reach the other device, and go with '
      'their series', () async {
    final a = await device('a');
    final b = await device('b');
    final series = await a.db.projectsDao.createProject('Saga');
    await a.db.voiceReadingsDao.save('pocket', series, 'Omui', 'oh-moo-ee');
    await a.db.voiceReadingsDao.save('pocket', null, 'Lyra', 'lie-ra');
    await b.db.voiceReadingsDao.save('pocket', null, 'lyra', 'leer-a');
    for (final d in [a, b, a]) {
      await d.sync.sync([libraryScope]);
    }
    final onB = (await b.db.select(b.db.projects).get())
        .firstWhere((p) => p.name == 'Saga')
        .id;
    for (final (d, id) in [(a, series), (b, onB)]) {
      final own = await d.db.voiceReadingsDao.of('pocket', id);
      expect([for (final r in own) r.respelling], ['oh-moo-ee']);
      final common = await d.db.voiceReadingsDao.of('pocket', null);
      expect([for (final r in common) r.word.toLowerCase()], ['lyra']);
    }

    // They move along when an empty series is put away.
    final into = await b.db.projectsDao.createProject('Other');
    expect(await foldEmptySeries(b.db, from: onB, into: into), isTrue);
    expect(await b.db.voiceReadingsDao.of('pocket', into), hasLength(1));
    expect(await b.db.voiceReadingsDao.of('pocket', onB), isEmpty);
  });

  test('a database from version 36 can keep words for one voice', () async {
    final file = File('${tmp.path}/v36.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.wordReadingsDao.correctCommon('Lyra', 'lie-ra');
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'DROP TABLE voice_readings; PRAGMA user_version = 36;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    await db.voiceReadingsDao.save('pocket', null, 'Lyra', 'leer-a');
    expect(await db.voiceReadingsDao.of('pocket', null), hasLength(1));
    expect((await db.wordReadingsDao.common()).single.respelling, 'lie-ra');
  });

  test('favorite voices reach the other device, and go there too', () async {
    final a = await device('a');
    final b = await device('b');
    await a.db.favoriteVoicesDao.add('tilly');
    await a.db.favoriteVoicesDao.add('hugh');
    await b.db.favoriteVoicesDao.add('tilly');
    await b.db.favoriteVoicesDao.add('freya');
    for (final d in [a, b, a]) {
      await d.sync.sync([libraryScope]);
    }
    for (final d in [a, b]) {
      expect(await d.db.favoriteVoicesDao.watchAll().first, {
        'tilly',
        'hugh',
        'freya',
      });
    }

    await b.db.favoriteVoicesDao.remove('tilly');
    await b.sync.sync([libraryScope]);
    await a.sync.sync([libraryScope]);
    expect(await a.db.favoriteVoicesDao.watchAll().first, {'hugh', 'freya'});
    // And back again.
    await a.db.favoriteVoicesDao.add('tilly');
    await a.sync.sync([libraryScope]);
    await b.sync.sync([libraryScope]);
    expect(await b.db.favoriteVoicesDao.watchAll().first, contains('tilly'));
  });

  test(
    'a copied voice reaches the other device, and leaves it again',
    () async {
      final a = await device('a');
      final b = await device('b');
      final heard = Uint8List.fromList([
        for (var i = 0; i < 3000; i++) i % 256,
      ]);
      await a.db.copiedVoicesDao.add(
        'copied-1',
        model: 'pocket',
        name: 'Grandpa',
        heard: heard,
      );
      await a.sync.sync([libraryScope]);
      await b.sync.sync([libraryScope]);
      expect(await b.db.copiedVoicesDao.watch('pocket').first, [
        (id: 'copied-1', name: 'Grandpa'),
      ]);
      expect(await b.db.copiedVoicesDao.heardOf('copied-1'), heard);

      await b.db.copiedVoicesDao.remove('copied-1');
      await b.sync.sync([libraryScope]);
      await a.sync.sync([libraryScope]);
      expect(await a.db.copiedVoicesDao.heardOf('copied-1'), null);
    },
  );

  test('a database from version 37 can keep copied voices', () async {
    final file = File('${tmp.path}/v37.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.favoriteVoicesDao.add('tilly');
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'DROP TABLE copied_voices; PRAGMA user_version = 37;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    await db.copiedVoicesDao.add(
      'copied-1',
      model: 'pocket',
      name: 'Me',
      heard: Uint8List(3),
    );
    expect(await db.copiedVoicesDao.watch('pocket').first, hasLength(1));
    expect(await db.favoriteVoicesDao.watchAll().first, {'tilly'});
  });

  test('a database from version 35 can keep favorite voices', () async {
    final file = File('${tmp.path}/v35.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    await first.wordReadingsDao.correctCommon('Lyra', 'lie-ra');
    await first.close();
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute(
            'DROP TABLE favorite_voices; PRAGMA user_version = 35;',
          ),
        ),
      ),
    );
    addTearDown(db.close);
    await db.favoriteVoicesDao.add('tilly');
    expect(await db.favoriteVoicesDao.watchAll().first, {'tilly'});
    expect((await db.wordReadingsDao.common()).single.word, 'Lyra');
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
