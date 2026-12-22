// Alice's laptop, phone and tablet translate with HonyakuAI on one account,
// through the whole sync stack: LibrarySync's rounds, rows and pictures
// sealed with the account's keys, and encrypted_sync's fake cloud. First one
// device at a time, as most people use it; then devices working at once,
// offline, with the cloud down or a reply lost; then seeded runs that do all
// of it at random. Afterwards every device that keeps a book holds the same
// translation of it, and every device lists the same library.
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:encrypted_sync/testing/fake_cloud.dart';
import 'package:encrypted_sync/testing/fake_keys.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/sync/sync_tables.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import '../helpers/tiny_epub.dart';
import 'library_device.dart';

/// Lets the clock move on, so a later edit is later on every device.
Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 3));

/// What one device does with HonyakuAI, through the app's own database
/// code.
extension on LibraryDevice {
  Future<List<Map<String, Object?>>> rows(
    String table, [
    String where = '1',
    String order = '1',
  ]) async => [
    for (final row
        in await db
            .customSelect('SELECT * FROM $table WHERE $where ORDER BY $order')
            .get())
      row.data,
  ];

  /// The series named [name], made here when there is none.
  Future<int> series(String name) async {
    final there = await rows('projects', "name = '$name'", 'id');
    if (there.isNotEmpty) return there.first['id']! as int;
    return db.projectsDao.createProject(name);
  }

