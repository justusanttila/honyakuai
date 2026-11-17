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

  int start() {
    return container
        .read(webNovelImportsProvider.notifier)
        .start(
          base,
          (importer, cancel, onProgress) => importer.importFromInput(
            '$base/',
            cancel: cancel,
            onProgress: onProgress,
          ),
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

  test('an import adds the novel to the project without a dialog', () async {
    final id = start();
    expect(job(id).running, isTrue);
    await until(() => !job(id).running);

    expect(job(id).stage, WebNovelImportStage.done);
    expect(job(id).result!.episodeCount, 2);
    final books = await db.booksDao.getProjectBooks(projectId);
    expect(books.map((b) => b.id), [job(id).bookId]);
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

  test('a novel being translated waits for the run to finish', () async {
    final path = '${tmp.path}/n1234ab.html';
    container.read(activeRunProvider.notifier).state = ActiveRun(
      bookId: bookIdForPath(path),
      epubPath: path,
    );
    final id = start();
    await until(() => job(id).stage == WebNovelImportStage.waitingForRun);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(job(id).stage, WebNovelImportStage.waitingForRun);
    expect(await db.booksDao.getProjectBooks(projectId), isEmpty);

    container.read(activeRunProvider.notifier).state = null;
    await until(() => job(id).stage == WebNovelImportStage.done);
    expect(await db.booksDao.getProjectBooks(projectId), hasLength(1));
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
}
