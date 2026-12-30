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
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';
import '../syosetu_importer_test.dart' show indexPage, episodePage;

const _base = 'https://ncode.syosetu.com/n1234ab';

class _NoDetails implements WebNovelDetailsFetcher {
  @override
  Future<WebNovelDetails?> fetch(SyosetuNovelRef novel) async => null;
}

/// The end of a web novel in the reader, with "Get the next chapter ready"
/// off, as it is at first.
void main() {
  final bookId = webNovelBookId(SyosetuNovelRef.fromUserInput(_base)!.fileKey);
  late Directory tmp;
  late AppDatabase db;

  /// How many chapters the site has.
  late int onSite;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Opens the book with chapter 1 here, of [listed] the site had when last
  /// asked and [has] it has now.
  Future<ProviderContainer> open(
    WidgetTester tester, {
    required int listed,
    required int has,
    String? status,
    bool readAsIs = false,
    int lines = 1,
  }) async {
    onSite = has;
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(() async {
      tmp = await Directory.systemTemp.createTemp('load_next');
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      await db.seedBook(bookId, title: '本');
      await db.seedChapter(bookId, 0, [
        for (var i = 1; i <= lines; i++) ('本文$i', 'Text $i.'),
      ], sourceUrl: '$_base/1/');
      await db.customStatement(
        "UPDATE books SET input_style = 'syosetu_html', source_url = ?, "
        'total_chapters = ?, story_status = ?, project_id = ? WHERE id = ?',
        [
          '$_base/',
          listed,
          status,
          await db.projectsDao.ensureProject(),
          bookId,
        ],
      );
      if (readAsIs) await db.booksDao.setReadAsIs(bookId, true);
      return SharedPreferences.getInstance();
    }))!;
    addTearDown(() async {
      await db.close();
      await tmp.delete(recursive: true);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          librarySyncProvider.overrideWith((ref) async => null),
          // Another run goes, so what is to be translated waits in the queue.
          isTranslatingProvider.overrideWith((ref) => true),
          bookDetailsServiceProvider.overrideWithValue(
            BookDetailsService(db, fetcher: _NoDetails()),
          ),
          syosetuImporterFactoryProvider.overrideWithValue(
            () async => SyosetuImporter(
              workDir: tmp,
              sleep: (_) async {},
              fetch: (uri) async => switch ('$uri') {
                '$_base/' => SyosetuResponse(
                  200,
                  indexPage(
                    episodes: [for (var i = 1; i <= onSite; i++) (i, '第$i話')],
                  ),
                ),
                final page => SyosetuResponse(
                  200,
                  episodePage(
                    int.parse(Uri.parse(page).pathSegments[1]),
                    '題',
                    '続き',
                  ),
                ),
              },
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: ReaderView(bookId: bookId)),
        ),
      ),
    );
    await settle(tester);
    return ProviderScope.containerOf(tester.element(find.byType(ReaderView)));
  }

  Future<void> turn(WidgetTester tester) async {
    await tester.tapAt(const Offset(380, 320));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester, ProviderContainer container) async {
    container.read(translationQueueProvider.notifier).clear();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  List<List<int>?> queued(ProviderContainer container) => [
    for (final item in container.read(translationQueueProvider).items)
      item.chapterIndices,
  ];

  testWidgets('the page after the last chapter loads and translates the next', (
    tester,
  ) async {
    final container = await open(tester, listed: 3, has: 3);
    container.read(translationQueueProvider.notifier).pause();
    await turn(tester);
    expect(find.text('Chapter 2 is not loaded yet.'), findsOneWidget);
    expect(queued(container), isEmpty);

    await tester.tap(find.text('Load and translate'));
    await tester.pump();
    expect(find.text('Loading chapter 2…'), findsOneWidget);
    await settle(tester);
    expect(find.text('Chapter 2 is not translated.'), findsOneWidget);
    expect(find.text('Waiting in the translation queue'), findsOneWidget);
    expect(queued(container), [
      [1],
    ]);

    // Translated, it is there to read, and the one after it can be loaded.
    container.read(translationQueueProvider.notifier).clear();
    await tester.runAsync(
      () => db.customStatement(
        "UPDATE paragraphs SET translation = 'It goes on.' "
        "WHERE source LIKE '%続き%'",
      ),
    );
    db.notifyUpdates({const TableUpdate('paragraphs')});
    await settle(tester);
    expect(find.text('It goes on.'), findsOneWidget);
    await turn(tester);
    expect(find.text('Chapter 3 is not loaded yet.'), findsOneWidget);
    await close(tester, container);
  });

  testWidgets('with no more listed it looks for a new chapter', (tester) async {
    final container = await open(tester, listed: 1, has: 1);
    await turn(tester);
    expect(find.text('This was the last chapter loaded.'), findsOneWidget);
    await tester.tap(find.text('Look for the next one'));
    await settle(tester);
    expect(find.text('There is no new chapter yet.'), findsOneWidget);

    onSite = 2;
    await tester.tap(find.text('Look again'));
    await settle(tester);
    expect(find.text('Chapter 2 is not translated.'), findsOneWidget);
    await close(tester, container);
  });

  testWidgets('a book read as is opens the loaded chapter, not the page after '
      'it', (tester) async {
    final container = await open(tester, listed: 3, has: 3, readAsIs: true);
    await turn(tester);
    await tester.tap(find.text('Load'));
    await settle(tester);
    expect(find.text('続き'), findsOneWidget);
    expect(queued(container), isEmpty);
    await close(tester, container);
  });

  testWidgets('a finished novel ends with its last chapter', (tester) async {
    final container = await open(tester, listed: 1, has: 1, status: 'finished');
    await turn(tester);
    expect(find.text('Text 1.'), findsOneWidget);
    expect(find.byKey(const Key('reader-awaited')), findsNothing);
    await close(tester, container);
  });

  testWidgets('near the end of the last chapter a notice offers to load the '
      'next', (tester) async {
    final container = await open(tester, listed: 3, has: 3, lines: 60);
    container.read(translationQueueProvider.notifier).pause();
    const notice = 'The next chapter is not loaded yet.';
    var turns = 0;
    while (turns < 20 && find.text(notice).evaluate().isEmpty) {
      await turn(tester);
      turns++;
    }
    expect(turns, greaterThan(1));
    expect(find.byKey(const Key('reader-awaited')), findsNothing);
    await tester.tap(find.text('Load and translate'));
    await settle(tester);
    expect(queued(container), [
      [1],
    ]);
    await close(tester, container);
  });
}