  /// Imports [file] into the series [name], as the library does.
  Future<String> importInto(String name, File file) async {
    final book = await ProjectLibrary(
      db,
    ).addOrOpenFile(projectId: await series(name), path: file.path);
    await BookStructure(
      repository: TranslationRepository(db: db),
      images: pictures,
    ).storeFromFile(
      bookId: book.id,
      path: file.path,
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    return book.id;
  }

  /// The batches of [book] that hold its text, in order.
  Future<List<Map<String, Object?>>> passages(String book) => rows(
    'batches',
    "book_id = '$book' AND batch_type <> 'metadata'",
    'batch_index',
  );

  /// Stores a translation of the [index]th passage of [book], as a run does.
  Future<void> translate(String book, int index, String text) async {
    final batch = (await passages(book))[index];
    await db.batchesDao.markBatchAsTranslated(batch['id']! as int, text);
  }

  /// Edits the translation of the [index]th passage of [book] in the
  /// review screen.
  Future<void> edit(String book, int index, String text) async {
    final batch = (await passages(book))[index];
    final saved = await db.batchesDao.saveEditedTranslation(
      batch['id']! as int,
      expectedRevision: batch['revision']! as int,
      translatedText: text,
      translatedMarkdown: text,
      reviewStatus: 'edited',
      issues: '[]',
      isTranslated: true,
    );
    expect(saved, isTrue);
  }

  Future<List<String?>> translation(String book) async => [
    for (final batch in await passages(book))
      batch['translated_text'] as String?,
  ];

  /// A glossary term of the series [name], as the glossary page saves it.
  Future<void> term(String name, String term, String english) async {
    final project = await series(name);
    final there = await rows(
      'glossary_entries',
      "project_id = $project AND term = '$term'",
    );
    await db.glossaryDao.upsertEntry(
      GlossaryEntriesCompanion.insert(
        id: there.isEmpty
            ? const Value.absent()
            : Value(there.single['id']! as int),
        term: term,
        preferredEn: english,
        aliases: const [],
        updatedAt: DateTime.now(),
        projectId: Value(project),
      ),
    );
  }

  Future<List<String>> glossary() async => [
    for (final row in await rows('glossary_entries', 'is_system = 0', 'term'))
      '${row['term']} = ${row['preferred_en']}',
  ];

  Future<List<String>> shelves() async => [
    for (final row in await rows('shelves', '1', 'lower(name)'))
      row['name']! as String,
  ];

  Future<List<String>> books() async => [
    for (final row in await rows('books', '1', 'id')) row['id']! as String,
  ];

  /// Lists the library's books, then downloads [book], as opening it does.
  Future<void> keep(String book) async {
    await sync.syncNow();
    await sync.download(book);
    expect(await sync.isDownloaded(book), isTrue);
  }

  /// Downloads every book this device only lists.
  Future<void> downloadAll() async {
    await sync.syncNow();
    for (final book in await books()) {
      if (await sync.isDownloaded(book)) continue;
      await sync.download(book);
      expect(sync.status, LibrarySyncStatus.synced, reason: sync.error);
      expect(await sync.isDownloaded(book), isTrue, reason: '$name, $book');
    }
  }

  /// The synced content as every device must hold it: rows by uid, with
  /// references as the uids of the rows they name.
  Future<Map<String, List<String>>> snapshot() async {
    final tables = honyakuSyncTables();
    final result = <String, List<String>>{};
    for (final table in tables) {
      final lines = <String>[];
      for (final row in await rows(table.name)) {
        final values = <String>['${row[table.uid]}'];
        for (final column in table.columns) {
          final target = table.references[column];
          var value = row[column];
          if (target != null && value != null) {
            final other = tables.firstWhere((t) => t.name == target);
            value =
                (await db
                        .customSelect(
                          'SELECT ${other.uid} AS u FROM $target '
                          'WHERE ${other.key} = ?',
                          variables: [Variable<Object>(value)],
                        )
                        .getSingleOrNull())
                    ?.data['u'];
          }
          values.add('$column=$value');
        }
        lines.add(values.join(' | '));
      }
      result[table.name] = lines..sort();
    }
    return result;
  }

  Future<int> waiting() => count(
    'SELECT (SELECT count(*) FROM sync_outbox) + '
    '(SELECT count(*) FROM sync_pending) + '
    '(SELECT count(*) FROM sync_parked)',
  );
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late FakeServer server;
  late FakeKeyServer keyServer;
  late Directory tmp;

  /// Three different books, as EPUB files.
  late List<File> epubs;

  /// The recovery code the first device showed, which lets the others in.
  late String code;

  setUp(() async {
    BookPaths.clear();
    server = FakeServer();
    keyServer = FakeKeyServer();
    tmp = await Directory.systemTemp.createTemp('multi_device_sync_test');
    epubs = [
      for (var i = 0; i < 3; i++)
        await writeTinyEpub(
          '${tmp.path}/book$i.epub',
          title: '本 $i',
          picture: [i, i, i],
        ),
    ];
  });
  tearDown(() => tmp.delete(recursive: true));

  Future<LibraryDevice> device(String name) async {
    final d = LibraryDevice(name, server, keyServer, tmp);
    addTearDown(d.dispose);
    return d;
  }

  Future<void> round(LibraryDevice d) async {
    await d.sync.syncNow();
    expect(d.sync.status, LibrarySyncStatus.synced, reason: d.sync.error);
  }

  Future<LibraryDevice> first(String name) async {
    final d = await device(name);
    await d.signIn();
    await round(d);
    code = d.keys.keptRecoveryCode!;
    return d;
  }

  Future<LibraryDevice> join(String name) async {
    final d = await device(name);
    await d.join(code);
    expect(d.sync.status, LibrarySyncStatus.synced, reason: d.sync.error);
    return d;
  }

  Future<void> offlineRound(LibraryDevice d) async {
    server.offline = true;
    await d.sync.syncNow();
    server.offline = false;
    expect(d.sync.status, LibrarySyncStatus.offline);
  }

  Future<void> settle(List<LibraryDevice> all) async {
    for (var pass = 0; ; pass++) {
      expect(pass, lessThan(6), reason: 'sync settles');
      final before = server.commitCalls;
      for (final d in all) {
        await round(d);
      }
      if (server.commitCalls == before) break;
    }
  }

  /// Once everything has gone up, every device downloads every book; then
  /// all must hold the same.
  Future<void> expectSame(List<LibraryDevice> all) async {
    await settle(all);
    for (final d in all) {
      await d.downloadAll();
    }
    await settle(all);
    final expected = await all.first.snapshot();
    for (final d in all.skip(1)) {
      expect(await d.snapshot(), expected);
    }
    for (final d in all) {
      expect(await d.waiting(), 0, reason: 'nothing left waiting');
    }
  }

  group('one device at a time', () {
    test('a book translated on the laptop is read and finished on the '
        'phone, and the tablet gets all of it later', () async {
      final laptop = await first('laptop');
      final book = await laptop.importInto('Saga', epubs[0]);
      await laptop.translate(book, 0, 'The first chapter.');
      await laptop.term('Saga', '勇者', 'hero');
      await round(laptop);

      final phone = await join('phone');
      expect(await phone.books(), [book]);
      expect(await phone.glossary(), ['勇者 = hero']);
      await phone.keep(book);
      expect((await phone.translation(book)).first, 'The first chapter.');
      final rest = (await phone.passages(book)).length;
      for (var i = 1; i < rest; i++) {
        await phone.translate(book, i, 'Passage $i.');
      }
      await phone.db.booksDao.updateLastAccessed(book, DateTime.utc(2026, 12));
      await round(phone);

      await round(laptop);
      expect(await laptop.translation(book), await phone.translation(book));
      expect(
        (await laptop.rows('books')).single['last_accessed_at'],
        (await phone.rows('books')).single['last_accessed_at'],
        reason: 'Continue reading follows the reader',
      );

      final tablet = await join('tablet');
      await tablet.keep(book);
      expect(await tablet.translation(book), await laptop.translation(book));
      expect(
        await tablet.pictures.bytesOfHash(
          (await laptop.rows('book_images')).single['sha256']! as String,
        ),
        isNotNull,
      );
      await expectSame([laptop, phone, tablet]);
    });

    test('once pictures stop for space, the book still syncs and its '
        'pictures follow when there is room', () async {
      final laptop = await first('laptop');
      server.picturesFull = true;
      final book = await laptop.importInto('Saga', epubs[0]);
      await laptop.translate(book, 0, 'The first chapter.');
      await round(laptop);
      expect(server.files.values.expand((f) => f.keys), isEmpty);

      final phone = await join('phone');
      await phone.keep(book);
      expect((await phone.translation(book)).first, 'The first chapter.');

      server.picturesFull = false;
      await round(laptop);
      await round(phone);
      expect(
        await phone.pictures.bytesOfHash(
          (await laptop.rows('book_images')).single['sha256']! as String,
        ),
        isNotNull,
      );
    });

    test('edits in review, a renamed series, shelves and glossary changes '
        'each reach the others', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      await laptop.translate(book, 0, 'Draft.');
      await settle([laptop, phone]);
      await phone.keep(book);

      await phone.edit(book, 0, 'Polished.');
      await phone.db.projectsDao.renameProject(
        await phone.series('Saga'),
        'Saga of Light',
      );
      final shelf = await phone.db.shelvesDao.createShelf('Fantasy');
      await phone.db.shelvesDao.addToShelf(
        shelf,
        await phone.series('Saga of Light'),
      );
      await phone.term('Saga of Light', '魔王', 'demon lord');
      await round(phone);
      await round(laptop);

      expect(await laptop.translation(book), ['Polished.']);
      expect((await laptop.passages(book)).single['review_status'], 'edited');
      expect(
        [for (final p in await laptop.rows('projects')) p['name']],
        ['Saga of Light'],
      );
      expect(await laptop.shelves(), ['Fantasy']);
      expect(await laptop.rows('shelf_series'), hasLength(1));
      expect(await laptop.glossary(), ['魔王 = demon lord']);
      await expectSame([laptop, phone]);
    });

    test('a device away for many rounds catches up in one', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      await round(laptop);
      await phone.keep(book);
      for (var i = 0; i < 15; i++) {
        await laptop.edit(book, 0, 'Version $i.');
        await laptop.term('Saga', 'term$i', 'word $i');
        await round(laptop);
      }
      await round(phone);
      expect(await phone.translation(book), ['Version 14.']);
      expect(await phone.glossary(), hasLength(15));
      await expectSame([laptop, phone]);
    });

    test('a device that keeps only some books still lists all, and gets '
        'what changed in the others when it opens them', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final kept = await laptop.importInto('Saga', epubs[0]);
      final cloudOnly = await laptop.importInto('Saga', epubs[1]);
      await round(laptop);
      await phone.keep(kept);
      expect(await phone.books(), unorderedEquals([kept, cloudOnly]));
      expect(await phone.sync.isDownloaded(cloudOnly), isFalse);

      await laptop.translate(kept, 0, 'Kept, translated.');
      await laptop.translate(cloudOnly, 0, 'In the cloud, translated.');
      await round(laptop);
      await round(phone);
      expect(await phone.translation(kept), ['Kept, translated.']);
      expect(await phone.passages(cloudOnly), isEmpty);

      await phone.keep(cloudOnly);
      expect(await phone.translation(cloudOnly), ['In the cloud, translated.']);

      // Removed from the phone again, it misses nothing the laptop does.
      await phone.sync.removeDownload(cloudOnly);
      await laptop.edit(cloudOnly, 0, 'Edited while away.');
      await round(laptop);
      await round(phone);
      expect(await phone.passages(cloudOnly), isEmpty);
      await phone.keep(cloudOnly);
      expect(await phone.translation(cloudOnly), ['Edited while away.']);
      await expectSame([laptop, phone]);
    });

