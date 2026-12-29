import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/platform/volume_keys.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/reader/data/reader_images.dart';
import 'package:honyakuai/features/account/account_providers.dart';
import 'package:honyakuai/features/reader/presentation/next_chapter.dart';
import 'package:honyakuai/features/reader/presentation/page_turn.dart';
import 'package:honyakuai/features/reader/presentation/reader_providers.dart';
import 'package:honyakuai/features/reader/presentation/reader_settings.dart';
import 'package:honyakuai/features/reader/presentation/reader_settings_sheet.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:honyakuai/features/reader/presentation/selection_panel.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

/// A book of two chapters, the first long enough for several pages.
Future<AppDatabase> readerDatabase({
  bool picture = false,
  int longer = 0,
}) async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book', title: '本');
  final chapters = [
    (
      'Opening',
      [
        for (var i = 1; i <= 24; i++)
          'Paragraph $i of the opening, which goes on for a while'
              '${' and a while more' * longer} to fill the page.',
      ],
    ),
    ('Second', ['The second chapter begins.']),
  ];
  for (var c = 0; c < chapters.length; c++) {
    final (title, plain) = chapters[c];
    final lines = [
      ...plain.take(2),
      if (picture && c == 0) '{{IMG:0}}',
      ...plain.skip(2),
    ];
    await db.seedChapter(
      'book',
      c,
      [for (final (i, line) in lines.indexed) ('文$i。', line)],
      title: '第${c + 1}章',
      translatedTitle: title,
      imageRefs: jsonEncode([
        if (picture && c == 0) 'https://pictures.example/never/',
      ]),
    );
  }
  return db;
}

/// A tap in the middle of the page shows the reader's bars.
Future<void> showBars(WidgetTester tester) async {
  await tester.tapAt(const Offset(200, 320));
  await tester.pumpAndSettle();
}

