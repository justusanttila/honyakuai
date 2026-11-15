import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A book of two chapters, the first long enough for several pages.
Future<AppDatabase> readerDatabase() async {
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
  final chapters = [
    (
      'Opening',
      [
        for (var i = 1; i <= 24; i++)
          'Paragraph $i of the opening, which goes on for a while to fill the page.',
      ],
    ),
    ('Second', ['The second chapter begins.']),
  ];
  for (var c = 0; c < chapters.length; c++) {
    final (title, lines) = chapters[c];
    final chapterId = await db.chaptersDao.insertChapter(
      ChaptersCompanion.insert(
        bookId: 'book',
        chapterIndex: c,
        title: '第${c + 1}章',
        translatedTitle: title,
        htmlPrefix: '',
        htmlSuffix: '',
        sourceHref: 'ch$c.xhtml',
        imageRefs: jsonEncode([]),
      ),
    );
    final source = [for (var i = 0; i < lines.length; i++) '文$i。'].join('\n');
    final batchId = await db.batchesDao.insertBatch(
      BatchesCompanion.insert(
        bookId: 'book',
        batchIndex: c + 1,
        batchType: 'content',
        originalText: '<p>$source</p>',
        translatedText: '',
      ),
    );
    await db.chapterBatchJunctionDao.insertJunction(
      ChapterBatchJunctionCompanion.insert(
        chapterId: chapterId,
        batchId: batchId,
        sequenceOrder: 0,
      ),
    );
    await db.batchesDao.saveReviewedTranslation(
      batchId,
      translatedText: lines.join('\n'),
      sourceMarkdown: BatchDocument.encodePages([source]),
      translatedMarkdown: BatchDocument.encodePages([lines.join('\n')]),
      reviewStatus: ReviewStatus.clean,
      issues: '[]',
      isTranslated: true,
      chapterTitles: jsonEncode([title]),
    );
  }
  return db;
}

void main() {
  Future<SharedPreferences> pump(WidgetTester tester, AppDatabase db) async {
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReaderView(bookId: 'book')),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    return prefs;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('shows the book a page at a time and remembers the place', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);

    expect(find.text('Opening'), findsWidgets);
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);
    expect(find.textContaining('Paragraph 24 of'), findsNothing);
    final status = find.textContaining('Chapter 1 of 2 · page 1 of');
    expect(status, findsOneWidget);

    // Tapping the right edge turns the page.
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(find.textContaining('page 2 of'), findsOneWidget);
    expect(find.textContaining('Paragraph 1 of'), findsNothing);
    final saved = jsonDecode(prefs.getString('reader_position_book')!) as Map;
    expect(saved['chapter'], startsWith('c'));
    expect(saved['block'], greaterThan(1));

    // The arrow key goes back.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.textContaining('page 1 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('paging past the end of a chapter opens the next', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);

    for (
      var i = 0;
      i < 20 && find.textContaining('Chapter 2 of 2').evaluate().isEmpty;
      i++
    ) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Chapter 2 of 2 · page 1 of 1'), findsOneWidget);
    expect(find.text('The second chapter begins.'), findsOneWidget);

    // And back again lands on the last page of the first.
    await tester.tapAt(const Offset(20, 320));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);
    // The last page of the chapter.
    expect(find.textContaining(RegExp(r'page (\d+) of \1$')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('opens at the saved place', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chapters = await tester.runAsync(
      () => db.chaptersDao.getChaptersByBook('book'),
    );
    SharedPreferences.setMockInitialValues({
      'reader_position_book': jsonEncode({
        'chapter': 'c${chapters![1].id}',
        'block': 1,
        'offset': 0,
      }),
    });
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReaderView(bookId: 'book')),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('The second chapter begins.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('turning pages in the full view keeps the place while the tab '
      'reader is open behind it', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        // The tab reader is shorter than the full view, so its pages
        // break in other places.
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('Tabs')),
            body: const Padding(
              padding: EdgeInsets.only(bottom: 90),
              child: ReaderView(bookId: 'book'),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(ReaderView));
    ReaderView.openFullscreen(context, 'book');
    await tester.pumpAndSettle();
    final full = find.byWidgetPredicate((w) => w is ReaderView && w.fullscreen);
    String status() => tester
        .widgetList<Text>(
          find.descendant(
            of: full,
            matching: find.textContaining('Chapter 1 of 2 · page'),
          ),
        )
        .single
        .data!;
    expect(status(), contains('page 1 of'));

    for (var page = 2; page <= 4; page++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
      expect(status(), contains('page $page of'));
    }

    await unmount(tester);
  });
}
