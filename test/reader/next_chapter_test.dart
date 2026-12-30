import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/books/domain/web_novel_details.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/reader/presentation/next_chapter.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';
import '../syosetu_importer_test.dart' show indexPage, episodePage;

const base = 'https://ncode.syosetu.com/n1234ab';

class _NoDetails implements WebNovelDetailsFetcher {
  @override
  Future<WebNovelDetails?> fetch(SyosetuNovelRef novel) async => null;
}

void main() {
  late Directory tmp;
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, SyosetuResponse> routes;
  late List<String> asked;
  final bookId = webNovelBookId(SyosetuNovelRef.fromUserInput(base)!.fileKey);

  /// The site has chapters 1 to [count].
  void site(int count) {
    routes = {
      '$base/': SyosetuResponse(
        200,
        indexPage(episodes: [for (var i = 1; i <= count; i++) (i, '第$i話')]),
      ),
      for (var i = 1; i <= count; i++)
        '$base/$i/': SyosetuResponse(200, episodePage(i, '第$i話', '本文$i')),
    };
  }

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('next_chapter');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    asked = [];
    site(3);
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        databaseProvider.overrideWithValue(db),
        librarySyncProvider.overrideWith((ref) async => null),
        bookDetailsServiceProvider.overrideWithValue(
          BookDetailsService(db, fetcher: _NoDetails()),
        ),
        syosetuImporterFactoryProvider.overrideWithValue(
          () async => SyosetuImporter(
            workDir: tmp,
            sleep: (_) async {},
            fetch: (uri) async {
              asked.add('$uri');
              return routes['$uri'] ?? const SyosetuResponse(404, 'not found');
            },
          ),
        ),
      ],
    );
    // One chapter is here, translated, and the site has [total].
    await db.seedBook(bookId, title: '本');
    await db.seedChapter(bookId, 0, [
      ('本文1', 'Text one.'),
    ], sourceUrl: '$base/1/');
    await db.customStatement(
      "UPDATE books SET input_style = 'syosetu_html', source_url = ?, "
      'total_chapters = 3, project_id = ? WHERE id = ?',
      ['$base/', await db.projectsDao.ensureProject(), bookId],
    );
    // Another run goes, so what is to be translated waits where it shows.
    container.read(isTranslatingProvider.notifier).state = true;
  });

  tearDown(() async {
    container.dispose();
    await db.close();
    await tmp.delete(recursive: true);
  });

  NextChapters next() => container.read(nextChaptersProvider.notifier);
  AwaitedChapter? awaited() => container.read(nextChaptersProvider)[bookId];
  List<List<int>?> queued() => [
    for (final item in container.read(translationQueueProvider).items)
      if (item.bookId == bookId) item.chapterIndices,
  ];
  Future<ChapterOnSite?> onSite() =>
      container.refresh(chapterOnSiteProvider(bookId).future);
  Future<List<String>> titles() async => [
    for (final c in await db.chaptersDao.getChaptersByBook(bookId)) c.title,
  ];

  test('loads one chapter and has it translated before what waits', () async {
    await db.seedBook('other');
    await container
        .read(translationQueueProvider.notifier)
        .add(bookId: 'other', chapterIndices: [0]);
    expect(next().isComing(bookId, null), isFalse);
    final loading = next().load(bookId);
    expect(next().isComing(bookId, null), isTrue);
    await loading;
    // Waiting for its turn it is still on its way, the one after it isn't.
    expect(next().isComing(bookId, 1), isTrue);
    expect(next().isComing(bookId, 2), isFalse);

    expect(await titles(), ['第1話', '第2話']);
    expect(asked, isNot(contains('$base/3/')));
    expect(
      container.read(translationQueueProvider).items.map((i) => i.bookId),
      [bookId, 'other'],
    );
    expect(queued(), [
      [1],
    ]);
    // Only its failure is announced, unlike the book the user queued.
    expect(
      container.read(translationQueueProvider).items.map((i) => i.automatic),
      [true, false],
    );
    // Quietly: nothing stays in the list of imports.
    expect(container.read(webNovelImportsProvider), isEmpty);
  });

  test('a book read as is gets the chapter without a translation', () async {
    await db.booksDao.setReadAsIs(bookId, true);
    await next().load(bookId);
    expect(await titles(), ['第1話', '第2話']);
    expect(queued(), isEmpty);
  });

  test('a chapter that fails says why, waits, and loads on a retry', () async {
    final page = routes.remove('$base/2/')!;
    await next().load(bookId);
    expect(awaited()!.after, 0);
    expect(awaited()!.error, isNotEmpty);

    // Not again by itself.
    asked.clear();
    await next().load(bookId);
    expect(asked, isEmpty);

    routes['$base/2/'] = page;
    await next().request(bookId, after: 0);
    expect(await titles(), ['第1話', '第2話']);
    expect(queued(), [
      [1],
    ]);
  });

  test(
    'a novel with nothing new is asked about once, and says nothing',
    () async {
      site(1);
      await db.customStatement('UPDATE books SET total_chapters = 1');
      final shown = <AwaitedChapter?>[];
      container.listen(
        nextChaptersProvider,
        (_, now) => shown.add(now[bookId]),
      );
      await next().load(bookId);
      expect(asked, ['$base/']);
      await next().load(bookId);
      expect(asked, ['$base/']);
      expect(shown.nonNulls, isEmpty);

      // The next time the book is opened there may be one.
      site(2);
      next().readerOpened(bookId);
      await next().load(bookId);
      expect(await titles(), ['第1話', '第2話']);
    },
  );

  test('asked for, a novel with nothing new says so, and is asked about '
      'again', () async {
    site(1);
    await db.customStatement('UPDATE books SET total_chapters = 1');
    await next().load(bookId);
    expect(awaited(), isNull);

    asked.clear();
    final looking = next().request(bookId, after: 0);
    expect(awaited()!.isLoading, isTrue);
    await looking;
    expect(asked, ['$base/']);
    expect(awaited()!.isThereNone, isTrue);

    site(2);
    await next().request(bookId, after: 0);
    expect(await titles(), ['第1話', '第2話']);
    expect(awaited(), isNull);
    expect(queued(), [
      [1],
    ]);
    // The user waits for this one, so its end is announced.
    expect(
      container.read(translationQueueProvider).items.single.automatic,
      isFalse,
    );
  });

  test(
    'asked for while it is being looked for, it says how that goes',
    () async {
      site(1);
      await db.customStatement('UPDATE books SET total_chapters = 1');
      final quiet = next().load(bookId);
      await next().request(bookId, after: 0);
      await quiet;
      expect(asked, ['$base/']);
      expect(awaited()!.isThereNone, isTrue);
    },
  );

  test('a finished novel read to its end is left alone', () async {
    await db.customStatement(
      "UPDATE books SET total_chapters = 1, story_status = 'finished'",
    );
    await next().load(bookId);
    expect(asked, isEmpty);
    expect(await onSite(), isNull);
  });

  test('knows whether the site has another chapter, or may have', () async {
    expect(await onSite(), ChapterOnSite.listed);
    await db.customStatement('UPDATE books SET total_chapters = 1');
    expect(await onSite(), ChapterOnSite.possible);
    await db.seedBook('file');
    await db.seedChapter('file', 0, [('一', 'One.')]);
    expect(
      await container.refresh(chapterOnSiteProvider('file').future),
      isNull,
    );
  });

  test('a book still in the cloud is left to the sync', () async {
    await db.customStatement("UPDATE books SET download_state = 'downloading'");
    await next().load(bookId);
    expect(asked, isEmpty);
    expect(awaited(), isNull);
  });

  test('a chapter is translated once, and not when it is already', () async {
    await db.seedChapter(bookId, 1, [('本文2', null)]);
    await next().translate(bookId, 0);
    expect(queued(), isEmpty);
    await next().translate(bookId, 1);
    await next().translate(bookId, 1);
    expect(queued(), [
      [1],
    ]);
    // Taken out by hand, it stays out while the reader is open.
    container.read(translationQueueProvider.notifier).clear();
    await next().translate(bookId, 1);
    expect(queued(), isEmpty);
  });
}
