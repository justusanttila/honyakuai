import 'package:drift/drift.dart' hide isNull, isNotNull, Column;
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

Future<AppDatabase> titlesDatabase() async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db
      .into(db.books)
      .insert(
        BooksCompanion.insert(
          id: 'book',
          title: '本',
          language: 'ja',
          createdAt: DateTime(2026),
          lastAccessedAt: DateTime(2026),
        ),
      );
  for (final (index, title, translated) in [
    (0, '第1章', 'Opening'),
    (1, '第2章', ''),
  ]) {
    await db.chaptersDao.insertChapter(
      ChaptersCompanion.insert(
        bookId: 'book',
        chapterIndex: index,
        title: title,
        translatedTitle: translated,
        htmlPrefix: '',
        htmlSuffix: '',
        sourceHref: 'ch$index.xhtml',
        imageRefs: '[]',
      ),
    );
  }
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
    List<int> indices,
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
                onPressed: () => editChapterTitles(
                  context,
                  bookId: 'book',
                  chapterIndices: indices,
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
    await pump(tester, db, [1]);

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
    await pump(tester, db, [0]);

    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('chapter-title-field')), '  ');
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect((await chapters(tester, db))[0].translatedTitle, '');
  });

  testWidgets('a batch of chapters lists them to pick one', (tester) async {
    final db = (await tester.runAsync(titlesDatabase))!;
    addTearDown(db.close);
    await pump(tester, db, [0, 1]);

    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('Chapter titles'), findsOneWidget);
    expect(find.text('Opening'), findsOneWidget);
    await tester.tap(find.text('Opening'));
    await settle(tester);
    await tester.enterText(
      find.byKey(const Key('chapter-title-field')),
      'Beginning',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    // The list shows the new title.
    expect(find.text('Chapter titles'), findsOneWidget);
    expect(find.text('Beginning'), findsOneWidget);
    expect((await chapters(tester, db))[0].translatedTitle, 'Beginning');
  });

  testWidgets('a chapter row has an edit button', (tester) async {
    var edits = 0;
    Widget row(ChapterSelectionDisplayItem item) => ChapterRowTile(
      item: item,
      translatedChapters: const {},
      translatedBatches: const {},
      failedBatches: const {},
      selectedChapters: ValueNotifier({}),
      selectedMetadata: ValueNotifier(false),
      onEditTitle: () => edits++,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              row(
                ChapterSelectionDisplayItem(
                  isBatchLevel: false,
                  label: 'Chapter',
                  chapterIndices: const [1],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byTooltip('Edit chapter title'), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit-chapter-title')));
    expect(edits, 1);
  });
}