    test(
      'a book and a series deleted on one device go on the others',
      () async {
        final laptop = await first('laptop');
        final phone = await join('phone');
        final tablet = await join('tablet');
        final book = await laptop.importInto('Saga', epubs[0]);
        await laptop.importInto('Other', epubs[1]);
        await laptop.term('Other', '剣', 'sword');
        await settle([laptop, phone, tablet]);
        for (final d in [phone, tablet]) {
          await d.downloadAll();
        }

        await phone.db.projectsDao.renameProject(
          await phone.series('Saga'),
          'S',
        );
        await ProjectLibrary(phone.db).deleteBook(book);
        await round(phone);
        await ProjectLibrary(
          tablet.db,
        ).deleteProject(await tablet.series('Other'));
        await round(tablet);
        await settle([laptop, phone, tablet]);
        for (final d in [laptop, phone, tablet]) {
          expect(await d.books(), isEmpty);
          expect(await d.glossary(), isEmpty);
          expect(await d.rows('batches'), isEmpty);
          expect([for (final p in await d.rows('projects')) p['name']], ['S']);
        }
        await expectSame([laptop, phone, tablet]);

        // Imported again, it comes back everywhere, its cloud log with it.
        await laptop.importInto('S', epubs[0]);
        await settle([laptop, phone, tablet]);
        for (final d in [laptop, phone, tablet]) {
          expect(await d.books(), [book]);
        }
        await expectSame([laptop, phone, tablet]);
      },
    );

