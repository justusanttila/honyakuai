import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection_widget.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_loader.dart';

/// A book with a metadata batch (no chapters), a batch of chapters 0 and 1
/// (translated) and a batch of chapter 2.
Future<AppDatabase> bookDatabase() async {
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
  final chapterIds = <int>[];
  for (final (index, title, translated) in [
    (0, '第1章', 'Opening'),
    (1, '第2章', ''),
    (2, '第3章', ''),
  ]) {
    chapterIds.add(
      await db.chaptersDao.insertChapter(
        ChaptersCompanion.insert(
          bookId: 'book',
          chapterIndex: index,
          title: title,
          translatedTitle: translated,
          htmlPrefix: '',
          htmlSuffix: '',
          sourceHref: 'ch$index.xhtml',
          imageRefs: '["a.png"]',
        ),
      ),
    );
  }
  Future<int> batch(int index, String type, String text, bool done) => db
      .into(db.batches)
      .insert(
        BatchesCompanion.insert(
          bookId: 'book',
          batchIndex: index,
          batchType: type,
          originalText: text,
          translatedText: done ? 'done' : '',
          isTranslated: Value(done),
        ),
      );
  await batch(0, 'metadata', 'meta', false);
  final first = await batch(1, 'content', 'あいうえお', true);
  final second = await batch(2, 'content', 'かきく', false);
  // Stored out of order, to check the list follows sequenceOrder.
  for (final (chapter, batchId, order) in [
    (chapterIds[1], first, 1),
    (chapterIds[0], first, 0),
    (chapterIds[2], second, 0),
  ]) {
    await db
        .into(db.chapterBatchJunction)
        .insert(
          ChapterBatchJunctionCompanion.insert(
            chapterId: chapter,
            batchId: batchId,
            sequenceOrder: order,
          ),
        );
  }
  return db;
}

/// A web novel of [count] chapters, one per batch.
Future<AppDatabase> longBookDatabase(int count) async {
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
  await db.transaction(() async {
    for (var i = 0; i < count; i++) {
      final chapter = await db.chaptersDao.insertChapter(
        ChaptersCompanion.insert(
          bookId: 'book',
          chapterIndex: i,
          title: '第${i + 1}話',
          translatedTitle: 'Episode ${i + 1}',
          htmlPrefix: '',
          htmlSuffix: '',
          sourceHref: 'ep$i',
          imageRefs: '[]',
        ),
      );
      final batch = await db
          .into(db.batches)
          .insert(
            BatchesCompanion.insert(
              bookId: 'book',
              batchIndex: i,
              batchType: 'content',
              originalText: '本文' * 2000,
              translatedText: '',
            ),
          );
      await db
          .into(db.chapterBatchJunction)
          .insert(
            ChapterBatchJunctionCompanion.insert(
              chapterId: chapter,
              batchId: batch,
              sequenceOrder: 0,
            ),
          );
    }
  });
  return db;
}

void main() {
  late AppDatabase db;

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
                BatchSelectionWidget(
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

  testWidgets('a long chapter list is paged, and can be selected from one chapter to another', (
    tester,
  ) async {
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
                BatchSelectionWidget(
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
    expect(find.text('Episode 1 – Episode 50'), findsNWidgets(2));
    expect(find.text('Episode 51', findRichText: true), findsNothing);

    await tester.tap(find.byTooltip('Next chapters').first);
    await tester.pump();
    expect(find.text('Page 2 of 3'), findsNWidgets(2));
    expect(find.textContaining('Episode 51', findRichText: true), findsWidgets);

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
  });

  group('database', () {
    setUp(() async => db = await bookDatabase());
    tearDown(() => db.close());

    setUp(() async => db = await bookDatabase());
    tearDown(() => db.close());

    test('the chapter list loads from one outline query', () async {
      final dao = db.chapterBatchJunctionDao;
      expect(await dao.bookHasChapters('book'), isTrue);
      expect(await dao.bookHasChapters('other'), isFalse);

      final batches = batchesFromOutline(await dao.getBatchOutline('book'));
      expect([for (final b in batches) b.id], [0, 1, 2]);
      expect(batches[0].batchType, 'metadata');
      expect(batches[0].chapters, isEmpty);
      expect(
        [for (final c in batches[1].chapters) c.id],
        ['chapter_0', 'chapter_1'],
      );
      // Translated title when there is one, else the original.
      expect(
        [for (final c in batches[1].chapters) c.title],
        ['Opening', '第2章'],
      );
      expect(batches[1].chapters.first.imageRefs, ['a.png']);
      expect(batches[1].approxContentLength, 5);
      expect(batches[2].pageIds, ['chapter_2']);
    });

    test(
      'translated chapters and batches are watched without the text',
      () async {
        final dao = db.chapterBatchJunctionDao;
        expect(await dao.watchTranslatedChapterIndices('book').first, {0, 1});
        expect(await dao.watchTranslatedBatchIndices('book').first, {1});
        expect(await dao.watchHasTranslatedContent('book').first, isTrue);

        await (db.update(db.batches)..where((b) => b.batchIndex.equals(1)))
            .write(const BatchesCompanion(isTranslated: Value(false)));
        expect(await dao.watchTranslatedChapterIndices('book').first, isEmpty);
        expect(await dao.watchHasTranslatedContent('book').first, isFalse);
      },
    );
  });
}
