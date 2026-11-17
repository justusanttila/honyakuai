import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/database/book_id_upgrade.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    BookPaths.clear();
    tmp = await Directory.systemTemp.createTemp('book_id_test');
  });
  tearDown(() => tmp.delete(recursive: true));

  group('ids name the book', () {
    test('a web novel is its site and code', () {
      expect(webNovelBookId('n9669bk'), 'syosetu-n9669bk');
      expect(webNovelBookId('kakuyomu-1177354054'), 'kakuyomu-1177354054');
      expect(
        webNovelBookIdOfPath('/docs/HonyakuAI/syosetu/n9669bk.html'),
        'syosetu-n9669bk',
      );
      expect(
        webNovelBookIdOfPath(
          r'C:\Users\j\Documents\HonyakuAI\syosetu\kakuyomu-12.html',
        ),
        'kakuyomu-12',
      );
      // Same name, but not where the web novel import writes.
      expect(webNovelBookIdOfPath('/books/n9669bk.html'), isNull);
      expect(
        webNovelBookIdOfPath('/docs/HonyakuAI/syosetu/notes.html'),
        isNull,
      );
      expect(
        bookIdForPath('/docs/HonyakuAI/syosetu/n9669bk.html'),
        'syosetu-n9669bk',
      );
    });

    test('a book file is a hash of its bytes, wherever it is', () async {
      final a = File('${tmp.path}/a.epub')..writeAsBytesSync([1, 2, 3]);
      final b = File('${tmp.path}/copy of a.epub')..writeAsBytesSync([1, 2, 3]);
      final c = File('${tmp.path}/c.epub')..writeAsBytesSync([4]);
      final id = await newBookIdForPath(a.path);
      expect(id, startsWith('file-'));
      expect(id, hasLength(5 + 32));
      expect(await newBookIdForPath(b.path), id);
      expect(await newBookIdForPath(c.path), isNot(id));
      expect(isLegacyBookId(id), isFalse);
      expect(isLegacyBookId(hashedBookId(a.path)), isTrue);
    });

    test('a copy of a book file opens the same book', () async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      addTearDown(db.close);
      final library = ProjectLibrary(db);
      final project = await db.projectsDao.ensureProject();
      final a = File('${tmp.path}/a.epub')..writeAsBytesSync([1, 2, 3]);
      final b = File('${tmp.path}/b.epub')..writeAsBytesSync([1, 2, 3]);

      final first = await library.addOrOpenFile(
        projectId: project,
        path: a.path,
      );
      final second = await library.addOrOpenFile(
        projectId: project,
        path: b.path,
      );

      expect(second.id, first.id);
      expect(await db.booksDao.getAllBooks(), hasLength(1));
      expect(bookIdForPath(b.path), first.id);
    });
  });

  group('upgradeBookIds', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    });
    tearDown(() => db.close());

    Future<void> addBook(String id, String? path) async {
      final now = DateTime(2026);
      await db.booksDao.upsertBook(
        BooksCompanion.insert(
          id: id,
          title: 'Book $id',
          language: 'ja',
          epubPath: Value(path),
          createdAt: now,
          lastAccessedAt: now,
        ),
      );
      final chapter = await db
          .into(db.chapters)
          .insert(
            ChaptersCompanion.insert(
              bookId: id,
              chapterIndex: 1,
              title: '一',
              translatedTitle: 'One',
              htmlPrefix: '',
              htmlSuffix: '',
              sourceHref: 'c1.xhtml',
              imageRefs: '[]',
            ),
          );
      final batch = await db.batchesDao.insertBatch(
        BatchesCompanion.insert(
          bookId: id,
          batchIndex: 1,
          batchType: 'content',
          originalText: '<p>一。</p>',
          translatedText: '<p>One.</p>',
        ),
      );
      await db
          .into(db.chapterBatchJunction)
          .insert(
            ChapterBatchJunctionCompanion.insert(
              chapterId: chapter,
              batchId: batch,
              sequenceOrder: 0,
            ),
          );
      await db
          .into(db.aiSessions)
          .insert(
            AiSessionsCompanion.insert(
              bookId: id,
              kind: 'editor',
              updatedAt: now,
            ),
          );
    }

    test('moves old books and everything under their ids', () async {
      final file = File('${tmp.path}/a.epub')..writeAsBytesSync([1, 2, 3]);
      final web = '${tmp.path}/HonyakuAI/syosetu/n1234ab.html';
      final fileOld = hashedBookId(file.path);
      final webOld = hashedBookId(web);
      await addBook(fileOld, file.path);
      await addBook(webOld, web);
      await addBook('12345', null);
      await addBook('file-already', null);

      SharedPreferences.setMockInitialValues({
        'reader_position_$webOld': '{"c":"c1"}',
        'translation_queue': jsonEncode([
          {'id': 'q1', 'bookId': fileOld, 'title': 'A', 'status': 'waiting'},
        ]),
        'epub_path': missingFilePath('12345'),
      });
      final prefs = await SharedPreferences.getInstance();

      final renamed = await upgradeBookIds(db, prefs);

      final fileId = await fileBookId(file);
      expect(renamed[fileOld], fileId);
      expect(renamed[webOld], 'syosetu-n1234ab');
      expect(renamed['12345'], startsWith('file-'));
      expect(renamed.containsKey('file-already'), isFalse);

      final ids = {for (final b in await db.booksDao.getAllBooks()) b.id};
      expect(ids, {
        fileId,
        'syosetu-n1234ab',
        renamed['12345'],
        'file-already',
      });
      for (final id in ids) {
        expect(await db.batchesDao.getBatchesByBook(id), hasLength(1));
        expect(await db.chaptersDao.getChaptersByBook(id), hasLength(1));
        final sessions = await (db.select(
          db.aiSessions,
        )..where((s) => s.bookId.equals(id))).get();
        expect(sessions, hasLength(1));
      }
      expect(await db.select(db.chapterBatchJunction).get(), hasLength(4));

      expect(prefs.getString('reader_position_syosetu-n1234ab'), '{"c":"c1"}');
      expect(prefs.getString('reader_position_$webOld'), isNull);
      expect(
        (jsonDecode(prefs.getString('translation_queue')!) as List)
            .single['bookId'],
        fileId,
      );
      expect(prefs.getString('epub_path'), missingFilePath(renamed['12345']!));

      // Nothing is left to do the next time.
      expect(await upgradeBookIds(db, prefs), isEmpty);
    });

    test('a second copy of the same file gets an id of its own', () async {
      final a = File('${tmp.path}/a.epub')..writeAsBytesSync([7]);
      final b = File('${tmp.path}/b.epub')..writeAsBytesSync([7]);
      await addBook(hashedBookId(a.path), a.path);
      await addBook(hashedBookId(b.path), b.path);
      SharedPreferences.setMockInitialValues({});

      final renamed = await upgradeBookIds(
        db,
        await SharedPreferences.getInstance(),
      );

      expect(renamed.values.toSet(), hasLength(2));
      expect(renamed.values, contains(await fileBookId(a)));
      expect(await db.booksDao.getAllBooks(), hasLength(2));
    });
  });
}