    test('a book deleted on one device comes back with what another '
        'translated in it after', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      await settle([laptop, phone]);
      await phone.keep(book);

      await ProjectLibrary(laptop.db).deleteBook(book);
      await round(laptop);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await phone.translate(book, 0, 'Not too late.');
      await settle([phone, laptop]);
      await laptop.keep(book);
      for (final d in [laptop, phone]) {
        expect(await d.books(), [book]);
        expect(await d.translation(book), ['Not too late.']);
      }
      await expectSame([laptop, phone]);
    });

    test(
      'a book deleted on one device stays deleted though another '
      'translated it before, offline, and that device goes on syncing',
      () async {
        final laptop = await first('laptop');
        final phone = await join('phone');
        final book = await laptop.importInto('Saga', epubs[0]);
        await settle([laptop, phone]);
        await phone.keep(book);

        await phone.translate(book, 0, 'Too early.');
        await offlineRound(phone);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await ProjectLibrary(laptop.db).deleteBook(book);
        await round(laptop);
        await settle([phone, laptop]);
        await settle([phone, laptop]);
        for (final d in [laptop, phone]) {
          expect(await d.books(), isEmpty);
          expect(await d.rows('batches'), isEmpty);
        }
        await expectSame([laptop, phone]);
      },
    );

    test('once the cloud dropped a deleted book\'s log, a device that '
        'translated it after sends it all again', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      await settle([laptop, phone]);
      await phone.keep(book);

      await ProjectLibrary(laptop.db).deleteBook(book);
      await round(laptop);
      server.purgeDeleted();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await phone.translate(book, 0, 'Still here.');
      await settle([phone, laptop]);
      final tablet = await join('tablet');
      await settle([laptop, phone, tablet]);
      for (final d in [laptop, tablet]) {
        await d.keep(book);
      }
      for (final d in [laptop, phone, tablet]) {
        expect(await d.books(), [book]);
        expect(await d.translation(book), ['Still here.']);
      }
      await expectSame([laptop, phone, tablet]);
    });

    test('with nothing new, rounds send nothing', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      await laptop.importInto('Saga', epubs[0]);
      await settle([laptop, phone]);
      await phone.downloadAll();
      final sent = server.commitCalls;
      for (var i = 0; i < 3; i++) {
        await round(laptop);
        await round(phone);
      }
      expect(server.commitCalls, sent);
    });
  });

  group('several devices at once', () {
    test('the same book imported on two offline devices, each translating '
        'a different passage, comes together with both translations', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[2]);
      await phone.importInto('Saga', epubs[2]);
      await laptop.translate(book, 0, 'The laptop\'s passage.');
      await offlineRound(laptop);
      await phone.term('Saga', '勇者', 'hero');
      await offlineRound(phone);

      await settle([laptop, phone]);
      for (final d in [laptop, phone]) {
        expect(await d.books(), [book]);
        expect(await d.translation(book), ['The laptop\'s passage.']);
        expect(await d.rows('chapters', "book_id = '$book'"), hasLength(2));
      }
      await expectSame([laptop, phone]);
    });

    test('a book translated on one device and imported again later on another '
        'keeps its title and translation, in one series', () async {
      final laptop = await first('laptop');
      final book = await laptop.importInto('本 2', epubs[2]);
      await laptop.translate(book, 0, 'The laptop\'s passage.');
      await laptop.db.booksDao.updateTranslatedMetadata(
        book,
        'Book Two',
        'Author',
      );
      await laptop.db.customStatement(
        "UPDATE chapters SET translated_title = 'Chapter'",
      );
      await laptop.term('Book Two', '勇者', 'hero');
      await laptop.db.shelvesDao.addToShelf(
        await laptop.db.shelvesDao.createShelf('Fantasy'),
        await laptop.series('Book Two'),
      );
      await round(laptop);

      // The phone imported it on its own before it joined.
      final phone = await device('phone');
      await tick();
      await phone.importInto('本 2', epubs[2]);
      await phone.term('本 2', '剣', 'sword');
      await phone.join(code);
      await settle([laptop, phone]);

      for (final d in [laptop, phone]) {
        final stored = (await d.rows('books')).single;
        expect(stored['translated_title'], 'Book Two', reason: d.name);
        expect(await d.translation(book), ['The laptop\'s passage.']);
        expect(
          {
            for (final chapter in await d.rows('chapters'))
              chapter['translated_title'],
          },
          {'Chapter'},
        );
        // The series left without its book is gone; its glossary and its
        // shelf went to the one the book is in.
        final series = (await d.rows('projects')).single;
        expect(series['id'], stored['project_id']);
        expect(await d.glossary(), ['剣 = sword', '勇者 = hero']);
        expect(await d.rows('shelf_series'), hasLength(1));
      }
      await expectSame([laptop, phone]);
    });

    test('a book kept after its series was deleted elsewhere gets a series '
        'of its own, not a place in another', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final other = await laptop.importInto('Other', epubs[0]);
      final book = await laptop.importInto('Saga', epubs[1]);
      await settle([laptop, phone]);

      await ProjectLibrary(phone.db).deleteProject(await phone.series('Saga'));
      await tick();
      await laptop.db.booksDao.updateLastAccessed(book, DateTime.now());
      await laptop.translate(book, 0, 'Read on.');
      await settle([laptop, phone]);

      for (final d in [laptop, phone]) {
        final books = {
          for (final row in await d.rows('books')) row['id']: row['project_id'],
        };
        expect(books.keys, containsAll([other, book]), reason: d.name);
        expect(books[book], isNotNull);
        expect(books[book], isNot(books[other]));
      }
      await expectSame([laptop, phone]);
    });

    test('a shelf made on two devices under one name is one shelf', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      await laptop.db.shelvesDao.createShelf('Fantasy');
      await phone.db.shelvesDao.createShelf('fantasy');
      await settle([laptop, phone]);
      for (final d in [laptop, phone]) {
        expect(await d.shelves(), hasLength(1));
      }
      await expectSame([laptop, phone]);
    });

    test('one term in one series given on two devices is one entry: the '
        'later English stays', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      await laptop.series('Saga');
      await settle([laptop, phone]);

      await laptop.term('Saga', '勇者', 'brave');
      await tick();
      await phone.term('Saga', '勇者', 'hero');
      await settle([phone, laptop]);
      for (final d in [laptop, phone]) {
        expect(await d.glossary(), ['勇者 = hero']);
      }
      await expectSame([laptop, phone]);
    });

    test('one passage edited on two devices before they sync: the later edit '
        'stays on both', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      await laptop.translate(book, 0, 'Draft.');
      await settle([laptop, phone]);
      await phone.keep(book);

      await laptop.edit(book, 0, 'The laptop\'s edit.');
      await tick();
      await phone.edit(book, 0, 'The phone\'s edit.');
      // The later edit goes up first; the earlier one arriving after loses.
      await settle([phone, laptop]);
      for (final d in [laptop, phone]) {
        expect(await d.translation(book), ['The phone\'s edit.']);
      }
      await expectSame([laptop, phone]);
    });

    test('a reply lost on the way back commits the batch once', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final book = await laptop.importInto('Saga', epubs[0]);
      server.loseNextCommitReply = true;
      await laptop.sync.syncNow();
      expect(laptop.sync.status, LibrarySyncStatus.offline);
      await round(laptop);
      await round(phone);
      for (final script in server.scripts.values) {
        final ids = [for (final b in script.batches) b.batchId];
        expect(ids.toSet(), hasLength(ids.length), reason: 'no batch twice');
      }
      expect(await phone.books(), [book]);
      await expectSame([laptop, phone]);
    });

    test('while the cloud is down every device keeps working; once it is '
        'back all of it arrives everywhere', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final tablet = await join('tablet');
      final book = await laptop.importInto('Saga', epubs[0]);
      await settle([laptop, phone, tablet]);
      await tablet.keep(book);

      await laptop.importInto('Saga', epubs[1]);
      await phone.term('Saga', '勇者', 'hero');
      await tablet.translate(book, 0, 'Translated offline.');
      for (final d in [laptop, phone, tablet]) {
        await offlineRound(d);
      }
      await settle([laptop, phone, tablet]);
      for (final d in [laptop, phone, tablet]) {
        expect(await d.books(), hasLength(2));
        expect(await d.glossary(), ['勇者 = hero']);
      }
      expect(await laptop.translation(book), ['Translated offline.']);
      await expectSame([laptop, phone, tablet]);
    });

    test(
      'rounds running at the same moment on three devices lose nothing',
      () async {
        final laptop = await first('laptop');
        final phone = await join('phone');
        final tablet = await join('tablet');
        final devices = [laptop, phone, tablet];
        for (var i = 0; i < 3; i++) {
          await devices[i].importInto('Saga ${devices[i].name}', epubs[i]);
          await laptop.term('Saga laptop', 'l$i', 'laptop $i');
          await phone.db.shelvesDao.createShelf('Shelf $i');
          await Future.wait([for (final d in devices) d.sync.syncNow()]);
        }
        await settle(devices);
        for (final d in devices) {
          expect(await d.books(), hasLength(3));
          expect(await d.glossary(), hasLength(3));
          expect(await d.shelves(), hasLength(3));
        }
        await expectSame(devices);
      },
    );

    test('live, a round after every passage, a run shared out over three '
        'devices reads as one translation', () async {
      final laptop = await first('laptop');
      final phone = await join('phone');
      final tablet = await join('tablet');
      final devices = [laptop, phone, tablet];
      final book = await laptop.importInto('Saga', epubs[0]);
      await settle(devices);
      for (final d in devices) {
        await d.downloadAll();
      }
      for (var i = 0; i < 9; i++) {
        final d = devices[i % 3];
        await round(d);
        await d.edit(book, 0, 'Pass $i by ${d.name}.');
        await round(d);
      }
      await settle(devices);
      for (final d in devices) {
        expect(await d.translation(book), ['Pass 8 by tablet.']);
        expect((await d.passages(book)).single['revision'], 9);
      }
      await expectSame(devices);
    });
  });

  group('at random', () {
    for (var seed = 1; seed <= 8; seed++) {
      test('seed $seed: three devices import, translate, edit, shelve, keep '
          'and drop books, go offline and lose replies in any order, and end '
          'with the same library', () async {
        final devices = [
          await first('laptop'),
          await join('phone'),
          await join('tablet'),
        ];
        await _randomRun(seed, server, devices, epubs);
        await expectSame(devices);
      }, timeout: const Timeout.factor(4));
    }
  });
}

