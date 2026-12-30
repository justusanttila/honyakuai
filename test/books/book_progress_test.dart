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
    bool readAsIs = false,
    int read = 0,
    bool translated = true,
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
        await db.seedChapter('book', i, [
          ('文。', translated && i.isEven ? 'Text.' : null),
        ]);
      }
      await db.booksDao.saveDetails('book', totalChapters: total);
      await db.booksDao.setReadAsIs('book', readAsIs);
      await db.booksDao.setChaptersRead('book', read);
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

  testWidgets('the book page shows what is read of what is translated, and '
      'moves as the book is read', (tester) async {
    final db = await open(tester, total: 40, read: 1);
    expect(stat(tester, 'read'), '1 of 2');
    expect(bars(tester), [0.5]);
    expect(find.text('40 chapters in all'), findsOneWidget);
    expect(find.byKey(const Key('stat-translated')), findsNothing);
    expect(find.byKey(const Key('stat-loaded')), findsNothing);

    // The second chapter isn't translated, so it isn't one of those read.
    await tester.runAsync(() => db.booksDao.setChaptersRead('book', 2));
    await settle(tester);
    expect(stat(tester, 'read'), '1 of 2');
    await tester.runAsync(() => db.booksDao.setChaptersRead('book', 3));
    await settle(tester);
    expect(stat(tester, 'read'), '2 of 2');
    await close(tester);
  });

  testWidgets('a book read as is counts what is read of what is loaded', (
    tester,
  ) async {
    await open(tester, readAsIs: true, read: 2);
    expect(stat(tester, 'read'), '2 of 4');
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
      const label = '1 of 2 read · 40 chapters in all';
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
      expect(bars(tester), [0.5, 0.5]);
      await close(tester);
    });
  }

  testWidgets('the library says when nothing of a book is translated', (
    tester,
  ) async {
    await open(tester, translated: false, home: const LibraryScreen());
    expect(find.text('4 chapters, none translated yet'), findsOneWidget);
    expect(bars(tester), isEmpty);
    await close(tester);
  });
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
