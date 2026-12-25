import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/chapter_status_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_title_dialog.dart';

import '../helpers/texts.dart';

Future<AppDatabase> titlesDatabase() async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book', title: '本');
  await db.seedChapter(
    'book',
    0,
    const [],
    title: '第1章',
    translatedTitle: 'Opening',
  );
  await db.seedChapter('book', 1, const [], title: '第2章');
  return db;
}

void main() {
  late ProviderContainer container;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> pump(
    WidgetTester tester,
    AppDatabase db,
    int chapterIndex,
  ) async {
    container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => editChapterTitle(
                  context,
                  bookId: 'book',
                  chapterIndex: chapterIndex,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<List<Chapter>> chapters(WidgetTester tester, AppDatabase db) async =>
      (await tester.runAsync(() => db.chaptersDao.getChaptersByBook('book')))!;

  testWidgets('a chapter row edits its title', (tester) async {
    final db = (await tester.runAsync(titlesDatabase))!;
    addTearDown(db.close);
    await pump(tester, db, 1);

    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('Edit chapter title'), findsOneWidget);
    expect(find.text('第2章'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('chapter-title-field')),
      ' The Second ',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect((await chapters(tester, db))[1].translatedTitle, 'The Second');
    expect(container.read(bookStructureRevisionProvider), 1);
  });

  testWidgets('an empty title shows the original again', (tester) async {
    final db = (await tester.runAsync(titlesDatabase))!;
    addTearDown(db.close);
    await pump(tester, db, 0);

    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('chapter-title-field')), '  ');
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect((await chapters(tester, db))[0].translatedTitle, '');
  });

  testWidgets('a chapter row shows its suggested title under the one it has, '
      'and a light bulb compares them', (tester) async {
    var opened = 0;
    Widget row(String? suggested) => MaterialApp(
      home: Scaffold(
        body: ChapterRowTile(
          item: ChapterListItem(
            listedChapter(
              1,
              translatedTitle: 'Alarm Clock',
              suggestedTitle: suggested,
              translated: 10,
            ),
          ),
          failedChapters: const {},
          selectedChapters: ValueNotifier({}),
          onSuggestedTitle: () => opened++,
        ),
      ),
    );
    await tester.pumpWidget(row('Awakening'));
    expect(find.text('Alarm Clock'), findsOneWidget);
    expect(find.text('Suggested: Awakening'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chapter-suggested-title')));
    expect(opened, 1);

    await tester.pumpWidget(row(null));
    expect(find.byKey(const Key('chapter-suggested-title')), findsNothing);
  });

  testWidgets('a chapter row has an edit button', (tester) async {
    var edits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterRowTile(
            item: ChapterListItem(listedChapter(1)),
            failedChapters: const {},
            selectedChapters: ValueNotifier({}),
            onEditTitle: () => edits++,
          ),
        ),
      ),
    );
    expect(find.byTooltip('Edit chapter title'), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit-chapter-title')));
    expect(edits, 1);
  });
}