Future<void> _randomRun(
  int seed,
  FakeServer server,
  List<LibraryDevice> devices,
  List<File> epubs,
) async {
  final random = Random(seed);
  final offline = <LibraryDevice>{};
  var made = 0;

  Future<String?> anyKeptBook(LibraryDevice d) async {
    final kept = [
      for (final book in await d.books())
        if (await d.sync.isDownloaded(book)) book,
    ];
    return kept.isEmpty ? null : kept[random.nextInt(kept.length)];
  }

  Future<String?> anyBook(LibraryDevice d) async {
    final books = await d.books();
    return books.isEmpty ? null : books[random.nextInt(books.length)];
  }

  Future<void> step(LibraryDevice d) async {
    switch (random.nextInt(24)) {
      case 0 || 1:
        try {
          await d.importInto(
            ['Saga', 'Other'][random.nextInt(2)],
            epubs[random.nextInt(epubs.length)],
          );
        } on BookInOtherProjectException {
          // The library says the book is in another series already.
        }
      case >= 2 && <= 5:
        if (await anyKeptBook(d) case final book?) {
          await d.translate(book, 0, 't${made++}');
        }
      case >= 6 && <= 8:
        if (await anyKeptBook(d) case final book?) {
          if ((await d.passages(book)).isNotEmpty) {
            await d.edit(book, 0, 'e${made++}');
          }
        }
      case 9:
        if (await anyBook(d) case final book?) {
          await d.db.booksDao.updateLastAccessed(book, DateTime.now());
        }
      case 10 || 11:
        await d.term(
          ['Saga', 'Other'][random.nextInt(2)],
          ['勇者', '魔王', '剣'][random.nextInt(3)],
          'w${made++}',
        );
      case 12:
        final shelf = await d.db.shelvesDao.createShelf(
          ['Fantasy', 'fantasy', 'Isekai'][random.nextInt(3)],
        );
        final series = await d.rows('projects');
        if (series.isNotEmpty) {
          await d.db.shelvesDao.addToShelf(
            shelf,
            series[random.nextInt(series.length)]['id']! as int,
          );
        }
      case 14:
        if (await anyBook(d) case final book?) {
          if (!await d.sync.isDownloaded(book) && !offline.contains(d)) {
            await d.sync.download(book);
          }
        }
      case 15 when !offline.contains(d):
        if (await anyKeptBook(d) case final book?) {
          await d.sync.removeDownload(book);
        }
      case 16:
        final series = await d.rows('projects');
        if (series.isNotEmpty) {
          await d.db.projectsDao.renameProject(
            series[random.nextInt(series.length)]['id']! as int,
            ['Saga', 'Other'][random.nextInt(2)],
          );
        }
      case 17:
        if (!offline.remove(d)) offline.add(d);
      case 18 when !offline.contains(d):
        server.loseNextCommitReply = true;
        await d.sync.syncNow();
        server.loseNextCommitReply = false;
      case 19:
        await Future.wait([
          for (final other in devices)
            if (!offline.contains(other)) other.sync.syncNow(),
        ]);
      case >= 20:
        if (offline.contains(d)) {
          server.offline = true;
          await d.sync.syncNow();
          server.offline = false;
          expect(d.sync.status, LibrarySyncStatus.offline);
        } else {
          await d.sync.syncNow();
          expect(
            d.sync.status,
            isNot(LibrarySyncStatus.failed),
            reason: d.sync.error,
          );
        }
    }
    if (random.nextInt(4) == 0) await tick();
  }

  for (var i = 0; i < 120; i++) {
    await step(devices[random.nextInt(devices.length)]);
  }
}
