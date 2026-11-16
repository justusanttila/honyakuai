import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/platform/volume_keys.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/reader/presentation/reader_settings_sheet.dart';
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
    // The full view opens without its bars; a tap in the middle shows them.
    expect(
      find.descendant(
        of: full,
        matching: find.textContaining('Chapter 1 of 2 · page'),
      ),
      findsNothing,
    );
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(status(), contains('page 1 of'));

    for (var page = 2; page <= 4; page++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
      expect(status(), contains('page $page of'));
    }

    // A flag or an edit changes the book under both readers.
    await tester.runAsync(() async {
      db.notifyUpdates({TableUpdate.onTable(db.batches)});
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(status(), contains('page 4 of'));

    await unmount(tester);
  });

  testWidgets('the full view bars float over the page without moving it', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    ReaderView.openFullscreen(tester.element(find.byType(ReaderView)), 'book');
    await tester.pumpAndSettle();
    final full = find.byWidgetPredicate((w) => w is ReaderView && w.fullscreen);
    final pageView = find.descendant(of: full, matching: find.byType(PageView));
    final close = find.descendant(of: full, matching: find.byTooltip('Close'));
    final statusText = find.descendant(
      of: full,
      matching: find.textContaining('Chapter 1 of 2 · page'),
    );

    expect(close, findsNothing);
    final size = tester.getSize(pageView);
    expect(size, const Size(400, 640));

    // Side taps turn pages with the bars hidden.
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    String firstLine() => tester
        .widgetList<RichText>(
          find.descendant(of: pageView, matching: find.byType(RichText)),
        )
        .map((t) => t.text.toPlainText())
        .firstWhere((t) => t.contains('Paragraph'));
    final before = firstLine();

    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(close, findsOneWidget);
    expect(tester.widget<Text>(statusText).data, contains('page 3 of'));
    expect(tester.getSize(pageView), size);
    expect(firstLine(), before);

    // Turning with the bars up keeps them up and keeps counting.
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(statusText).data, contains('page 4 of'));

    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(statusText, findsNothing);
    expect(tester.getSize(pageView), size);

    await unmount(tester);
  });

  testWidgets('the full view slider jumps through the chapter and saves '
      'the place once let go', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);
    ReaderView.openFullscreen(tester.element(find.byType(ReaderView)), 'book');
    await tester.pumpAndSettle();
    final full = find.byWidgetPredicate((w) => w is ReaderView && w.fullscreen);
    final slider = find.descendant(of: full, matching: find.byType(Slider));
    final statusText = find.descendant(
      of: full,
      matching: find.textContaining('Chapter 1 of 2 · page'),
    );
    expect(slider, findsNothing);
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(slider, findsOneWidget);
    final count = tester.widget<Slider>(slider).max.round() + 1;
    expect(count, greaterThan(3));
    final opened = prefs.getString('reader_position_book');

    // Drag to the end: pages follow the thumb, the place is saved on release.
    final rect = tester.getRect(slider);
    final gesture = await tester.startGesture(
      rect.centerLeft + const Offset(24, 0),
    );
    await tester.pump();
    await gesture.moveTo(rect.center);
    await tester.pump();
    expect(prefs.getString('reader_position_book'), opened);
    expect(tester.widget<Text>(statusText).data, isNot(contains('page 1 of')));
    await gesture.moveTo(rect.centerRight - const Offset(24, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(statusText).data,
      contains('page $count of $count'),
    );
    expect(find.textContaining('Paragraph 24 of'), findsOneWidget);
    final saved = prefs.getString('reader_position_book');
    expect(saved, isNot(opened));

    // The bars stay up; the next chapter button opens the next chapter.
    await tester.tap(
      find.descendant(of: full, matching: find.byTooltip('Next chapter')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: full,
        matching: find.textContaining('Chapter 2 of 2'),
      ),
      findsOneWidget,
    );
    expect(prefs.getString('reader_position_book'), isNot(saved));

    await unmount(tester);
  });

  testWidgets('the black theme makes the page pure black', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);
    // A narrow phone, so the theme buttons must still fit.
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Text and page settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Black'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final background = tester.widget<ColoredBox>(
      find
          .descendant(
            of: find.byType(ReaderView),
            matching: find.byType(ColoredBox),
          )
          .first,
    );
    expect(background.color, const Color(0xFF000000));
    expect(prefs.getString('reader_settings'), contains('black'));

    await unmount(tester);
  });

  Future<void> mountWith(
    WidgetTester tester,
    AppDatabase db,
    SharedPreferences prefs, {
    bool touchBatches = false,
  }) async {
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
      await tester.runAsync(() async {
        if (touchBatches) {
          db.notifyUpdates({TableUpdate.onTable(db.batches)});
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('reopening the reader lands on the page it was on', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);

    // As after a restart: a new scope with the same saved preferences,
    // and the book's batches change while the reader opens.
    await mountWith(tester, db, prefs, touchBatches: true);
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('an edit keeps the reader on its page', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);

    await tester.runAsync(() async {
      final batch = (await db.batchesDao.getBatchByBookAndIndex('book', 1))!;
      final lines = [
        for (var i = 1; i <= 24; i++)
          i == 24
              ? 'Paragraph 24 was edited.'
              : 'Paragraph $i of the opening, which goes on for a while to fill the page.',
      ];
      final source = [for (var i = 0; i < 24; i++) '文$i。'].join('\n');
      await db.batchesDao.saveReviewedTranslation(
        batch.id,
        translatedText: lines.join('\n'),
        sourceMarkdown: BatchDocument.encodePages([source]),
        translatedMarkdown: BatchDocument.encodePages([lines.join('\n')]),
        reviewStatus: ReviewStatus.clean,
        issues: '[]',
        isTranslated: true,
        chapterTitles: jsonEncode(['Opening']),
      );
    });
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a chapter title can be edited from the contents', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    final second = find.ancestor(
      of: find.text('Second'),
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(
        of: second,
        matching: find.byTooltip('Edit chapter title'),
      ),
    );
    await settle();
    expect(find.text('第2章'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('chapter-title-field')),
      '  The Second Chapter ',
    );
    await tester.tap(find.text('Save'));
    await settle();

    expect(find.text('The Second Chapter'), findsOneWidget);
    expect(find.text('Second'), findsNothing);
    final chapters = await tester.runAsync(
      () => db.chaptersDao.getChaptersByBook('book'),
    );
    expect(chapters![1].translatedTitle, 'The Second Chapter');
    await unmount(tester);
  });

  testWidgets('opening the reader does not move the saved place', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    tester.view.physicalSize = const Size(400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chapters = await tester.runAsync(
      () => db.chaptersDao.getChaptersByBook('book'),
    );
    // Mid-page: the start of the page holding it is somewhere before.
    final saved = jsonEncode({
      'chapter': 'c${chapters![0].id}',
      'block': 14,
      'offset': 30,
    });
    SharedPreferences.setMockInitialValues({'reader_position_book': saved});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await mountWith(tester, db, prefs);
    expect(find.textContaining('Paragraph 14 of'), findsOneWidget);
    // Saving the page start instead would move a reader with other page
    // breaks (the full view, another window size) back a page each time.
    expect(prefs.getString('reader_position_book'), saved);
    await unmount(tester);
  });

  testWidgets('the volume buttons turn pages while the full view is on top', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);
    final messenger = tester.binding.defaultBinaryMessenger;
    final held = <bool>[];
    messenger.setMockMethodCallHandler(VolumeKeys.channel, (call) async {
      if (call.method == 'setEnabled') held.add(call.arguments as bool);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(VolumeKeys.channel, null),
    );
    Future<void> press(int direction) async {
      await messenger.handlePlatformMessage(
        VolumeKeys.channel.name,
        VolumeKeys.channel.codec.encodeMethodCall(
          MethodCall('press', direction),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    // The tab reader leaves the buttons alone.
    expect(held, isEmpty);
    ReaderView.openFullscreen(tester.element(find.byType(ReaderView)), 'book');
    await tester.pumpAndSettle();
    expect(held, [true]);
    final full = find.byWidgetPredicate((w) => w is ReaderView && w.fullscreen);
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    String status() => tester
        .widget<Text>(
          find.descendant(
            of: full,
            matching: find.textContaining('Chapter 1 of 2 · page'),
          ),
        )
        .data!;
    expect(status(), contains('page 1 of'));

    // Volume down goes forward, volume up back.
    await press(1);
    await press(1);
    expect(status(), contains('page 3 of'));
    await press(-1);
    expect(status(), contains('page 2 of'));

    // The settings sheet over the reader gives the buttons back; swapping
    // the direction there takes effect once it closes.
    await tester.tap(
      find.descendant(
        of: full,
        matching: find.byTooltip('Text and page settings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(held.last, false);
    final swap = find.text('Volume up turns forward');
    await tester.scrollUntilVisible(
      swap,
      100,
      scrollable: find
          .descendant(
            of: find.byType(ReaderSettingsSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(swap);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(ReaderSettingsSheet))).pop();
    await tester.pumpAndSettle();
    expect(held.last, true);
    await press(-1);
    expect(status(), contains('page 3 of'));
    final settings =
        jsonDecode(prefs.getString('reader_settings')!) as Map<String, dynamic>;
    expect(settings['volumeKeysSwapped'], true);

    // Leaving the full view gives them back.
    Navigator.of(tester.element(full)).pop();
    await tester.pumpAndSettle();
    expect(held.last, false);
    await unmount(tester);
  });
}
