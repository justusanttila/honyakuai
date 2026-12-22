import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection_widget.dart';
import 'package:honyakuai/core/database/app_database.dart';

import '../helpers/texts.dart';

/// A web novel of [count] chapters.
Future<AppDatabase> longBookDatabase(int count) async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book', title: '本');
  await db.transaction(() async {
    for (var i = 0; i < count; i++) {
      await db.seedChapter('book', i, [
        ('本文' * 2000, null),
      ], translatedTitle: 'Episode ${i + 1}');
    }
  });
  return db;
}

void main() {
  testWidgets('a long book builds only the chapter rows on screen', (
    tester,
  ) async {
    final longDb = (await tester.runAsync(() => longBookDatabase(1000)))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(longDb)],
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                ChapterSelectionWidget(
                  epubPath: '/nowhere/book.html',
                  bookId: 'book',
                  selectedChapters: ValueNotifier({}),
                  selectedMetadata: ValueNotifier(false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.textContaining('Episode 1', findRichText: true), findsWidgets);
    final built = find.byType(ChapterRowTile).evaluate().length;
    expect(built, greaterThan(0));
    expect(built, lessThan(100));

    // Drift's stream queries clean up on timers: let them run, then close.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(longDb.close);
  });

  testWidgets(
    'a long chapter list is paged, and can be selected from one chapter to another',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final longDb = (await tester.runAsync(() => longBookDatabase(120)))!;
      final selected = ValueNotifier<Set<int>>({});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(longDb)],
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  ChapterSelectionWidget(
                    epubPath: '/nowhere/book.html',
                    bookId: 'book',
                    selectedChapters: selected,
                    selectedMetadata: ValueNotifier(false),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(find.text('Page 1 of 3'), findsNWidgets(2));
      // The book details take the first of the 50 rows.
      expect(find.text('Episode 1 – Episode 49'), findsNWidgets(2));
      expect(find.text('Episode 50', findRichText: true), findsNothing);

      await tester.tap(find.byTooltip('Next chapters').first);
      await tester.pump();
      expect(find.text('Page 2 of 3'), findsNWidgets(2));
      expect(
        find.textContaining('Episode 51', findRichText: true),
        findsWidgets,
      );

      // Rows show their chapter numbers.
      expect(find.text('51'), findsOneWidget);

      await tester.tap(find.byKey(const Key('select-range')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('select-range-from')), '110');
      await tester.pump();
      expect(find.text('From: Episode 110\nTo: Episode 120'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Select'));
      await tester.pumpAndSettle();
      expect(selected.value, {for (var i = 109; i < 120; i++) i});
      expect(find.text('Page 3 of 3'), findsNWidgets(2));

      // From one chapter to another.
      await tester.tap(find.byKey(const Key('select-range')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('select-range-from')), '20');
      await tester.enterText(find.byKey(const Key('select-range-to')), '10');
      await tester.pump();
      expect(find.text('“To” comes before “From”.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('select-range-to')), '30');
      await tester.pump();
      expect(find.text('From: Episode 20\nTo: Episode 30'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Select'));
      await tester.pumpAndSettle();
      expect(selected.value, {for (var i = 19; i < 30; i++) i});
      expect(find.text('Page 1 of 3'), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(longDb.close);
    },
  );

  test('how much of each chapter is translated is watched', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await db.seedBook('book', title: '本');
    await db.seedChapter(
      'book',
      0,
      [('一。', 'One.'), ('二。', 'Two.'), ('続き。', '')],
      translatedTitle: 'Opening',
      joined: {3},
    );
    await db.seedChapter('book', 1, [('三。', 'Three.'), ('四。', null)]);
    await db.seedChapter('book', 2, [('五。', null)]);
    final dao = db.paragraphsDao;
    expect(await dao.bookHasChapters('book'), isTrue);
    expect(await dao.bookHasChapters('other'), isFalse);

    final chapters = await dao.countsOf('book');
    expect(chapters.map((c) => c.shownTitle), ['Opening', '第2話', '第3話']);
    expect(chapters.map((c) => c.paragraphs), [2, 2, 1]);
    expect(chapters.map((c) => c.isTranslated), [true, false, false]);
    expect(chapters.map((c) => c.isPartlyTranslated), [false, true, false]);

    // The list hears of a chapter getting done while it is on screen.
    final done = expectLater(
      dao.watchTranslatedChapterIndices('book'),
      emitsThrough({0, 1}),
    );
    final last = (await dao.rowsOf(chapters[1].chapterId)).last;
    await dao.saveTranslations({last.id: 'Four.'});
    await done;
    expect(await dao.watchHasTranslation('book').first, isTrue);
  });
}
