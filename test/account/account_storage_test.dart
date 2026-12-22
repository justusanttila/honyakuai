import 'dart:io';

import 'package:account_databases/account_databases.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/account/domain/account_storage.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late Directory dir;
  late SharedPreferences preferences;
  AccountStorage? storage;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('honyaku_accounts_');
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    storage?.dispose();
    storage = null;
    await AppDatabase.closeShared();
    currentDatabaseFolder = null;
    await dir.delete(recursive: true);
  });

  Future<AccountStorage> start([String? account]) async =>
      storage = await AccountStorage.start(
        preferences: preferences,
        signedIn: () async =>
            account == null ? null : (id: account, email: '$account@x.dev'),
        support: dir,
      );

  Future<void> addBook(AppDatabase db, String id, {String? epub}) async {
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: id,
            title: id,
            language: 'ja',
            createdAt: DateTime.utc(2026),
            lastAccessedAt: DateTime.utc(2026),
            epubPath: Value(epub),
          ),
        );
    final chapter = await db
        .into(db.chapters)
        .insert(
          ChaptersCompanion.insert(
            bookId: id,
            chapterIndex: 0,
            title: '第一章',
            translatedTitle: 'Chapter One',
            htmlPrefix: '',
            htmlSuffix: '',
            sourceHref: 'c0.xhtml',
            imageRefs: '[]',
          ),
        );
    final batch = await db
        .into(db.batches)
        .insert(
          BatchesCompanion.insert(
            bookId: id,
            batchIndex: 0,
            batchType: 'content',
            originalText: '昔々',
            translatedText: 'Once upon a time',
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
  }

  /// A library from before accounts had their own, in the support folder.
  Future<void> legacyLibrary(String book) async {
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(File(p.join(dir.path, AccountStorage.databaseFile))),
      ),
    );
    await addBook(db, book, epub: '/books/$book.epub');
    await db.close();
  }

  Future<List<String>> books() async => [
    for (final row
        in await AppDatabase()
            .customSelect('SELECT id FROM books ORDER BY id')
            .get())
      row.read<String>('id'),
  ];

  test('the library from before becomes the signed-out books', () async {
    await legacyLibrary('old');

    final storage = await start();

    expect(storage.slot, DatabaseSlot.unsigned);
    expect(await books(), ['old']);
    expect(currentDatabaseFolder!.path, contains('unsigned'));
    expect(storage.boundAccount, '-');
  });

  test('a device that synced gives the library from before to that '
      'account', () async {
    await legacyLibrary('synced');
    await preferences.setString(accountBoundKey, 'a');

    final storage = await start('a');

    expect(storage.slot, DatabaseSlot.account('a'));
    expect(storage.boundAccount, 'a');
    expect(await books(), ['synced']);
    expect(storage.question, isNull);
  });

  test('merging moves the signed-out books, with their translation and '
      'where their file is, into the account', () async {
    await legacyLibrary('mine');
    final storage = await start();

    await storage.signedIn('a');
    expect(storage.question, const MergeUnsignedQuestion('a'));
    expect(await books(), isEmpty);
    await addBook(AppDatabase(), 'theirs');

    await storage.mergeUnsigned();

    expect(await books(), ['mine', 'theirs']);
    final row = await AppDatabase()
        .customSelect(
          'SELECT b.epub_path, t.translated_text FROM books b '
          'JOIN batches t ON t.book_id = b.id WHERE b.id = ?',
          variables: [Variable.withString('mine')],
        )
        .getSingle();
    expect(row.read<String>('epub_path'), '/books/mine.epub');
    expect(row.read<String>('translated_text'), 'Once upon a time');
    final parts = await AppDatabase()
        .customSelect('SELECT COUNT(*) AS n FROM chapter_batch_junction')
        .getSingle();
    expect(parts.read<int>('n'), 2);

    await storage.signedOut();
    expect(await books(), isEmpty);
  });

  test(
    'merging a book the account has leaves no empty series behind',
    () async {
      final storage = await start();
      Future<int> own(String series) async {
        await addBook(AppDatabase(), 'both');
        final id = await AppDatabase().projectsDao.createProject(series);
        await AppDatabase().booksDao.setProject('both', id);
        return id;
      }

      await own('Signed out');
      await storage.signedIn('a');
      final ours = await own('Account');
      await storage.mergeUnsigned();

      expect(await books(), ['both']);
      expect((await AppDatabase().booksDao.getBook('both'))!.projectId, ours);
      final series = await AppDatabase().projectsDao.getProjects();
      expect(series.map((s) => s.name), isNot(contains('Signed out')));
    },
  );

  test('a new library, with only the honorifics, asks nothing', () async {
    await start();

    await storage!.signedIn('a');

    expect(storage!.question, isNull);
  });

  test('a library the app only opened, with its empty first series, asks '
      'nothing', () async {
    await start();
    await AppDatabase().projectsDao.ensureProject();

    await storage!.signedIn('a');

    expect(storage!.question, isNull);
  });

  test('a series made signed out, even with no books, asks to merge', () async {
    await start();
    await AppDatabase().projectsDao.createProject('Light novels');

    await storage!.signedIn('a');

    expect(storage!.question, const MergeUnsignedQuestion('a'));
  });

  test(
    'an account deleted here gives its books to the signed-out ones',
    () async {
      final storage = await start('a');
      await addBook(AppDatabase(), 'account-book');

      await storage.accountDeletedHere('a');

      expect(storage.slot, DatabaseSlot.unsigned);
      expect(await books(), ['account-book']);
    },
  );
}
