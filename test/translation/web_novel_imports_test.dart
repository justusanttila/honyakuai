import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/account/account_switching.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/books/domain/web_novel_details.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/projects/presentation/project_controller.dart';
import 'package:honyakuai/features/translation/presentation/providers/chapter_status_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../syosetu_importer_test.dart' show indexPage, episodePage;

const base = 'https://ncode.syosetu.com/n1234ab';

class _FakeDetails implements WebNovelDetailsFetcher {
  @override
  Future<WebNovelDetails?> fetch(SyosetuNovelRef novel) async =>
      const WebNovelDetails(
        synopsis: 'あらすじ',
        tags: ['異世界'],
        totalChapters: 40,
        status: 'ongoing',
      );
}

void main() {
  late Directory tmp;
  late AppDatabase db;
  late ProviderContainer container;
  late int projectId;
  late Map<String, SyosetuResponse> routes;

  /// Pages that are answered only once their completer is.
  late Map<String, Completer<void>> slow;

  /// The pages asked for so far.
  late Set<String> asked;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('web_imports');
    BookPaths.clear();
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    slow = {};
    asked = {};
    routes = {
      '$base/': SyosetuResponse(
        200,
        indexPage(episodes: [(1, '一話'), (2, '二話')]),
      ),
      '$base/1/': SyosetuResponse(200, episodePage(1, '一話', '本文一')),
      '$base/2/': SyosetuResponse(200, episodePage(2, '二話', '本文二')),
    };
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        bookDetailsServiceProvider.overrideWithValue(
          BookDetailsService(db, fetcher: _FakeDetails()),
        ),
        syosetuImporterFactoryProvider.overrideWithValue(
          () async => SyosetuImporter(
            workDir: tmp,
            sleep: (_) async {},
            fetch: (uri) async {
              asked.add('$uri');
              await slow['$uri']?.future;
              return routes['$uri'] ?? const SyosetuResponse(404, 'not found');
            },
          ),
        ),
      ],
    );
    projectId = await db.projectsDao.ensureProject();
    container.read(currentProjectIdProvider.notifier).state = projectId;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await tmp.delete(recursive: true);
  });

  int start({int? into, int first = 1, bool quiet = false}) {
    return container
        .read(webNovelImportsProvider.notifier)
        .start(
          base,
          (importer, cancel, onProgress) => importer.importFromInput(
            '$base/',
            firstEpisode: first,
            cancel: cancel,
            onProgress: onProgress,
          ),
          projectId: into,
          quiet: quiet,
        );
  }

  WebNovelImport job(int id) =>
      container.read(webNovelImportsProvider.notifier).byId(id)!;

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('an import makes the novel a series of its own', () async {
    final id = start();
    expect(job(id).running, isTrue);
    await until(() => !job(id).running);

    expect(job(id).stage, WebNovelImportStage.done);
    expect(job(id).result!.episodeCount, 2);
    expect(await db.booksDao.getProjectBooks(projectId), isEmpty);
    final books = await db.booksDao.getAllBooks();
    expect(books.map((b) => b.id), [job(id).bookId]);
    final series = await db.projectsDao.getProject(books.single.projectId!);
    expect(series!.name, job(id).result!.title);
    expect(series.id, isNot(projectId));
    // It does not open the book on its own.
    expect(container.read(epubPathProvider), isNull);

    // The novel's details are looked up for its book page.
    Book? book;
    for (var i = 0; i < 100; i++) {
      book = await db.booksDao.getBook(job(id).bookId!);
      if (book?.synopsis != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(book!.synopsis, 'あらすじ');
    expect(book.tagList, ['異世界']);
    expect(book.totalChapters, 40);
    expect(book.storyStatus, 'ongoing');
  });

  test(
    'an import can join a series, and loading more keeps it there',
    () async {
      final id = start(into: projectId);
      await until(() => !job(id).running);
      final books = await db.booksDao.getProjectBooks(projectId);
      expect(books.map((b) => b.id), [job(id).bookId]);

      // Importing it again with "a new series" keeps it where it is.
      final again = start();
      await until(() => !job(again).running);
      expect(job(again).stage, WebNovelImportStage.done);
      expect(job(again).otherProject, isNull);
      expect(await db.booksDao.getProjectBooks(projectId), hasLength(1));
      expect(await db.projectsDao.getProjects(), hasLength(1));
    },
  );

  test('loading more adds the new chapters after the ones here, and no file '
      'is kept', () async {
    final id = start(first: 2);
    await until(() => !job(id).running);
    final bookId = job(id).bookId!;
    expect((await db.booksDao.getBook(bookId))!.epubPath, isNull);
    // Nothing downloaded is left beside the library.
    expect(tmp.listSync(), isEmpty);
    container.listen(bookProvider(bookId), (_, _) {});
    await container.read(bookProvider(bookId).future);
    container.listen(webNovelChapterRangeProvider(bookId), (_, _) {});
    expect(await container.read(webNovelChapterRangeProvider(bookId).future), (
      first: 2,
      last: 2,
    ));
    expect(
      container.read(syosetuNovelOfBookProvider(bookId))!.ncode,
      'n1234ab',
    );
    final before = (await db.chaptersDao.getChaptersByBook(bookId)).single;
    final line = (await db.paragraphsDao.rowsOf(before.id)).first;
    await db.paragraphsDao.saveTranslations({line.id: 'Text two.'});

    routes['$base/'] = SyosetuResponse(
      200,
      indexPage(episodes: [(1, '一話'), (2, '二話'), (3, '三話')]),
    );
    routes['$base/3/'] = SyosetuResponse(200, episodePage(3, '三話', '本文三'));
    final more = start();
    await until(() => !job(more).running);
    expect(job(more).result!.keptEpisodes, 1);
    expect(job(more).result!.addedEpisodes, 1);

    final chapters = await db.chaptersDao.getChaptersByBook(bookId);
    expect(chapters.map((c) => c.title), ['二話', '三話']);
    expect(chapters.map((c) => c.chapterIndex), [0, 1]);
    expect(chapters.map((c) => c.sourceUrl), ['$base/2/', '$base/3/']);
    // The page's address says the number, so nothing else has to.
    expect(chapters.map((c) => c.siteNumber), [null, null]);
    expect(chapters.first.id, before.id);
    expect(
      (await db.paragraphsDao.rowsOf(before.id)).first.translation,
      'Text two.',
    );
    expect(tmp.listSync(), isEmpty);
  });

  test('a novel that is only in the cloud is not imported a second '
      'time', () async {
    final id = start();
    await until(() => !job(id).running);
    final bookId = job(id).bookId!;
    await db.paragraphsDao.deleteByBook(bookId);
    await db.chaptersDao.deleteChaptersByBook(bookId);
    await db.customStatement("UPDATE books SET download_state = 'cloud'");
    final again = start();
    await until(() => !job(again).running);
    expect(job(again).stage, WebNovelImportStage.failed);
    expect(job(again).error, contains('only in the cloud'));
    expect(await db.chaptersDao.getChaptersByBook(bookId), isEmpty);
  });

  test('a novel being translated gets its chapters at once', () async {
    final path = '${tmp.path}/n1234ab.html';
    container.read(activeRunProvider.notifier).state = ActiveRun(
      bookId: webNovelBookId('n1234ab'),
      epubPath: path,
    );
    final id = start();
    await until(() => !job(id).running);
    expect(job(id).stage, WebNovelImportStage.done);
    expect(await db.booksDao.getAllBooks(), hasLength(1));
    // The run is still going.
    expect(container.read(activeRunProvider), isNotNull);
  });

  group('while the chapters load', () {
    final bookId = webNovelBookId('n1234ab');
    late Completer<void> second;

    setUp(() => second = slow['$base/2/'] = Completer<void>());

    Future<List<String>> titles() async => [
      for (final c in await db.chaptersDao.getChaptersByBook(bookId)) c.title,
    ];

    /// Starts an import and waits until its first chapter is in the book.
    Future<int> untilFirst() async {
      List<String> listed() => [
        for (final c
            in container.read(bookChaptersProvider(bookId)).value ?? const [])
          c.title,
      ];
      container.listen(bookChaptersProvider(bookId), (_, _) {});
      final id = start();
      await until(() => listed().isNotEmpty);
      expect(listed(), ['一話']);
      await until(() => asked.contains('$base/2/'));
      expect(job(id).running, isTrue);
      return id;
    }

    test('each one is in the book as soon as it is here', () async {
      final id = await untilFirst();
      Book? book;
      for (var i = 0; i < 200 && book?.totalChapters == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        book = await db.booksDao.getBook(bookId);
      }
      expect(book!.projectId, isNotNull);
      expect(book.totalChapters, isNotNull);

      second.complete();
      await until(() => !job(id).running);
      expect(job(id).stage, WebNovelImportStage.done);
      expect(job(id).result!.addedEpisodes, 2);
      expect(await titles(), ['一話', '二話']);
      expect(tmp.listSync(), isEmpty);
    });

    test('stopping keeps those that came, and the next import goes on after '
        'them', () async {
      routes['$base/'] = SyosetuResponse(
        200,
        indexPage(episodes: [(1, '一話'), (2, '二話'), (3, '三話')]),
      );
      routes['$base/3/'] = SyosetuResponse(200, episodePage(3, '三話', '本文三'));
      final id = await untilFirst();
      container.read(webNovelImportsProvider.notifier).cancel(id);
      // The second page was asked for already, so it still goes in.
      second.complete();
      await until(() => !job(id).running);
      expect(job(id).stage, WebNovelImportStage.stopped);
      expect(job(id).error, contains('are in the book'));
      expect(await titles(), ['一話', '二話']);
      final again = start();
      await until(() => !job(again).running);
      expect(job(again).stage, WebNovelImportStage.done);
      expect(await titles(), ['一話', '二話', '三話']);
    });

    test('one that fails leaves those that came in the book', () async {
      final id = await untilFirst();
      second.completeError(StateError('broken'));
      await until(() => !job(id).running);
      expect(job(id).stage, WebNovelImportStage.failed);
      expect(await titles(), ['一話']);
    });

    test('deleting the book stops the import and does not bring it '
        'back', () async {
      final id = await untilFirst();
      final book = await db.booksDao.getBook(bookId);
      await container.read(projectControllerProvider).deleteBook(book!);
      second.complete();
      await until(() => !job(id).running);
      expect(job(id).stage, WebNovelImportStage.stopped);
      expect(job(id).error, contains('deleted'));
      expect(await db.booksDao.getBook(bookId), isNull);
      expect(await titles(), isEmpty);
    });

    test('a very long book takes each as it comes too', () async {
      second.complete();
      final first = start();
      await until(() => !job(first).running);
      await db.batch((batch) {
        for (var i = 2; i < 2000; i++) {
          batch.insert(
            db.chapters,
            ChaptersCompanion.insert(
              bookId: bookId,
              chapterIndex: i,
              title: '${i + 1}話',
              translatedTitle: '',
              htmlPrefix: '',
              htmlSuffix: '',
              sourceHref: '',
              imageRefs: '[]',
              sourceUrl: Value('$base/${i + 1}/'),
            ),
          );
        }
      });
      final contents = indexPage(
        episodes: [for (var i = 1991; i <= 2004; i++) (i, '$i話')],
      );
      routes['$base/'] = SyosetuResponse(200, contents);
      routes['$base/?p=20'] = SyosetuResponse(200, contents);
      for (var i = 2001; i <= 2004; i++) {
        routes['$base/$i/'] = SyosetuResponse(200, episodePage(i, '$i話', '本文'));
      }
      final last = slow['$base/2004/'] = Completer<void>();
      final id = start();
      await until(() => asked.contains('$base/2004/'));
      Future<int> stored() async =>
          (await db.chaptersDao.endsOf(bookId))!.count;
      expect(await stored(), 2003);
      last.completeError(StateError('broken'));
      await until(() => !job(id).running);
      expect(await stored(), 2003);
    });
  });

  test('a stopped import says so and can be removed', () async {
    final notifier = container.read(webNovelImportsProvider.notifier);
    final id = start();
    notifier.cancel(id);
    await until(() => !job(id).running);
    expect(job(id).stage, WebNovelImportStage.stopped);
    notifier.dismiss(id);
    expect(container.read(webNovelImportsProvider), isEmpty);
  });

  test(
    'Clear finished removes the ended imports and keeps running ones',
    () async {
      final notifier = container.read(webNovelImportsProvider.notifier);
      final stopped = start();
      notifier.cancel(stopped);
      final done = start();
      await until(() => !job(stopped).running && !job(done).running);
      final running = start();
      notifier.clearFinished();
      expect(container.read(webNovelImportsProvider).map((j) => j.id), [
        running,
      ]);
      await until(() => !job(running).running);
    },
  );

  // Signing out stops a running import before the library closes, and
  // only goes on once it has ended, keeping what it fetched.
  test('stopping running work waits until every import has stopped', () async {
    final first = start();
    final second = start();
    await stopRunningWork(container);
    expect(job(first).stage, WebNovelImportStage.stopped);
    expect(job(second).stage, WebNovelImportStage.stopped);
  });

  group('a novel that is loading already', () {
    Future<List<String>> titles() async => [
      for (final book in await db.booksDao.getAllBooks())
        for (final c in await db.chaptersDao.getChaptersByBook(book.id))
          c.title,
    ];

    test('is not loaded a second time beside it', () async {
      final page = slow['$base/2/'] = Completer();
      final first = start();
      await until(() => asked.contains('$base/2/'));
      expect(start(), first);
      page.complete();
      await until(() => !job(first).running);
      expect(await titles(), hasLength(2));
      expect(container.read(webNovelImportsProvider), hasLength(1));
    });

    test('by itself is loaded further once that is done', () async {
      final page = slow['$base/2/'] = Completer();
      final quiet = start(quiet: true);
      await until(() => asked.contains('$base/2/'));
      final own = start();
      expect(own, isNot(quiet));
      page.complete();
      await until(() => !job(own).running);
      expect(await titles(), hasLength(2));
      expect(container.read(webNovelImportsProvider).map((j) => j.id), [own]);
    });
  });
}
