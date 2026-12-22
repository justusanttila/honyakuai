import 'package:conversation_ui/conversation_ui.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// Three chapters: the lamp comes up twice in the first, once at its end,
/// and once in the last.
Future<AppDatabase> _database() async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book', title: '本');
  final chapters = [
    [
      for (var i = 1; i <= 24; i++)
        i == 3 || i == 24
            ? 'Paragraph $i, where the *old* lamp burns on the harbour wall.'
            : 'Paragraph $i of the opening, which goes on to fill the page.',
    ],
    ['The second chapter begins.'],
    ['The third chapter begins.', 'Nobody lit the Lamp that night.'],
  ];
  for (final (c, plain) in chapters.indexed) {
    await db.seedChapter(
      'book',
      c,
      [for (final (i, line) in plain.indexed) ('文$i。', line)],
      title: '第${c + 1}章',
      translatedTitle: 'Chapter title ${c + 1}',
    );
  }
  return db;
}

void main() {
  const page = Size(400, 640);

  Future<SharedPreferences> pump(WidgetTester tester) async {
    tester.view.physicalSize = page;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(_database))!;
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(home: ReaderView.screen('book')),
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

  Future<void> openSearch(WidgetTester tester) async {
    await tester.tapAt(page.center(Offset.zero));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Find in the book'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String words) async {
    await tester.enterText(find.byType(TextField), words);
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  /// Where [words] are drawn on the page.
  Rect drawn(WidgetTester tester, String words) {
    for (final render
        in tester.allRenderObjects.whereType<RenderParagraph>().toSet()) {
      final at = render.text.toPlainText().indexOf(words);
      if (at < 0) continue;
      final boxes = render.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + words.length),
      );
      return MatrixUtils.transformRect(
        render.getTransformTo(null),
        boxes.first.toRect(),
      );
    }
    throw StateError('"$words" is not on the page');
  }

  testWidgets('steps through the matches of the whole book', (tester) async {
    await pump(tester);
    await openSearch(tester);
    // The search bar takes the place of the reader's own.
    expect(find.byTooltip('Next chapter'), findsNothing);
    expect(find.byTooltip('Text and page settings'), findsNothing);

    // Found across the italics.
    await type(tester, 'old lamp');
    expect(find.text('1/2'), findsOneWidget);
    await type(tester, 'lamp');
    expect(find.text('1/3'), findsOneWidget);
    expect(find.textContaining('Paragraph 3,'), findsOneWidget);

    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
    expect(find.text('2/3'), findsOneWidget);
    expect(find.textContaining('Paragraph 24,'), findsOneWidget);

    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
    expect(find.text('3/3'), findsOneWidget);
    expect(find.textContaining('Nobody lit the Lamp'), findsOneWidget);

    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    expect(find.textContaining('Paragraph 3,'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('starts from the page being read', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 3,'), findsNothing);
    await openSearch(tester);
    await type(tester, 'lamp');
    expect(find.text('2/3'), findsOneWidget);
    expect(find.textContaining('Paragraph 24,'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('looking something up does not move the saved place', (
    tester,
  ) async {
    final prefs = await pump(tester);
    final before = prefs.getString('reader_position_book');
    await openSearch(tester);
    await type(tester, 'nobody');
    expect(find.textContaining('Nobody lit'), findsOneWidget);
    expect(prefs.getString('reader_position_book'), before);

    // Reading on from there does.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(prefs.getString('reader_position_book'), isNot(before));
    await unmount(tester);
  });

  testWidgets('a match is clear of the keyboard and the page keeps its lines', (
    tester,
  ) async {
    await pump(tester);
    // The last paragraph drawn on the first page.
    var last = 1;
    while (find.textContaining('Paragraph ${last + 1}').evaluate().isNotEmpty) {
      last++;
    }
    final top = drawn(tester, 'Paragraph 1 ').top;
    await openSearch(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await type(tester, 'paragraph $last');
    final match = drawn(tester, 'Paragraph $last');
    final bar = tester.getRect(find.byType(TextSearchBar));
    expect(bar.bottom, lessThanOrEqualTo(page.height - 280));
    expect(match.bottom, lessThan(bar.top));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(drawn(tester, 'Paragraph 1 ').top, top);
    expect(find.textContaining('Paragraph $last'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Ctrl+F opens it, typing turns no page, Back shuts it', (
    tester,
  ) async {
    await pump(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.byType(TextSearchBar), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 '), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TextSearchBar), findsNothing);
    expect(find.byType(ReaderView), findsOneWidget);
    // The page has the keys again.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 '), findsNothing);
    await unmount(tester);
  });
}