void main() {
  /// Opens the reader; with [bars] a tap in the middle shows its bars.
  Future<SharedPreferences> pump(
    WidgetTester tester,
    AppDatabase db, {
    bool bars = true,
    bool settle = true,
    bool screen = false,
    List<Override> extra = const [],
    Size size = const Size(400, 640),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          ...extra,
        ],
        child: MaterialApp(
          home: screen
              ? ReaderView.screen('book')
              : const Scaffold(body: ReaderView(bookId: 'book')),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    if (!settle) return prefs;
    await tester.pumpAndSettle();
    if (bars) await showBars(tester);
    return prefs;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  testWidgets('on a phone the chapter title has a line of its own under the '
      'buttons, in a wide window it is between them', (tester) async {
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await pump(tester, db);
    final title = find.byKey(const Key('reader-title-contents'));
    final close = find.byTooltip('Close');
    expect(
      tester.getTopLeft(title).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(close).dy),
    );

    tester.view.physicalSize = const Size(900, 640);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title).dy, tester.getCenter(close).dy);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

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

  group('a suggested title', () {
    Future<AppDatabase> suggested(WidgetTester tester) async =>
        (await tester.runAsync(() async {
          final db = await readerDatabase();
          final chapter = await db.chaptersDao.getChapterByBookAndIndex(
            'book',
            0,
          );
          await db.chaptersDao.suggestTitle(chapter!.id, 'Awakening');
          return db;
        }))!;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<Chapter> stored(WidgetTester tester, AppDatabase db) async =>
        (await tester.runAsync(
          () => db.chaptersDao.getChapterByBookAndIndex('book', 0),
        ))!;

    final button = find.byKey(const Key('reader-suggested-title'));

    testWidgets('is offered under the title, beside the old one, and moves '
        'no text', (tester) async {
      final db = await suggested(tester);
      addTearDown(db.close);
      await pump(tester, db, bars: false);
      final first = find.textContaining('Paragraph 1 of');
      final place = tester.getTopLeft(first);

      await tester.tap(button);
      await settle(tester);
      expect(find.text('Now: Opening', findRichText: true), findsOneWidget);
      expect(
        find.text('Suggested: Awakening', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Original: 第1章', findRichText: true), findsOneWidget);

      await tester.tap(find.byKey(const Key('suggested-title-use')));
      await settle(tester);
      expect(button, findsNothing);
      expect(find.text('Awakening', findRichText: true), findsWidgets);
      expect(tester.getTopLeft(first), place);
      final chapter = await stored(tester, db);
      expect(chapter.translatedTitle, 'Awakening');
      expect(chapter.suggestedTitle, isNull);
      await unmount(tester);
    });

    testWidgets('can be turned down', (tester) async {
      final db = await suggested(tester);
      addTearDown(db.close);
      await pump(tester, db, bars: false);
      await tester.tap(button);
      await settle(tester);
      await tester.tap(find.byKey(const Key('suggested-title-keep')));
      await settle(tester);
      expect(button, findsNothing);
      final chapter = await stored(tester, db);
      expect(chapter.translatedTitle, 'Opening');
      expect(chapter.suggestedTitle, isNull);
      await unmount(tester);
    });

    testWidgets('is written out in Contents', (tester) async {
      final db = await suggested(tester);
      addTearDown(db.close);
      await pump(tester, db);
      await tester.tap(find.byKey(const Key('reader-title-contents')));
      await settle(tester);
      expect(find.textContaining('Suggested: Awakening'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reader-suggested-title-0')));
      await settle(tester);
      expect(find.text('Now: Opening', findRichText: true), findsOneWidget);
      await unmount(tester);
    });
  });

  testWidgets('a wide window shows two pages side by side and turns both', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false, size: const Size(1400, 800));

    expect(find.byKey(const Key('reader-fold')), findsOneWidget);
    // A tap in the middle third shows the bars, even on the right page.
    await tester.tapAt(const Offset(900, 400));
    await tester.pumpAndSettle();
    final first = RegExp(r'Chapter 1 of 2 · pages 1–2 of (\d+)');
    expect(find.textContaining(first), findsOneWidget);
    final pageCount = int.parse(
      first
          .firstMatch(
            tester.widgetList<Text>(find.textContaining(first)).single.data!,
          )!
          .group(1)!,
    );
    expect(pageCount, greaterThan(2));
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);

    // The arrow at the right side turns to the next two pages.
    await tester.tap(find.byKey(const Key('reader-next-arrow')));
    await tester.pumpAndSettle();
    expect(find.textContaining('pages 3–'), findsOneWidget);
    expect(find.textContaining('Paragraph 1 of'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.textContaining('pages 1–2 of'), findsOneWidget);
    await unmount(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('two pages side by side are drawn as wide as they were measured, '
      'so no line runs under the bottom', (tester) async {
    final db = await tester.runAsync(() => readerDatabase(longer: 6));
    addTearDown(db!.close);
    await pump(tester, db, bars: false, size: const Size(1333, 800));

    // Half a pixel decides where a line breaks only when a line fills the
    // page exactly. The test font's letters are as wide as the font size,
    // so these are the windows whose halves hold a whole number of them.
    const settings = ReaderSettings();
    for (var letters = 26; letters <= 36; letters++) {
      final half = letters * settings.fontSize + 2 * settings.margin;
      // Without the line between the pages, and with it.
      for (final width in [half * 2, half * 2 + 1]) {
        tester.view.physicalSize = Size(width, 800);
        await tester.pumpAndSettle();
        final fold = find.byKey(const Key('reader-fold'));
        final bottom = tester.getRect(fold).bottom;
        final texts = find.textContaining('of the opening', findRichText: true);
        expect(texts, findsWidgets);
        for (final text in texts.evaluate()) {
          final box = text.renderObject! as RenderBox;
          expect(
            box.localToGlobal(Offset(0, box.size.height)).dy,
            lessThanOrEqualTo(bottom),
            reason: 'window $width wide',
          );
        }
      }
    }
    expect(tester.takeException(), isNull);
    await unmount(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a phone has no page arrows', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    expect(find.byKey(const Key('reader-next-arrow')), findsNothing);
    expect(find.byKey(const Key('reader-fold')), findsNothing);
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

  testWidgets('the bars float over the page without moving it', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    final full = find.byType(ReaderView);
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

  testWidgets('the slider jumps through the chapter and saves '
      'the place once let go', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db, bars: false);
    final full = find.byType(ReaderView);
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

  testWidgets('the slider follows a page turn at once', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    final full = find.byType(ReaderView);
    final slider = find.descendant(of: full, matching: find.byType(Slider));
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 0);
    // A discrete slider animates one step over seconds; it must not be one.
    expect(tester.widget<Slider>(slider).divisions, isNull);

    // Mid-turn, past the middle: the slider and count are already on page 2.
    await tester.tapAt(const Offset(380, 320));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.widget<Slider>(slider).value, 1);
    expect(
      find.descendant(of: full, matching: find.textContaining('· page 2 of')),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(slider).value, 1);

    await unmount(tester);
  });

  test('the bars are shaded off the page in every theme', () {
    for (final colors in [
      ReaderColors.light,
      ReaderColors.sepia,
      ReaderColors.dark,
      ReaderColors.black,
    ]) {
      final page = colors.background.computeLuminance();
      final bar = colors.bar.computeLuminance();
      // Contrast ratio: slight, but plain to see.
      final ratio = (math.max(page, bar) + 0.05) / (math.min(page, bar) + 0.05);
      expect(ratio, greaterThan(1.1), reason: '${colors.background}');
      expect(ratio, lessThan(1.6), reason: '${colors.background}');
    }
  });

  testWidgets('the bars reach behind the status and navigation bars', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
    await tester.pumpAndSettle();
    final full = find.byType(ReaderView);
    final pageView = find.descendant(of: full, matching: find.byType(PageView));
    // The page itself stays clear of them.
    expect(tester.getRect(pageView), const Rect.fromLTWH(0, 24, 400, 600));

    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    final bars = find.descendant(
      of: full,
      matching: find.byWidgetPredicate(
        (w) => w is Material && w.color == ReaderColors.light.bar,
      ),
    );
    expect(bars, findsNWidgets(2));
    expect(tester.getRect(bars.first).top, 0);
    expect(tester.getRect(bars.last).bottom, 640);
    final close = find.descendant(of: full, matching: find.byTooltip('Close'));
    expect(tester.getRect(close).top, greaterThanOrEqualTo(24));
    expect(tester.getRect(pageView), const Rect.fromLTWH(0, 24, 400, 600));

    await unmount(tester);
  });

  testWidgets('a swipe from where the back gesture starts does not turn '
      'the page', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    tester.view.systemGestureInsets = const FakeViewPadding(
      left: 30,
      right: 30,
    );
    // A phone's touch slop, smaller than the text selection's, so a swipe
    // turns the page as on a device.
    tester.view.gestureSettings = const ui.GestureSettings(
      physicalTouchSlop: 8,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);

    // A finger moving left a little at a time, as on a device.
    Future<void> swipeFrom(double x) async {
      final gesture = await tester.startGesture(Offset(x, 320));
      for (var i = 0; i < 50; i++) {
        await gesture.moveBy(const Offset(-5, 0));
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // From the right edge, as Android's back gesture is made.
    await swipeFrom(395);
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);

    // The same swipe inside the page turns it.
    await swipeFrom(340);
    expect(find.textContaining('Paragraph 1 of'), findsNothing);

    // A tap on the edge still turns back.
    await tester.tapAt(const Offset(10, 320));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a swipe along the bottom of the screen, where the system has '
      'its gestures, does not turn the page', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    tester.view.gestureSettings = const ui.GestureSettings(
      physicalTouchSlop: 8,
    );
    await tester.pumpAndSettle();
    final height = tester.getSize(find.byType(ReaderView)).height;

    // A finger going sideways and a little up, as when switching apps.
    Future<void> swipeFrom(double y) async {
      final gesture = await tester.startGesture(Offset(340, y));
      for (var i = 0; i < 50; i++) {
        await gesture.moveBy(const Offset(-5, -1));
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // The system reports no gesture area here, as with its bar hidden.
    await swipeFrom(height - 40);
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);

    // A taller one it does report counts in full.
    tester.view.systemGestureInsets = const FakeViewPadding(bottom: 80);
    await tester.pumpAndSettle();
    await swipeFrom(height - 70);
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);

    // Above it the swipe turns the page, and a tap in it still does.
    await swipeFrom(height - 100);
    expect(find.textContaining('Paragraph 1 of'), findsNothing);
    await tester.tapAt(Offset(10, height - 20));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('with touch locked only the volume buttons turn pages, and '
      'going back unlocks', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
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

    await pump(tester, db);
    // The setting for the volume buttons is off; the lock uses them anyway.
    ProviderScope.containerOf(tester.element(find.byType(ReaderView)))
        .read(readerSettingsProvider.notifier)
        .update((s) => s.copyWith(volumeKeys: false));
    await tester.pumpAndSettle();
    expect(held.last, false);

    final lock = find.byKey(const Key('reader-lock'));
    final mark = find.byKey(const Key('reader-locked'));
    final first = find.textContaining('Paragraph 1 of');
    await tester.tap(lock);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('go back to unlock'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(held.last, true);
    expect(lock, findsNothing);
    expect(mark, findsOneWidget);

    // Taps at the side and in the middle, a swipe and a long press.
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(340, 320), const Offset(-250, 0), 1000);
    await tester.pumpAndSettle();
    await tester.longPressAt(tester.getCenter(first));
    await tester.pumpAndSettle();
    expect(first, findsOneWidget);
    expect(lock, findsNothing);
    expect(find.byType(SelectionPanel), findsNothing);

    await press(1);
    expect(first, findsNothing);
    await press(-1);
    expect(first, findsOneWidget);

    // Back unlocks and stays in the book.
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(mark, findsNothing);
    expect(held.last, false);
    expect(find.byType(ReaderView), findsOneWidget);
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(first, findsNothing);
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
    bool touchText = false,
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
        if (touchText) {
          db.notifyUpdates({TableUpdate.onTable(db.paragraphs)});
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      });
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await showBars(tester);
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
    await mountWith(tester, db, prefs, touchText: true);
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('changing the font size step by step keeps the place', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db, bars: false);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    final saved = prefs.getString('reader_position_book');
    expect(saved, isNotNull);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    final notifier = container.read(readerSettingsProvider.notifier);
    Future<void> step(double by) async {
      notifier.update((s) => s.copyWith(fontSize: s.fontSize + by));
      await tester.pumpAndSettle();
    }

    // As a slider dragged up and back: every step lays the pages out again.
    for (var i = 0; i < 6; i++) {
      await step(1);
    }
    for (var i = 0; i < 6; i++) {
      await step(-1);
    }
    await showBars(tester);
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    // Laying out again is not moving: the saved place stays where it was.
    expect(prefs.getString('reader_position_book'), saved);

    // A page turned after that moves on from the new page as usual.
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    await step(1);
    await step(-1);
    await showBars(tester);
    expect(find.textContaining('Chapter 1 of 2 · page 5 of'), findsOneWidget);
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
      final [first, _] = await db.paragraphsDao.countsOf('book');
      final rows = await db.paragraphsDao.rowsOf(first.chapterId);
      await db.paragraphsDao.saveTranslations({
        rows.last.id: 'Paragraph 24 was edited.',
      });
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

  testWidgets('the contents number the chapters and mark the one being '
      'read', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);

    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();

    ListTile tileOf(String title) => tester.widget<ListTile>(
      find.ancestor(of: find.text(title), matching: find.byType(ListTile)),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(tileOf('Opening').selected, isTrue);
    expect(tileOf('Second').selected, isFalse);
    expect(find.text('Reading now'), findsOneWidget);
    // Titles are edited on the Translate tab, not here.
    expect(find.byTooltip('Edit chapter title'), findsNothing);

    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    expect(tileOf('Second').selected, isTrue);
    expect(tileOf('Opening').selected, isFalse);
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

  testWidgets('the status bar shows with the bars without moving the page', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final modes = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method.startsWith('SystemChrome.setEnabledSystemUI')) {
          modes.add('${call.method.split('.').last} ${call.arguments}');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    final full = find.byType(ReaderView);
    final pageView = find.descendant(of: full, matching: find.byType(PageView));
    expect(tester.getRect(pageView), const Rect.fromLTWH(0, 0, 400, 640));
    modes.clear();

    await showBars(tester);
    expect(modes.last, contains('SystemUiOverlay.top'));
    expect(modes.last, isNot(contains('SystemUiOverlay.bottom')));
    // The status bar comes in: the top bar's buttons move clear of it, the
    // page does not move or change size.
    tester.view.padding = const FakeViewPadding(top: 24);
    await tester.pumpAndSettle();
    expect(tester.getRect(pageView), const Rect.fromLTWH(0, 0, 400, 640));
    final close = find.descendant(of: full, matching: find.byTooltip('Close'));
    expect(tester.getRect(close).top, greaterThanOrEqualTo(24));

    await showBars(tester);
    expect(modes.last, contains('immersiveSticky'));
    tester.view.padding = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(tester.getRect(pageView), const Rect.fromLTWH(0, 0, 400, 640));

    await unmount(tester);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the volume buttons turn pages while the reader is on top', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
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

    final prefs = await pump(tester, db);
    expect(held, [true]);
    final full = find.byType(ReaderView);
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

    // Leaving the reader gives them back.
    await unmount(tester);
    expect(held.last, false);
  });

  testWidgets('a picture that never loads does not hold up the reading', (
    tester,
  ) async {
    final db = await tester.runAsync(() => readerDatabase(picture: true));
    addTearDown(db!.close);
    final never = Completer<Uint8List?>();
    await pump(
      tester,
      db,
      bars: false,
      settle: false,
      extra: [
        readerImageLoaderProvider('book').overrideWith(
          (ref) => ReaderImageLoader(
            cacheDirectory: () async => null,
            storedWeb: (_) => never.future,
            timeout: const Duration(seconds: 20),
          ),
        ),
      ],
    );
    expect(find.text('Loading pictures…'), findsOneWidget);
    // After a moment the page shows, with a place saying what loads.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Loading picture…'), findsOneWidget);
    expect(find.textContaining('Paragraph 1 of the opening'), findsOneWidget);

    // Pages still turn.
    await tester.tapAt(const Offset(200, 320));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('page 1 of'), findsOneWidget);
    await tester.tapAt(const Offset(380, 320));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('page 2 of'), findsOneWidget);
    // Once it gives up, the place says so and the page stays put.
    await tester.pump(const Duration(seconds: 20));
    await tester.pumpAndSettle();
    expect(find.text('Loading picture…'), findsNothing);
    expect(find.textContaining('page 2 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a picture that times out says it could not be loaded', (
    tester,
  ) async {
    final db = await tester.runAsync(() => readerDatabase(picture: true));
    addTearDown(db!.close);
    await pump(
      tester,
      db,
      bars: false,
      settle: false,
      extra: [
        readerImageLoaderProvider('book').overrideWith(
          (ref) => ReaderImageLoader(
            cacheDirectory: () async => null,
            storedWeb: (_) => Completer<Uint8List?>().future,
            timeout: const Duration(seconds: 2),
          ),
        ),
      ],
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Picture could not be loaded'), findsOneWidget);
    expect(find.text('Loading picture…'), findsNothing);
    await unmount(tester);
  });

  /// Slides the keyboard in or out over a few frames, as on a phone.
  Future<void> slideKeyboard(WidgetTester tester, {required bool up}) async {
    for (var step = 0; step <= 10; step++) {
      final h = 30.0 * (up ? step : 10 - step);
      tester.view.viewInsets = FakeViewPadding(bottom: h);
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('a flag saved while the keyboard slides away keeps the page', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    // A screen that makes room for the keyboard, so the pages are laid
    // out again on each frame of it sliding.
    await pump(tester, db, bars: false);
    addTearDown(tester.view.resetViewInsets);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );

    await slideKeyboard(tester, up: true);
    // The note is saved as the keyboard goes down again.
    for (var step = 10; step >= 0; step--) {
      tester.view.viewInsets = FakeViewPadding(bottom: 30.0 * step);
      await tester.pump(const Duration(milliseconds: 16));
      if (step == 5) {
        await tester.runAsync(
          () => flagPassages(container.read(reviewRepositoryProvider), 'book', [
            const SelectedPassage(ParagraphRef(1, 14), 'Paragraph 14'),
          ]),
        );
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
      }
    }
    await settle(tester);
    await showBars(tester);
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the keyboard opens over the page without moving it', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false, screen: true);
    addTearDown(tester.view.resetViewInsets);
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    final pageView = find.byType(PageView);
    final before = tester.getSize(pageView);
    final controller = tester.widget<PageView>(pageView).controller;

    await slideKeyboard(tester, up: true);
    expect(tester.getSize(pageView), before);
    // Not laid out again: the same pages, with the same controller.
    expect(tester.widget<PageView>(pageView).controller, same(controller));
    await slideKeyboard(tester, up: false);
    await settle(tester);
    await showBars(tester);
    expect(find.textContaining('Chapter 1 of 2 · page 4 of'), findsOneWidget);
    await unmount(tester);
  });

  /// Long-presses [word] in the paragraph on the page starting with
  /// [start], which selects it and shows the menu.
  Future<void> select(
    WidgetTester tester,
    String start,
    String word, {
    bool last = false,
  }) async {
    final found = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith(start),
    );
    expect(found, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(found);
    final text = paragraph.text.toPlainText();
    final at =
        (last ? text.lastIndexOf(word) : text.indexOf(word)) + word.length ~/ 2;
    final caret = paragraph.getOffsetForCaret(
      TextPosition(offset: at),
      Rect.zero,
    );
    await tester.longPressAt(
      paragraph.localToGlobal(caret + const Offset(0, 6)),
    );
    await tester.pumpAndSettle();
  }

  Override model(QueueBackend backend) => aiServiceProvider.overrideWith(
    (ref) => AIService(
      apiKey: 'k',
      provider: AIProvider.openai,
      model: 'm',
      backend: backend,
    ),
  );

  testWidgets('a word that comes up in several paragraphs leads to the '
      'paragraph it was selected in', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final backend = QueueBackend([], texts: ['The start.']);
    await pump(tester, db, bars: false, extra: [model(backend)]);

    // "opening" is in every paragraph on the page; select it in the third.
    await select(tester, 'Paragraph 3 of the opening', 'opening');
    await tester.tap(find.text('Explain'));
    await settle(tester);

    expect(find.text('The start.'), findsOneWidget);
    final prompt = backend.textRequests.single.last.content;
    expect(prompt, contains('Selected words: "opening"'));
    expect(prompt, contains('They are in c1.3.'));
    await unmount(tester);
  });

  testWidgets('the selection menu has the reader\'s own actions, and none of '
      'the other apps on the phone', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.processText,
      (call) async => call.method == 'ProcessText.queryTextActions'
          ? {'other': 'Other app'}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.processText,
        null,
      ),
    );
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    await settle(tester);
    await select(tester, 'Paragraph 3 of the opening', 'opening');
    final toolbar = tester.widget<AdaptiveTextSelectionToolbar>(
      find.byType(AdaptiveTextSelectionToolbar),
    );
    expect(
      [for (final item in toolbar.buttonItems!) item.label ?? item.type.name],
      ['copy', 'Search the web', 'selectAll'],
    );
    // The rest is in the panel.
    for (final label in ['Explain', 'Edit', 'Review']) {
      expect(find.text(label), findsOneWidget);
    }
    await unmount(tester);
  });

  testWidgets('Edit in the selection panel changes the page', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    await select(tester, 'Paragraph 3 of the opening', 'opening');
    await tester.tap(find.text('Edit'));
    await settle(tester);
    // The panel is up; now it reads the paragraph.
    await settle(tester);
    // The third line of the original, counted from 0.
    expect(find.text('文2。'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('ask-field-c1.3')),
      'A new third paragraph.',
    );
    await tester.tap(find.byKey(const ValueKey('ask-save')));
    await settle(tester);
    expect(find.text('A new third paragraph.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  /// The box of the piece of text on the page starting with [start].
  Rect textRect(WidgetTester tester, String start) => tester.getRect(
    find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().startsWith(start),
    ),
  );

  testWidgets('the page moves up only as far as the panel would cover the '
      'selection, and back after it', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false, screen: true);
    final panel = find.byType(SelectionPanel);
    const high = 'Paragraph 2 of the opening';
    final highAt = textRect(tester, high);
    await select(tester, high, 'opening');
    expect(panel, findsOneWidget);
    expect(textRect(tester, high), highAt);
    // Another tap on the page ends it.
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);

    // The last paragraph on the page.
    final pageBottom = tester.getRect(find.byType(PageView)).bottom;
    var last = 1;
    while (find
        .textContaining('Paragraph ${last + 1} of the opening')
        .evaluate()
        .isNotEmpty) {
      last++;
    }
    final low = 'Paragraph $last of';
    final lowAt = textRect(tester, low);
    expect(lowAt.bottom, greaterThan(pageBottom - 110));
    // A word on its last line here: it may go on on the next page.
    final words = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text.toPlainText().trim())
        .firstWhere((text) => text.startsWith(low))
        .split(' ');
    await select(tester, low, words.last);
    final top = tester
        .getRect(find.byKey(const ValueKey('selection-edit')))
        .top;
    expect(textRect(tester, low).top, lessThan(lowAt.top));
    expect(textRect(tester, low).bottom, lessThan(top));
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(textRect(tester, low), lowAt);
    await unmount(tester);
  });

  testWidgets('the page comes down with the panel, the way a page turns', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false, screen: true);
    final pages = find.byType(PageView);
    final composer = find.byKey(const Key('conversation-composer-field'));
    final start = tester.getRect(pages).top;
    double lifted() => start - tester.getRect(pages).top;

    /// Follows one movement of the page to [end], a frame at a time.
    Future<void> comesDown(double end, {void Function(double)? also}) async {
      final from = lifted();
      expect(from, greaterThan(end + 20));
      await tester.pump();
      for (var ms = 20; ms <= 220; ms += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        final turned = pageTurnCurve.transform(ms / 220);
        expect(
          lifted(),
          moreOrLessEquals(from + (end - from) * turned, epsilon: 0.5),
          reason: 'after $ms ms',
        );
        if (ms < 220) also?.call(turned);
      }
    }

    var last = 1;
    while (find
        .textContaining('Paragraph ${last + 1} of the opening')
        .evaluate()
        .isNotEmpty) {
      last++;
    }
    // The last word of the page.
    final low = 'Paragraph $last of';
    final words = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((w) => w.text.toPlainText().trim())
        .firstWhere((text) => text.startsWith(low))
        .split(' ');
    await select(tester, low, words.last);
    final small = lifted();
    expect(small, greaterThan(20));

    // From the grown panel to the small one.
    await tester.tap(find.text('Edit'));
    await settle(tester);
    await settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ask-back')));
    // The panel is laid out first.
    await tester.pump();
    await comesDown(small);
    await tester.pumpAndSettle();
    expect(lifted(), moreOrLessEquals(small, epsilon: 0.5));

    // And from there out of the way, at the pace of the panel itself.
    final field = tester.getRect(composer).top;
    double? height;
    await tester.binding.handlePopRoute();
    await comesDown(
      0,
      also: (turned) {
        final gone = tester.getRect(composer).top - field;
        height ??= gone / turned;
        expect(gone, moreOrLessEquals(height! * turned, epsilon: 0.5));
      },
    );
    await tester.pumpAndSettle();
    expect(find.byType(SelectionPanel), findsNothing);
    expect(lifted(), 0);
    await unmount(tester);
  });

  testWidgets('the page scrolls while the panel covers part of it', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false, extra: [model(QueueBackend([]))]);
    final pages = find.byType(PageView);
    final start = tester.getRect(pages);
    double moved() => start.top - tester.getRect(pages).top;
    // With nothing over the page it stays put.
    await tester.dragFrom(const Offset(200, 300), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(moved(), 0);

    await select(tester, 'Paragraph 3 of the opening', 'opening');
    expect(moved(), 0);
    final panel = find.byKey(const ValueKey('selection-edit'));
    // No further than the end of the page, which is then over the panel.
    await tester.dragFrom(const Offset(200, 300), const Offset(0, -400));
    await tester.pumpAndSettle();
    final most = moved();
    expect(most, greaterThan(50));
    expect(tester.getRect(pages).bottom, lessThan(tester.getRect(panel).top));
    expect(panel, findsOneWidget);
    // Nor further down than where it was.
    await tester.dragFrom(const Offset(200, 200), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(moved(), 0);
    await tester.dragFrom(const Offset(200, 300), const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(moved(), inInclusiveRange(1, most));

    // Under a grown panel too, which stays open; it leaves less of the page.
    await tester.tap(find.text('Edit'));
    await settle(tester);
    await settle(tester);
    await tester.dragFrom(const Offset(200, 60), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(moved(), greaterThan(most));
    expect(find.byKey(const ValueKey('ask-save')), findsOneWidget);

    // All back in place once it is closed.
    await tester.tap(find.byKey(const ValueKey('ask-back')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(moved(), 0);
    await unmount(tester);
  });

  testWidgets('applying an edit to the selected words leaves the page moved up '
      'as it was', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final pages = find.byType(PageView);
    final backend = QueueBackend([]);
    await pump(tester, db, bars: false, extra: [model(backend)]);
    final start = tester.getRect(pages).top;
    double moved() => start - tester.getRect(pages).top;
    // The last paragraph on the page, which the panel would cover.
    var last = 1;
    while (find
        .textContaining('Paragraph ${last + 1} of the opening')
        .evaluate()
        .isNotEmpty) {
      last++;
    }
    backend.turns.addAll([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'e1',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.$last',
              'lines': ['Something else is written in this one now.'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(text: 'It is changed.'),
    ]);
    await select(tester, 'Paragraph $last of', 'Paragraph');
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Write it another way',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await settle(tester);
    await settle(tester);
    final before = moved();
    expect(before, greaterThan(50));

    await tester.tap(find.text('Approve'));
    await settle(tester);
    await settle(tester);
    expect(find.text('It is changed.'), findsOneWidget);
    expect(
      find.descendant(
        of: pages,
        matching: find.textContaining('Something else', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(moved(), before);

    // Leaving the panel brings it back down.
    while (find.byType(SelectionPanel).evaluate().isNotEmpty) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(moved(), 0);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  testWidgets('the wheel scrolls the page while the panel is open instead of '
      'turning it', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db, bars: false);
    await select(tester, 'Paragraph 3 of the opening', 'opening');
    final top = tester.getRect(find.byType(PageView)).top;
    final mouse = TestPointer(1, ui.PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(const Offset(200, 200)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(find.byType(SelectionPanel), findsOneWidget);
    expect(tester.getRect(find.byType(PageView)).top, top - 40);
    await unmount(tester);
  });

  testWidgets('of several same words the selected one is meant', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book', title: '本');
      await db.seedChapter('book', 0, [
        ('彼は彼に会った。', 'Then *Haru* met Haru by the gate.'),
      ]);
      return db;
    });
    addTearDown(db!.close);
    final backend = QueueBackend([], texts: ['A name.']);
    await pump(tester, db, bars: false, extra: [model(backend)]);
    await select(tester, 'Then Haru', 'Haru', last: true);
    await tester.tap(find.text('Explain'));
    await settle(tester);
    await settle(tester);
    final sent = backend.textRequests.single.last.content;
    expect(sent, contains('Selected words: "Haru"'));
    expect(sent, contains('"Then Haru met ⟪Haru⟫ by the gate."'));

    // Edit puts the cursor at it too.
    await tester.tap(find.byKey(const ValueKey('ask-edit')));
    await settle(tester);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('ask-field-c1.1')),
    );
    final text = field.controller!.text;
    expect(field.controller!.selection.start, text.lastIndexOf('Haru'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await unmount(tester);
  });

  testWidgets('typing a question keeps the words marked and the page where '
      'it was; Back leaves the panel before the book', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final backend = QueueBackend([mpa.ToolTurn(text: 'It just does.')]);
    await pump(tester, db, bars: false, screen: true, extra: [model(backend)]);
    addTearDown(tester.view.resetViewInsets);
    Iterable<Element> marked() => find
        .byWidgetPredicate((w) => '${w.runtimeType}' == '_MatchMarks')
        .evaluate()
        .where((e) => (e.widget as dynamic).held != null);
    await select(tester, 'Paragraph 3 of the opening', 'opening');
    final pageView = find.byType(PageView);
    final before = tester.getSize(pageView);
    final field = find.byKey(const Key('conversation-composer-field'));
    await tester.tap(field);
    await slideKeyboard(tester, up: true);
    await tester.pumpAndSettle();
    expect(tester.getSize(pageView), before);
    expect(find.byType(AdaptiveTextSelectionToolbar), findsNothing);
    // The buttons make room; the field is over the keyboard.
    expect(find.text('Explain'), findsNothing);
    expect(tester.getRect(field).bottom, lessThan(640 - 300));
    expect(marked(), hasLength(1));
    await tester.enterText(field, 'Why this word?');
    // Arrows move the cursor, not the page.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.byType(SelectionPanel), findsOneWidget);

    // New pages, the same words.
    ProviderScope.containerOf(tester.element(find.byType(ReaderView)))
        .read(readerSettingsProvider.notifier)
        .update((s) => s.copyWith(fontSize: s.fontSize + 1));
    await tester.pumpAndSettle();
    expect(marked(), hasLength(1));
    expect(find.text('Why this word?'), findsOneWidget);

    await slideKeyboard(tester, up: false);
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await settle(tester);
    await settle(tester);
    expect(backend.requests.single.last.content, contains('They are in c1.3.'));
    expect(find.text('It just does.'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SelectionPanel), findsNothing);
    expect(find.byType(ReaderView), findsOneWidget);
    expect(find.textContaining('Paragraph 3 of the opening'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('tapping a gray paragraph offers to translate it', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book', title: '本');
      await db.seedChapter('book', 0, [('一。', 'One.'), ('魔王が来た。' * 12, null)]);
      return db;
    });
    addTearDown(db!.close);
    final backend = QueueBackend([]);
    await pump(tester, db, bars: false, extra: [model(backend)]);
    final gray = find.textContaining('魔王が来た。');
    expect(gray, findsOneWidget);

    // A translated one is a tap like any other.
    await tester.tapAt(Offset(200, tester.getCenter(find.text('One.')).dy));
    await tester.pumpAndSettle();
    expect(find.text('Translate'), findsNothing);

    await tester.tapAt(Offset(200, tester.getCenter(gray).dy));
    await tester.pumpAndSettle();
    expect(find.text('This paragraph has no translation yet.'), findsOneWidget);
    await tester.tap(find.text('Translate'));
    await settle(tester);
    expect(
      [...backend.requests, ...backend.textRequests].first.last.content,
      contains('魔王が来た。'),
    );
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  testWidgets('a bookmark goes on the page shown and leads back to it', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    final button = find.byKey(const Key('reader-bookmark'));
    final ribbon = find.byKey(const Key('reader-page-bookmark'));
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(find.textContaining('page 2 of'), findsOneWidget);
    expect(ribbon, findsNothing);
    await tester.tap(button);
    await settle(tester);
    expect(ribbon, findsOneWidget);
    expect(find.byTooltip('Remove bookmark'), findsOneWidget);

    // It holds on to its paragraph, not to the words: a new translation
    // keeps it.
    final marked = (await tester.runAsync(
      () => db.bookmarksDao.watchBookmarks('book').first,
    ))!.single;
    expect(marked.position, greaterThan(0));
    await tester.runAsync(
      () => db.customUpdate(
        "UPDATE paragraphs SET translation = 'Said another way.' "
        'WHERE position = ? AND chapter_id = 1',
        variables: [Variable.withInt(marked.position)],
        updates: {db.paragraphs},
      ),
    );
    await settle(tester);

    // Its place in the list leads back from another chapter.
    await tester.tap(find.byTooltip('Next chapter'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 2 of 2'), findsOneWidget);
    expect(ribbon, findsNothing);
    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reader-bookmarks-tab')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Said another way.'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);
    expect(find.text('Said another way.'), findsOneWidget);
    expect(ribbon, findsOneWidget);

    await tester.tap(button);
    await settle(tester);
    expect(ribbon, findsNothing);
    await unmount(tester);
  });

  testWidgets('a page says which chapters are missing and queues them', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book', title: '本');
      await db.seedChapter('book', 0, [('一。', 'One.')], translatedTitle: 'A');
      await db.seedChapter('book', 1, [('二。', null)], title: '第二章');
      await db.seedChapter('book', 2, [('三。', null)], title: '第三章');
      await db.seedChapter('book', 3, [('四。', 'Four.')], translatedTitle: 'D');
      return db;
    });
    addTearDown(db!.close);
    await pump(tester, db);
    expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    expect(find.text('第三章'), findsOneWidget);
    expect(find.text('Not translated'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('reader-missing-3')));
    await tester.pumpAndSettle();
    expect(find.text('Chapters 2 to 3 are not translated.'), findsOneWidget);

    // Paused, so the queue only takes them in.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    final queue = container.read(translationQueueProvider.notifier)..pause();
    await tester.tap(find.byKey(const Key('reader-translate-missing')));
    await settle(tester);
    expect(
      container.read(translationQueueProvider).items.single.chapterIndices,
      [1],
    );
    expect(find.text('Waiting in the translation queue'), findsOneWidget);
    expect(find.text('Translate chapter 3'), findsOneWidget);
    queue.clear();

    // Once the first is translated, the reader is in it.
    await tester.runAsync(
      () => db.customStatement(
        "UPDATE paragraphs SET translation = 'Two.' WHERE source = '二。'",
      ),
    );
    db.notifyUpdates({const TableUpdate('paragraphs')});
    await settle(tester);
    expect(find.text('Two.'), findsOneWidget);
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(find.text('Chapter 3 is not translated.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  testWidgets('a book with nothing translated offers its first chapter', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book', title: '本');
      await db.seedChapter('book', 0, [('一。', null)], title: '第一章');
      await db.seedChapter('book', 1, [('二。', null)], title: '第二章');
      return db;
    });
    addTearDown(db!.close);
    final prefs = await pump(tester, db, bars: false);
    expect(
      find.text('Nothing in this book is translated yet.'),
      findsOneWidget,
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    // It only offers, also when the next chapter comes by itself.
    container.read(readsOnProvider.notifier).set(true);
    await settle(tester);
    expect(container.read(translationQueueProvider).items, isEmpty);
    // Reading hasn't begun.
    expect(prefs.getString('reader_position_book'), isNull);

    final queue = container.read(translationQueueProvider.notifier)..pause();
    await tester.tap(find.text('Translate chapter 1'));
    await settle(tester);
    expect(
      container.read(translationQueueProvider).items.single.chapterIndices,
      [0],
    );
    queue.clear();
    container.read(readsOnProvider.notifier).set(false);
    await tester.runAsync(
      () => db.customStatement(
        "UPDATE paragraphs SET translation = 'One.' WHERE source = '一。'",
      ),
    );
    db.notifyUpdates({const TableUpdate('paragraphs')});
    await settle(tester);
    expect(find.text('One.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await unmount(tester);
  });

  group('with the next chapter wanted', () {
    /// Chapter 1 of [chapters] is translated. A run elsewhere goes on, so
    /// what is to be translated waits in the queue.
    Future<(AppDatabase, ProviderContainer)> open(
      WidgetTester tester, {
      required int chapters,
      bool wanted = true,
    }) async {
      final db = await tester.runAsync(() async {
        final db = AppDatabase.connect(
          DatabaseConnection(NativeDatabase.memory()),
        );
        await db.seedBook('book', title: '本');
        for (var i = 0; i < chapters; i++) {
          await db.seedChapter('book', i, [
            ('文$i。', i == 0 ? 'Line 0.' : null),
          ]);
        }
        return db;
      });
      addTearDown(db!.close);
      await pump(
        tester,
        db,
        bars: false,
        extra: [
          librarySyncProvider.overrideWith((ref) async => null),
          isTranslatingProvider.overrideWith((ref) => true),
        ],
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderView)),
      );
      container.read(translationQueueProvider.notifier).pause();
      container.read(readsOnProvider.notifier).set(wanted);
      await settle(tester);
      return (db, container);
    }

    List<List<int>?> queued(ProviderContainer container) => [
      for (final item in container.read(translationQueueProvider).items)
        item.chapterIndices,
    ];

    testWidgets('opening the last translated chapter starts the next, one at '
        'a time', (tester) async {
      final (db, container) = await open(tester, chapters: 3);
      expect(queued(container), [
        [1],
      ]);

      // Once that is translated and opened, the one after it.
      await tester.runAsync(
        () => db.customStatement(
          "UPDATE paragraphs SET translation = 'Line 1.' WHERE source = '文1。'",
        ),
      );
      db.notifyUpdates({const TableUpdate('paragraphs')});
      await settle(tester);
      expect(queued(container), hasLength(1));
      container.read(translationQueueProvider.notifier).clear();
      await tester.tapAt(const Offset(380, 320));
      await settle(tester);
      expect(find.text('Line 1.'), findsOneWidget);
      expect(queued(container), [
        [2],
      ]);
      container.read(translationQueueProvider.notifier).clear();
      await unmount(tester);
    });

    testWidgets('nothing starts while the setting is off', (tester) async {
      final (_, container) = await open(tester, chapters: 3, wanted: false);
      expect(queued(container), isEmpty);
      await unmount(tester);
    });

    testWidgets('a chapter being loaded has a page at the end, where the '
        'reader is when it comes', (tester) async {
      final (db, container) = await open(tester, chapters: 1);
      final chapters = container.read(nextChaptersProvider.notifier);
      void show(AwaitedChapter? chapter) =>
          // ignore: invalid_use_of_protected_member
          chapters.state = {'book': ?chapter};
      show(const AwaitedChapter(after: 0));
      await settle(tester);
      expect(find.text('Line 0.'), findsOneWidget);
      await tester.tapAt(const Offset(380, 320));
      await settle(tester);
      expect(find.text('Loading chapter 2…'), findsOneWidget);
      show(const AwaitedChapter(after: 0, error: 'No answer.'));
      await settle(tester);
      expect(find.text('Chapter 2 could not be loaded.'), findsOneWidget);
      expect(find.text('No answer.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      // Not in runAsync: the reader's own reading in between would wait for
      // a pump.
      final seeded = db.seedChapter('book', 1, [('文1。', null)], title: '第二話');
      await settle(tester);
      await seeded;
      expect(find.text('Chapter 2 is not translated.'), findsOneWidget);
      container.read(translationQueueProvider.notifier).clear();
      await unmount(tester);
    });

    testWidgets('with no chapter after all, the reader is back at the end', (
      tester,
    ) async {
      final (_, container) = await open(tester, chapters: 1);
      final chapters = container.read(nextChaptersProvider.notifier);
      // ignore: invalid_use_of_protected_member
      chapters.state = {'book': const AwaitedChapter(after: 0)};
      await settle(tester);
      await tester.tapAt(const Offset(380, 320));
      await settle(tester);
      expect(find.text('Loading chapter 2…'), findsOneWidget);
      // ignore: invalid_use_of_protected_member
      chapters.state = const {};
      await settle(tester);
      expect(find.text('Line 0.'), findsOneWidget);
      await unmount(tester);
    });
  });

  group('near the end of a chapter with an untranslated one after it', () {
    const notice = 'The next chapter is not translated yet.';

    Future<AppDatabase> open(WidgetTester tester) async {
      final db = await tester.runAsync(() async {
        final db = await readerDatabase();
        await db.customStatement(
          "UPDATE paragraphs SET translation = '' WHERE translation = "
          "'The second chapter begins.'",
        );
        return db;
      });
      addTearDown(db!.close);
      await pump(tester, db, bars: false);
      return db;
    }

    /// Turns pages until the notice shows, and returns how many it took.
    Future<int> toNotice(WidgetTester tester) async {
      var turns = 0;
      while (turns < 20 && find.text(notice).evaluate().isEmpty) {
        await tester.tapAt(const Offset(380, 320));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 400));
        turns++;
      }
      // The notice slides in.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      return turns;
    }

    testWidgets('a notice offers to translate it', (tester) async {
      await open(tester);
      expect(find.text(notice), findsNothing);
      // Not at once, and before the missing chapter's own page.
      expect(await toNotice(tester), greaterThan(1));
      expect(find.text(notice), findsOneWidget);
      expect(find.text('Chapter 2 is not translated.'), findsNothing);
      // The page's first lines stay free.
      expect(tester.getTopLeft(find.text(notice)).dy, greaterThan(500));

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderView)),
      );
      final queue = container.read(translationQueueProvider.notifier)..pause();
      await tester.tap(find.text('Translate'));
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        container.read(translationQueueProvider).items.single.chapterIndices,
        [1],
      );
      expect(
        find.text('Queued, but the translation queue is paused.'),
        findsOneWidget,
      );
      await tester.pumpAndSettle(const Duration(seconds: 7));
      queue.clear();
      await unmount(tester);
    });

    testWidgets('it goes away by itself and comes only once', (tester) async {
      await open(tester);
      await toNotice(tester);
      await tester.pumpAndSettle(const Duration(seconds: 11));
      expect(find.text(notice), findsNothing);
      await tester.tapAt(const Offset(20, 320));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
      expect(find.text(notice), findsNothing);
      await settle(tester);
      await unmount(tester);
    });

    testWidgets('nothing is said when it is queued already', (tester) async {
      await open(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderView)),
      );
      final queue = container.read(translationQueueProvider.notifier)..pause();
      await tester.runAsync(
        () => queue.add(bookId: 'book', chapterIndices: [1]),
      );
      expect(await toNotice(tester), 20);
      expect(find.text('Chapter 2 is not translated.'), findsOneWidget);
      queue.clear();
      await unmount(tester);
    });
  });

  /// The scroll position of the reader's pages.
  ScrollPosition pages(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byType(PageView),
          matching: find.byType(Scrollable).first,
        ),
      )
      .position;

  /// Turns to the last page of the first chapter; the bars are showing.
  group('a page turn into the next chapter goes on smoothly while', () {
    /// The first [read] of [chapters] chapters are translated.
    Future<AppDatabase> open(
      WidgetTester tester, {
      required int chapters,
      required int read,
      bool downloading = false,
    }) async {
      final db = await tester.runAsync(() async {
        final db = AppDatabase.connect(
          DatabaseConnection(NativeDatabase.memory()),
        );
        await db.seedBook('book', title: '本');
        for (var i = 0; i < chapters; i++) {
          await db.seedChapter('book', i, [
            ('文$i。', i < read ? 'Line $i.' : null),
          ]);
        }
        if (downloading) {
          await db.customStatement(
            "DELETE FROM paragraphs WHERE source = '文${chapters - 1}。'",
          );
          await db.customStatement(
            "UPDATE books SET download_state = 'downloading'",
          );
        }
        return db;
      });
      addTearDown(db!.close);
      await pump(tester, db, bars: false);
      expect(find.text('Line 0.'), findsOneWidget);
      return db;
    }

    /// Lets what was saved reach the reader, with no time going by for the
    /// page.
    Future<void> reach(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    }

    /// Turns from chapter 1 into chapter 2 with [change] happening once the
    /// new page is more than half in, and checks that the page neither jumps
    /// nor stops there, and that the place is saved.
    Future<void> turn(
      WidgetTester tester,
      Future<void> Function() change,
    ) async {
      final line = find.textContaining('Line 1');
      await tester.tapAt(const Offset(380, 320));
      await tester.pump();
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final turning = pages(tester);
      final before = tester.getTopLeft(line).dx;
      await change();
      await reach(tester);
      expect(tester.getTopLeft(line).dx, before);
      expect(pages(tester), same(turning));
      expect(turning.isScrollingNotifier.value, isTrue);

      var last = before;
      while (turning.isScrollingNotifier.value) {
        await tester.pump(const Duration(milliseconds: 16));
        final now = tester.getTopLeft(line).dx;
        expect(now, lessThanOrEqualTo(last));
        expect(last - now, lessThan(100));
        last = now;
      }
      expect(last, lessThan(before));
      await settle(tester);
      expect(tester.getTopLeft(line).dx, last);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderView)),
      );
      final book = container.read(readerBookProvider('book')).value!;
      expect(
        container.read(readerPositionProvider('book'))?.chapterKey,
        book.chapters[1].key,
      );
      expect(container.read(lastReadProvider), contains('book'));
    }

    testWidgets('the one after it starts to load', (tester) async {
      await open(tester, chapters: 2, read: 2);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReaderView)),
      );
      await turn(tester, () async {
        // ignore: invalid_use_of_protected_member
        container.read(nextChaptersProvider.notifier).state = {
          'book': const AwaitedChapter(after: 1),
        };
      });
      // What came meanwhile is there once the page lies still.
      await tester.tapAt(const Offset(380, 320));
      await settle(tester);
      expect(find.text('Loading chapter 3…'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the one after it arrives by sync', (tester) async {
      final db = await open(tester, chapters: 3, read: 3, downloading: true);
      final chapters = await tester.runAsync(
        () => db.chaptersDao.getChaptersByBook('book'),
      );
      await turn(
        tester,
        () async => tester.runAsync(
          () => db
              .into(db.paragraphs)
              .insert(
                ParagraphsCompanion.insert(
                  chapterId: chapters!.last.id,
                  position: 0,
                  source: '文2。',
                  translation: const Value('Line 2.'),
                ),
              ),
        ),
      );
      await tester.tapAt(const Offset(380, 320));
      await settle(tester);
      expect(find.text('Line 2.'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('more of its translation is saved', (tester) async {
      final db = await open(tester, chapters: 2, read: 2);
      await turn(tester, () async {
        await tester.runAsync(
          () => db.customStatement(
            "UPDATE paragraphs SET translation = 'Line 1, better.' "
            "WHERE source = '文1。'",
          ),
        );
        db.notifyUpdates({const TableUpdate('paragraphs')});
      });
      expect(find.text('Line 1, better.'), findsOneWidget);
      await unmount(tester);
    });
  });

  Future<void> toChapterEnd(WidgetTester tester) async {
    for (
      var i = 0;
      i < 20 &&
          find.textContaining(RegExp(r'page (\d+) of \1$')).evaluate().isEmpty;
      i++
    ) {
      await tester.tapAt(const Offset(380, 320));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);
  }

  /// A phone's touch slop, smaller than the text selection's, so a swipe
  /// turns the page as on a device.
  void phoneSlop(WidgetTester tester) => tester.view.gestureSettings =
      const ui.GestureSettings(physicalTouchSlop: 8);

  Future<void> swipe(WidgetTester tester, double dx) async {
    final finger = await tester.startGesture(Offset(200 - dx / 2, 320));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(
        Offset(dx / 20, 0),
        timeStamp: Duration(milliseconds: 4 * (i + 1)),
      );
      await tester.pump(const Duration(milliseconds: 4));
    }
    await finger.up(timeStamp: const Duration(milliseconds: 81));
  }

  testWidgets('swipes back and forth over a chapter border all count', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    phoneSlop(tester);
    await tester.pumpAndSettle();
    await toChapterEnd(tester);

    for (var i = 0; i < 3; i++) {
      await swipe(tester, -240);
      // The next swipe starts while this one still moves the page.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.textContaining('Chapter 2 of 2'), findsOneWidget);
      await swipe(tester, 240);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'page (\d+) of \1$')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a page dragged all the way into the next chapter takes taps', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    phoneSlop(tester);
    await tester.pumpAndSettle();
    await toChapterEnd(tester);

    // Held until the page is exactly in place, so letting go animates
    // nothing.
    final finger = await tester.startGesture(const Offset(395, 320));
    for (var i = 0; i < 4; i++) {
      await finger.moveBy(const Offset(-5, 0));
      await tester.pump();
    }
    final position = pages(tester);
    final target = (position.pixels / 400).ceil() * 400.0;
    await finger.moveBy(Offset(-(target - position.pixels), 0));
    await tester.pump(const Duration(seconds: 1));
    expect(position.pixels, target);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 2 of 2'), findsOneWidget);

    // A tap in the middle hides the bars; one at the side turns back.
    await tester.tapAt(const Offset(200, 320));
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 2 of 2'), findsNothing);
    await tester.tapAt(const Offset(20, 320));
    await tester.pumpAndSettle();
    await showBars(tester);
    expect(find.textContaining('Chapter 1 of 2'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a swipe settles as fast as a tap turns the page', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    phoneSlop(tester);
    await tester.pumpAndSettle();

    await swipe(tester, -160);
    await tester.pump();
    expect(pages(tester).isScrollingNotifier.value, isTrue);
    await tester.pump(const Duration(milliseconds: 230));
    await tester.pump(const Duration(milliseconds: 1));
    expect(pages(tester).isScrollingNotifier.value, isFalse);
    expect(find.textContaining('page 2 of'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('only turning pages counts as reading the book', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    final prefs = await pump(tester, db);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    expect(container.read(lastReadProvider), isEmpty);

    // Looking a chapter up in the contents is not reading it.
    await tester.tap(find.byTooltip('Contents'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Second').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Chapter 2 of 2'), findsOneWidget);
    expect(prefs.getString('reader_position_book'), isNotNull);
    expect(container.read(lastReadProvider), isEmpty);

    await tester.tapAt(const Offset(20, 320));
    await tester.pumpAndSettle();
    expect(container.read(lastReadProvider), contains('book'));
    await unmount(tester);
  });

  testWidgets('the place is there for other devices once the app goes out of '
      'view', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    Future<String?> place() => tester.runAsync<String?>(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final row = await db
          .customSelect("SELECT reading_place FROM books WHERE id = 'book'")
          .getSingle();
      return row.readNullable<String>('reading_place');
    });
    await tester.tapAt(const Offset(380, 320));
    await tester.pumpAndSettle();
    expect(await place(), isNull);

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    expect(await place(), isNotNull);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await unmount(tester);
  });

  testWidgets('what is read follows the place, by jumping too, and back', (
    tester,
  ) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    Future<int?> read() => tester.runAsync<int?>(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      return (await db.booksDao.getBook('book'))!.chaptersRead;
    });
    Future<void> open(String title) async {
      await tester.tap(find.byTooltip('Contents'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining(title).last);
      await tester.pumpAndSettle();
    }

    // Opening the book says nothing yet.
    expect(await read(), isNull);

    // The second chapter is one page, so it is at its end at once.
    await open('Second');
    expect(await read(), 2);
    // Going back to an earlier chapter takes the progress back.
    await open('Opening');
    expect(await read(), 0);
    // The last page of a chapter counts it in.
    await open('Second');
    await tester.tapAt(const Offset(20, 320));
    await tester.pumpAndSettle();
    expect(await read(), 1);
    await tester.tapAt(const Offset(20, 320));
    await tester.pumpAndSettle();
    expect(await read(), 0);
    await unmount(tester);
  });

  double contrast(Color a, Color b) {
    final x = a.computeLuminance() + 0.05;
    final y = b.computeLuminance() + 0.05;
    return math.max(x, y) / math.min(x, y);
  }

  test('selected text stands out and stays readable in every theme', () {
    for (final colors in [
      ReaderColors.light,
      ReaderColors.sepia,
      ReaderColors.dark,
      ReaderColors.black,
    ]) {
      final selected = Color.alphaBlend(colors.selection, colors.background);
      final reason = '${colors.background}';
      expect(
        contrast(selected, colors.background),
        greaterThan(1.4),
        reason: reason,
      );
      expect(contrast(selected, colors.text), greaterThan(4.5), reason: reason);
      expect(
        contrast(colors.background, colors.muted),
        greaterThan(4),
        reason: reason,
      );
    }
    // Sepia is plainly another page than light.
    expect(
      contrast(ReaderColors.sepia.background, ReaderColors.light.background),
      greaterThan(1.3),
    );
  });

  testWidgets('the page selects text in its own colour', (tester) async {
    final db = await tester.runAsync(readerDatabase);
    addTearDown(db!.close);
    await pump(tester, db);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    );
    container
        .read(readerSettingsProvider.notifier)
        .update((s) => s.copyWith(theme: ReaderTheme.sepia));
    await tester.pumpAndSettle();
    expect(
      DefaultSelectionStyle.of(
        tester.element(find.textContaining('Paragraph 1 of')),
      ).selectionColor,
      ReaderColors.sepia.selection,
    );
    await unmount(tester);
  });
}
