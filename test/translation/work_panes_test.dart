import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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
