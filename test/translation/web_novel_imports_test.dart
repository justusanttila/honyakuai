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

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('web_imports');
    BookPaths.clear();
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final routes = {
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
            fetch: (uri) async =>
                routes[uri.toString()] ??
                const SyosetuResponse(404, 'not found'),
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

  int start({int? into}) {
    return container
        .read(webNovelImportsProvider.notifier)
        .start(
          base,
          (importer, cancel, onProgress) => importer.importFromInput(
            '$base/',
            cancel: cancel,
            onProgress: onProgress,
          ),
          projectId: into,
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
}
