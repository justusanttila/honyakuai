import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:honyakuai/features/translation/presentation/widgets/work_panes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: TranslationScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  test('views give way to newer ones when they no longer fit', () {
    expect(fittingPanes([0, 1, 2], 2000), [0, 1, 2]);
    // Review and the assistant fit; Translate, the oldest, gives way.
    expect(fittingPanes([0, 1, 2], 1100), [1, 2]);
    expect(fittingPanes([2, 0], 1100), [0, 2]);
    expect(fittingPanes([1], 300), [1]);
  });

  testWidgets('a wide window opens and closes views side by side', (
    tester,
  ) async {
    await pump(tester, const Size(1600, 900));
    expect(find.byType(TabBar), findsNothing);
    expect(find.byType(WorkPanes), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-1')), findsNothing);

    await tester.tap(find.byKey(const Key('pane-tab-1')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-1')), findsOneWidget);
    expect(prefs.getString('open_panes'), '0,1');

    // All three fit 1600 px.
    await tester.tap(find.byKey(const Key('pane-tab-2')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-0')), findsOneWidget);

    // A tap on an open view closes it.
    await tester.tap(find.byKey(const Key('pane-tab-0')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-0')), findsNothing);
    expect(prefs.getString('open_panes'), '1,2');

    // The last one stays.
    await tester.tap(find.byKey(const Key('pane-tab-1')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('pane-tab-2')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-2')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('opening a view that does not fit closes the oldest', (
    tester,
  ) async {
    await pump(tester, const Size(1200, 900));
    await tester.tap(find.byKey(const Key('pane-tab-1')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('pane-tab-2')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const ValueKey('pane-0')), findsNothing);
    expect(find.byKey(const ValueKey('pane-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('pane-2')), findsOneWidget);
    expect(prefs.getString('open_panes'), '1,2');
    await unmount(tester);
  });

  test("widths follow the weights but keep each view's minimum", () {
    expect(paneWidths([0, 1], [600, 560, 400], 1160), [600, 560]);
    expect(paneWidths([0, 1], [900, 300, 400], 1200), [640, 560]);
  });

  testWidgets('dragging the line between views resizes them and is '
      'remembered', (tester) async {
    await pump(tester, const Size(1600, 900));
    await tester.tap(find.byKey(const Key('pane-tab-1')));
    await tester.pump(const Duration(milliseconds: 100));
    final before = tester.getSize(find.byKey(const ValueKey('pane-0'))).width;

    final line = find.byKey(const ValueKey('pane-line-0'));
    final gesture = await tester.startGesture(tester.getCenter(line));
    await gesture.moveBy(const Offset(120, 0));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('pane-0'))).width,
      closeTo(before + 120, 1),
    );
    // Nothing is saved until the line is let go.
    expect(prefs.getString('pane_widths'), isNull);
    await gesture.up();
    await tester.pump();
    expect(prefs.getString('pane_widths'), isNotNull);

    // A view never shrinks under its minimum.
    final again = await tester.startGesture(tester.getCenter(line));
    await again.moveBy(const Offset(1000, 0));
    await again.up();
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('pane-1'))).width,
      closeTo(paneMinWidths[1], 1),
    );
    await unmount(tester);
  });

  testWidgets('Ctrl+2 and Ctrl+3 open and close views like their tabs', (
    tester,
  ) async {
    await pump(tester, const Size(1600, 900));
    Future<void> ctrl(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(milliseconds: 100));
    }

    await ctrl(LogicalKeyboardKey.digit2);
    expect(find.byKey(const ValueKey('pane-1')), findsOneWidget);
    await ctrl(LogicalKeyboardKey.digit3);
    expect(find.byKey(const ValueKey('pane-2')), findsOneWidget);
    await ctrl(LogicalKeyboardKey.digit1);
    expect(find.byKey(const ValueKey('pane-0')), findsNothing);
    await unmount(tester);
  });

  testWidgets('Ctrl+2 switches tabs on a narrower window', (tester) async {
    await pump(tester, const Size(800, 900));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final context = tester.element(find.byType(TabBar));
    expect(DefaultTabController.of(context).index, 1);
    await unmount(tester);
  });

  testWidgets('the book screen has an Assistant tab and no reader or queue '
      'buttons', (tester) async {
    await pump(tester, const Size(360, 640));
    expect(find.widgetWithText(Tab, 'Translate'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Review'), findsOneWidget);
    expect(find.widgetWithText(Tab, 'Assistant'), findsOneWidget);
    expect(find.byTooltip('Read'), findsNothing);
    expect(find.byTooltip('Translation queue'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a phone keeps tabs', (tester) async {
    await pump(tester, const Size(360, 640));
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(WorkPanes), findsNothing);
    await unmount(tester);
  });
}
