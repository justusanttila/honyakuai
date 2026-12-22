import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/presentation/book_files_cleanup.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/glossary/data/repositories/glossary_repository.dart';
import 'package:honyakuai/features/glossary/presentation/providers/glossary_provider.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/projects/presentation/project_controller.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/tiny_epub.dart';
import '../helpers/texts.dart';

AppDatabase memoryDatabase() =>
    AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));

Future<ProviderContainer> container(
  AppDatabase db, {
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(
        await SharedPreferences.getInstance(),
      ),
      databaseProvider.overrideWithValue(db),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> addText(AppDatabase db, String bookId) =>
    db.seedChapter(bookId, 0, [('一。', 'One.')]);

void main() {
  late AppDatabase db;
  late ProjectLibrary library;

  setUp(() {
    BookPaths.clear();
    db = memoryDatabase();
    library = ProjectLibrary(db);
  });
  tearDown(() => db.close());

  List<String> userTerms(List<GlossaryEntry> glossary) => [
    for (final e in glossary)
      if (!e.isSystem) '${e.term}=${e.preferredEnglish}',
  ];

  group('glossary', () {
    test('each project has its own terms and the shared honorifics', () async {
      final c = await container(db);
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Other series');
      final manager = c.read(glossaryManagerProvider.notifier);
      final repo = GlossaryRepository(database: db);

      c.read(currentProjectIdProvider.notifier).state = first;
      await manager.addEntry(
        GlossaryEntry(term: '勇者', preferredEnglish: 'Hero'),
      );
      c.read(currentProjectIdProvider.notifier).state = second;
      await manager.addEntry(
        GlossaryEntry(term: '勇者', preferredEnglish: 'the Brave'),
      );

      final a = await repo.fetchGlossary(projectId: first);
      final b = await repo.fetchGlossary(projectId: second);
      expect(userTerms(a), ['勇者=Hero']);
      expect(userTerms(b), ['勇者=the Brave']);
      expect(a.where((e) => e.isSystem), isNotEmpty);
      expect(
        a.where((e) => e.isSystem).length,
        b.where((e) => e.isSystem).length,
      );

      // The glossary screen follows the open project.
      // Riverpod 3 pauses a provider nobody listens to, so a bare read of a
      // stream's future would wait forever; the screen listens.
      final screen = c.listen(userGlossaryEntriesProvider, (_, _) {});
      addTearDown(screen.close);
      expect(userTerms(await c.read(userGlossaryEntriesProvider.future)), [
        '勇者=the Brave',
      ]);
    });

    test(
      'changing a loaded term changes it instead of adding a copy',
      () async {
        final c = await container(db);
        final project = await db.projectsDao.ensureProject();
        c.read(currentProjectIdProvider.notifier).state = project;
        final manager = c.read(glossaryManagerProvider.notifier);
        final repo = GlossaryRepository(database: db);
        await manager.addEntry(
          GlossaryEntry(term: '魔王', preferredEnglish: 'Demon King'),
        );

        final loaded = (await repo.fetchGlossary(
          projectId: project,
        )).firstWhere((e) => e.term == '魔王');
        expect(loaded.id, isNotNull);
        await manager.updateEntry(
          loaded.id!,
          GlossaryEntry(term: '魔王', preferredEnglish: 'Demon Lord'),
        );

        expect(userTerms(await repo.fetchGlossary(projectId: project)), [
          '魔王=Demon Lord',
        ]);
      },
    );

    test('adding a term the project has changes that term', () async {
      final c = await container(db);
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Other series');
      final manager = c.read(glossaryManagerProvider.notifier);
      final repo = GlossaryRepository(database: db);
      c.read(currentProjectIdProvider.notifier).state = second;
      await manager.addEntry(
        GlossaryEntry(term: '魔王', preferredEnglish: 'Maou'),
      );
      c.read(currentProjectIdProvider.notifier).state = first;
      await manager.addEntry(
        GlossaryEntry(term: '魔王', preferredEnglish: 'Demon King'),
      );

      await manager.addEntry(
        GlossaryEntry(term: '魔王', preferredEnglish: 'Demon Lord'),
      );

      expect(userTerms(await repo.fetchGlossary(projectId: first)), [
        '魔王=Demon Lord',
      ]);
      expect(userTerms(await repo.fetchGlossary(projectId: second)), [
        '魔王=Maou',
      ]);
    });

    test('a YAML file is added to one project only', () async {
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Other series');
      final dir = await Directory.systemTemp.createTemp('glossary');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/g.yaml');
      final repo = GlossaryRepository(database: db);
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '聖女',
          preferredEn: 'Saint',
          aliases: [],
          updatedAt: DateTime(2026),
          projectId: Value(first),
        ),
      );
      await repo.exportToYaml(file.path, projectId: first);

      await repo.importFromYaml(file.path, projectId: second);
      await repo.importFromYaml(file.path, projectId: second);

      expect(userTerms(await repo.fetchGlossary(projectId: second)), [
        '聖女=Saint',
      ]);
      expect(userTerms(await repo.fetchGlossary(projectId: first)), [
        '聖女=Saint',
      ]);
    });

    test('deleting a book keeps the project glossary', () async {
      final project = await db.projectsDao.ensureProject();
      final book = await library.addOrOpen(
        projectId: project,
        path: '/books/one.epub',
      );
      await addText(db, book.id);
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '聖女',
          preferredEn: 'Saint',
          aliases: [],
          updatedAt: DateTime(2026),
          projectId: Value(project),
        ),
      );

      await TranslationRepository(db: db).deleteBook(book.id);

      expect(await db.booksDao.getBook(book.id), isNull);
      expect(await db.paragraphsDao.rowsOfBook(book.id), isEmpty);
      expect(
        userTerms(
          await GlossaryRepository(
            database: db,
          ).fetchGlossary(projectId: project),
        ),
        ['聖女=Saint'],
      );
    });
  });

  group('books', () {
    test(
      'a project holds several books; a file belongs to one project',
      () async {
        final first = await db.projectsDao.ensureProject();
        final second = await db.projectsDao.createProject('Other series');
        final one = await library.addOrOpen(
          projectId: first,
          path: '/books/one.epub',
          inputStyle: 'epub',
        );
        await library.addOrOpen(projectId: first, path: '/books/two.epub');

        expect(
          [for (final b in await db.booksDao.getProjectBooks(first)) b.title],
          ['one', 'two'],
        );
        // Adding the same file again opens the same book.
        final again = await library.addOrOpen(
          projectId: first,
          path: '/books/one.epub',
        );
        expect(again.id, one.id);
        expect(await db.booksDao.getProjectBooks(first), hasLength(2));

        await expectLater(
          library.addOrOpen(projectId: second, path: '/books/one.epub'),
          throwsA(isA<BookInOtherProjectException>()),
        );
        expect(await db.booksDao.getProjectBooks(second), isEmpty);
      },
    );

    test('a book whose file moved keeps its translation', () async {
      final project = await db.projectsDao.ensureProject();
      final book = await library.addOrOpen(
        projectId: project,
        path: '/books/one.epub',
      );
      await addText(db, book.id);

      await library.locate(book, '/elsewhere/renamed.epub');

      expect(bookIdForPath('/elsewhere/renamed.epub'), book.id);
      // The app starts again and still knows.
      BookPaths.clear();
      await library.loadPaths();
      expect(bookIdForPath('/elsewhere/renamed.epub'), book.id);
      expect(
        await db.paragraphsDao.rowsOfBook(
          bookIdForPath('/elsewhere/renamed.epub'),
        ),
        hasLength(1),
      );
      final reopened = await library.addOrOpen(
        projectId: project,
        path: '/elsewhere/renamed.epub',
      );
      expect(reopened.id, book.id);
    });

    test('deleting a project deletes its books and glossary only', () async {
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Other series');
      final kept = await library.addOrOpen(
        projectId: first,
        path: '/books/one.epub',
      );
      final gone = await library.addOrOpen(
        projectId: second,
        path: '/books/two.epub',
      );
      await addText(db, kept.id);
      await addText(db, gone.id);
      for (final project in [first, second]) {
        await db.glossaryDao.upsertEntry(
          GlossaryEntriesCompanion.insert(
            term: '聖女',
            preferredEn: 'Saint $project',
            aliases: [],
            updatedAt: DateTime(2026),
            projectId: Value(project),
          ),
        );
      }

      await library.deleteProject(second);

      expect(await db.projectsDao.getProjects(), hasLength(1));
      expect(await db.paragraphsDao.rowsOfBook(gone.id), isEmpty);
      expect(await db.paragraphsDao.rowsOfBook(kept.id), hasLength(1));
      expect(await db.glossaryDao.getProjectUserEntries(second), isEmpty);
      expect(await db.glossaryDao.getProjectUserEntries(first), hasLength(1));
      expect(await db.glossaryDao.getSystemEntries(), isNotEmpty);
    });
  });

  group('series of their own', () {
    test('a new book gets a series named after it, which follows its '
        'titles until renamed by hand', () async {
      await db.projectsDao.ensureProject();
      final book = await library.addInNewSeries(path: '/books/vol1.epub');
      final series = (await db.projectsDao.getProject(book.projectId!))!;
      expect(series.name, 'vol1');

      // Storing the chapters gives the book its real title.
      await db.booksDao.upsertBook(
        BooksCompanion.insert(
          id: book.id,
          title: '本の題名',
          language: 'ja',
          createdAt: DateTime(2026),
          lastAccessedAt: DateTime(2026),
        ),
      );
      expect((await db.projectsDao.getProject(series.id))!.name, '本の題名');
      expect((await db.booksDao.getBook(book.id))!.projectId, series.id);

      await db.booksDao.updateTranslatedMetadata(book.id, 'The Title', '');
      expect((await db.projectsDao.getProject(series.id))!.name, 'The Title');
      await db.booksDao.setTranslatedTitle(book.id, 'A Better Title');
      expect(
        (await db.projectsDao.getProject(series.id))!.name,
        'A Better Title',
      );

      // Renamed by hand: the series keeps its name.
      await db.projectsDao.renameProject(series.id, 'My series');
      await db.booksDao.setTranslatedTitle(book.id, 'Another Title');
      expect((await db.projectsDao.getProject(series.id))!.name, 'My series');

      // Adding the same file again keeps it in its series.
      final again = await library.addInNewSeries(path: '/books/vol1.epub');
      expect(again.projectId, series.id);
      expect(await db.projectsDao.getProjects(), hasLength(2));
    });

    test(
      'a series of several books is not renamed after one of them',
      () async {
        final first = await db.projectsDao.createProject('one');
        final a = await library.addOrOpen(
          projectId: first,
          path: '/b/one.epub',
        );
        await library.addOrOpen(projectId: first, path: '/b/two.epub');
        await db.booksDao.updateTranslatedMetadata(a.id, 'One', '');
        expect((await db.projectsDao.getProject(first))!.name, 'one');
      },
    );

    test('moving a book to a new series copies the glossary', () async {
      final first = await db.projectsDao.ensureProject();
      final book = await library.addOrOpen(
        projectId: first,
        path: '/b/one.epub',
      );
      await library.addOrOpen(projectId: first, path: '/b/two.epub');
      final c = await container(db);
      c.read(currentProjectIdProvider.notifier).state = first;
      await c
          .read(glossaryManagerProvider.notifier)
          .addEntry(GlossaryEntry(term: '勇者', preferredEnglish: 'Hero'));

      final id = await library.moveToNewSeries(book, 'One');
      expect((await db.booksDao.getBook(book.id))!.projectId, id);
      expect((await db.projectsDao.getProject(id))!.name, 'One');
      final copied = await GlossaryRepository(
        database: db,
      ).fetchGlossary(projectId: id);
      expect(userTerms(copied), ['勇者=Hero']);
      final kept = await GlossaryRepository(
        database: db,
      ).fetchGlossary(projectId: first);
      expect(userTerms(kept), ['勇者=Hero']);
    });

    test('splitting a series gives each book but the first its own', () async {
      final first = await db.projectsDao.ensureProject();
      final one = await library.addOrOpen(
        projectId: first,
        path: '/b/one.epub',
      );
      final two = await library.addOrOpen(
        projectId: first,
        path: '/b/two.epub',
      );
      final three = await library.addOrOpen(
        projectId: first,
        path: '/b/three.epub',
      );
      await db.booksDao.setTranslatedTitle(two.id, 'Two');
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '勇者',
          preferredEn: 'Hero',
          aliases: [],
          updatedAt: DateTime(2026),
          projectId: Value(first),
        ),
      );

      final moved = await library.splitSeries(first);
      expect(moved.map((b) => b.id), [two.id, three.id]);
      expect((await db.booksDao.getBook(one.id))!.projectId, first);
      final twoSeries = (await db.booksDao.getBook(two.id))!.projectId!;
      final threeSeries = (await db.booksDao.getBook(three.id))!.projectId!;
      expect({first, twoSeries, threeSeries}, hasLength(3));
      expect((await db.projectsDao.getProject(twoSeries))!.name, 'Two');
      // The app's own "My books" is named after the book it keeps.
      expect((await db.projectsDao.getProject(first))!.name, isNot('My books'));
      for (final id in [first, twoSeries, threeSeries]) {
        final glossary = await GlossaryRepository(
          database: db,
        ).fetchGlossary(projectId: id);
        expect(userTerms(glossary), ['勇者=Hero']);
      }
      // A series of one book has nothing to split.
      expect(await library.splitSeries(twoSeries), isEmpty);
    });
  });

  group('switching', () {
    test('opening a project opens the book last used in it', () async {
      final c = await container(db);
      final controller = c.read(projectControllerProvider);
      await controller.start();
      final first = c.read(currentProjectIdProvider)!;
      final one = await controller.addFile('/books/one.epub', projectId: first);
      expect(c.read(currentBookIdProvider), one.id);

      final second = await controller.create('Other series');
      expect(c.read(currentProjectIdProvider), second);
      expect(c.read(epubPathProvider), isNull);
      final two = await controller.addFile(
        '/books/two.epub',
        projectId: second,
      );
      expect(c.read(currentBookIdProvider), two.id);

      await controller.select(first);
      expect(c.read(epubPathProvider), '/books/one.epub');
      expect(c.read(currentBookIdProvider), one.id);
    });

    test('a book from an older version lets go of its file at the start and '
        'stays open', () async {
      final tmp = await Directory.systemTemp.createTemp('cleanup');
      addTearDown(() => tmp.delete(recursive: true));
      final file = await writeTinyEpub('${tmp.path}/old.epub');
      final book = await library.addOrOpen(
        projectId: await db.projectsDao.ensureProject(),
        path: file.path,
      );
      await addText(db, book.id);
      await db.customStatement(
        "UPDATE books SET images_stored_at = '2026-01-01T00:00:00Z', "
        "cover_picture = ''",
      );
      final c = await container(db);
      await c.read(projectControllerProvider).openBook(book);
      expect(c.read(epubPathProvider), file.path);

      await c.read(bookFilesCleanupProvider.future);

      expect((await db.booksDao.getBook(book.id))!.epubPath, isNull);
      expect(c.read(epubPathProvider), missingFilePath(book.id));
      expect(c.read(currentBookIdProvider), book.id);
      expect(c.read(epubPathValidProvider), isTrue);
      // It is the user's own file.
      expect(file.existsSync(), isTrue);
    });

    test('the app reopens the project of the book that was open', () async {
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Other series');
      await library.addOrOpen(projectId: second, path: '/books/two.epub');
      final c = await container(
        db,
        prefs: {'epub_path': '/books/two.epub', 'current_project_id': first},
      );

      await c.read(projectControllerProvider).start();

      expect(c.read(currentProjectIdProvider), second);
    });
  });

  test('books and glossary from before projects become one project', () async {
    const before = '''
      CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL,
        author TEXT, language TEXT NOT NULL, epub_path TEXT, yaml_path TEXT,
        translated_title TEXT, translated_author TEXT,
        created_at TEXT NOT NULL, last_accessed_at TEXT NOT NULL);
      CREATE TABLE glossary_entries (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        term TEXT NOT NULL, preferred_en TEXT NOT NULL, notes TEXT,
        priority INTEGER NOT NULL DEFAULT 0, aliases TEXT NOT NULL,
        last_seen_chapter TEXT, is_system INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL);
      INSERT INTO books VALUES ('b1', 'Old book', NULL, 'ja', NULL, NULL, NULL, NULL, '2026-01-01T00:00:00.000Z', '2026-01-01T00:00:00.000Z');
      INSERT INTO glossary_entries (term, preferred_en, aliases, is_system, updated_at)
        VALUES ('勇者', 'Hero', '', 0, '2026-01-01T00:00:00.000Z'),
          ('さん', 'san', '', 1, '2026-01-01T00:00:00.000Z');
      PRAGMA user_version = 16;
    ''';
    final old = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase.memory(setup: (raw) => raw.execute(before)),
      ),
    );
    addTearDown(old.close);

    final projects = await old.projectsDao.getProjects();
    expect(projects, hasLength(1));
    final id = projects.single.id;
    expect((await old.booksDao.getProjectBooks(id)).single.title, 'Old book');
    final glossary = await GlossaryRepository(
      database: old,
    ).fetchGlossary(projectId: id);
    expect(userTerms(glossary), ['勇者=Hero']);
    // The honorific it had, and the words for siblings added since.
    expect(
      glossary.where((e) => e.isSystem).map((e) => e.term),
      containsAll(['さん', '兄貴', 'アニキ']),
    );
    // A book stored before paths were kept can still be opened for review.
    final book = await old.booksDao.getBook('b1');
    await ProjectLibrary(old).loadPaths();
    expect(bookIdForPath(ProjectLibrary.pathOf(book!)), 'b1');
  });
  group('read as is', () {
    late Directory tmp;
    late AppDatabase db;
    late ProviderContainer c;
    setUp(() async {
      BookPaths.clear();
      tmp = await Directory.systemTemp.createTemp('read_as_is');
      db = memoryDatabase();
      c = await container(db);
    });
    tearDown(() async {
      await db.close();
      await tmp.delete(recursive: true);
    });

    Future<Book> add(
      String target, {
      bool readAsIs = false,
      String name = 'tiny.epub',
    }) async {
      c.read(targetLanguageProvider.notifier).state = target;
      final file = File('${tmp.path}/$name');
      if (!await file.exists()) await writeTinyEpub(file.path);
      return c
          .read(projectControllerProvider)
          .addFileTo(null, file.path, readAsIs: readAsIs);
    }

    test('a book in the translation language is read as is', () async {
      final book = await add('ja');
      expect(book.language, 'ja');
      expect(book.readAsIs, isTrue);
    });

    test('a book to translate is not, unless asked', () async {
      expect((await add('en')).readAsIs, isFalse);
      expect(
        (await add('en', readAsIs: true, name: 'other.epub')).readAsIs,
        isTrue,
      );
    });

    test('adding a translated book again leaves it translated', () async {
      final book = await add('en');
      final again = await add('ja');
      expect(again.id, book.id);
      expect(again.readAsIs, isFalse);
    });
  });
}
