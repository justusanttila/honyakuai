import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// How far a book has come: what is read, on its page and in the library,
/// and what is translated and loaded, on its Translate tab.
void main() {
  Future<AppDatabase> open(
    WidgetTester tester, {
    int? total,
    int? read,
    int? firstNumber,
    bool covers = false,
    Widget home = const BookScreen(bookId: 'book'),
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'library_covers': covers});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      final series = await db.projectsDao.createProject('Series');
      await db.seedBook('book', projectId: series);
      // Four chapters, the first and the third translated.
      for (var i = 0; i < 4; i++) {
        await db.seedChapter('book', i, [('文。', i.isEven ? 'Text.' : null)]);
      }
      await db.booksDao.saveDetails('book', totalChapters: total);
      if (firstNumber != null) {
        await db
            .update(db.books)
            .write(const BooksCompanion(inputStyle: Value('syosetu_html')));
        await (db.update(db.chapters)..where((c) => c.chapterIndex.equals(0)))
            .write(ChaptersCompanion(siteNumber: Value(firstNumber)));
      }
      if (read != null) await db.booksDao.setChaptersRead('book', read);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          currentBookIdProvider.overrideWith((ref) => 'book'),
          epubPathProvider.overrideWith((ref) => 'book.epub'),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await settle(tester);
    return db;
  }

  String stat(WidgetTester tester, String name) => tester
      .widget<Text>(find.byKey(Key('stat-$name')))
      .textSpan!
      .toPlainText();

  List<double?> bars(WidgetTester tester) => [
    for (final bar in tester.widgetList<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    ))
      bar.value,
  ];

  testWidgets('the book page shows what is read of the whole novel, and '
      'moves as the book is read', (tester) async {
    final db = await open(tester, total: 40, read: 1);
    expect(stat(tester, 'read'), '1 of 40');
    expect(bars(tester), [1 / 40]);
    expect(find.byKey(const Key('stat-translated')), findsNothing);
    expect(find.byKey(const Key('stat-loaded')), findsNothing);

    // The second chapter counts too, though it isn't translated.
    await tester.runAsync(() => db.booksDao.setChaptersRead('book', 2));
    await settle(tester);
    expect(stat(tester, 'read'), '2 of 40');
    await close(tester);
  });

  testWidgets('a book file is read out of the chapters it has', (tester) async {
    await open(tester, read: 4);
    expect(stat(tester, 'read'), '4 of 4');
    expect(bars(tester), [1]);
    await close(tester);
  });

  testWidgets('a novel imported from a later chapter counts the ones before', (
    tester,
  ) async {
    final db = await open(tester, total: 300, firstNumber: 101);
    expect(stat(tester, 'read'), '0 of 300');
    await tester.runAsync(() => db.booksDao.setChaptersRead('book', 2));
    await settle(tester);
    expect(stat(tester, 'read'), '102 of 300');
    await close(tester);
  });

  testWidgets('the Translate tab shows what is translated and loaded', (
    tester,
  ) async {
    await open(tester, total: 40, read: 1, home: const TranslationScreen());
    expect(stat(tester, 'translated'), '2 of 4');
    expect(stat(tester, 'loaded'), '4 of 40');
    expect(bars(tester), [0.5, 0.1]);
    expect(find.byKey(const Key('stat-read')), findsNothing);
    await close(tester);
  });

  testWidgets('a book file has no total to load from', (tester) async {
    await open(tester, home: const TranslationScreen());
    expect(stat(tester, 'translated'), '2 of 4');
    expect(stat(tester, 'loaded'), '4');
    expect(bars(tester), [0.5, 1]);
    await close(tester);
  });

  for (final covers in [false, true]) {
    testWidgets('the library shows how much of a book is read, '
        '${covers ? 'as covers' : 'in rows'}', (tester) async {
      await open(
        tester,
        total: 40,
        read: 1,
        covers: covers,
        home: const LibraryScreen(),
      );
      final card = find.byKey(const Key('library-last-read'));
      final book = find.byKey(const ValueKey('library-book-book'));
      const label = '1 of 40 read';
      expect(
        find.descendant(of: card, matching: find.text(label)),
        findsOneWidget,
      );
      // A cover has room for the bar only.
      expect(
        find.descendant(of: book, matching: find.text(label)),
        covers ? findsNothing : findsOneWidget,
      );
      expect(find.textContaining('translated'), findsNothing);
      expect(bars(tester), [1 / 40, 1 / 40]);
      await close(tester);
    });
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}
