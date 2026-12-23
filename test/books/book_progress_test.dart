import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// The bars on the book page: read, translated and loaded, each out of the
/// one after it.
void main() {
  Future<AppDatabase> open(
    WidgetTester tester, {
    int? total,
    bool readAsIs = false,
    int read = 0,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      await db.seedBook('book');
      // Four chapters, the first and the third translated.
      for (var i = 0; i < 4; i++) {
        await db.seedChapter('book', i, [('文。', i.isEven ? 'Text.' : null)]);
      }
      await db.booksDao.saveDetails('book', totalChapters: total);
      await db.booksDao.setReadAsIs('book', readAsIs);
      await db.booksDao.raiseChaptersRead('book', read);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: BookScreen(bookId: 'book')),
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

  testWidgets('each bar is out of the one after it, and moves as the book '
      'is read', (tester) async {
    final db = await open(tester, total: 40, read: 1);
    expect(stat(tester, 'read'), '1 of 2');
    expect(stat(tester, 'translated'), '2 of 4');
    expect(stat(tester, 'loaded'), '4 of 40');
    expect(bars(tester), [0.5, 0.5, 0.1]);

    // The second chapter isn't translated, so it isn't one of those read.
    await tester.runAsync(() => db.booksDao.raiseChaptersRead('book', 2));
    await settle(tester);
    expect(stat(tester, 'read'), '1 of 2');
    await tester.runAsync(() => db.booksDao.raiseChaptersRead('book', 3));
    await settle(tester);
    expect(stat(tester, 'read'), '2 of 2');
    await close(tester);
  });

  testWidgets('a book file has no total to load from', (tester) async {
    await open(tester);
    expect(stat(tester, 'read'), '0 of 2');
    expect(stat(tester, 'loaded'), '4');
    expect(bars(tester), [0, 0.5, 1]);
    await close(tester);
  });

  testWidgets('a book read as is counts what is read of what is loaded', (
    tester,
  ) async {
    await open(tester, readAsIs: true, read: 2);
    expect(stat(tester, 'read'), '2 of 4');
    expect(find.byKey(const Key('stat-translated')), findsNothing);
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
