import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:honyakuai/features/translation/presentation/widgets/side_pane.dart';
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

  testWidgets('a wide window opens a second view beside the tabs', (
    tester,
  ) async {
    await pump(tester, const Size(1600, 900));
    expect(find.byType(SidePane), findsNothing);

    await tester.tap(find.byTooltip('Side by side'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SidePane), findsOneWidget);
    // Translate is on the left, so the pane starts on Review.
    final pane = find.byType(SidePane);
    final segments = tester.widget<SegmentedButton<int>>(
      find.descendant(of: pane, matching: find.byType(SegmentedButton<int>)),
    );
    expect(segments.selected, {1});
    expect(prefs.getInt('side_pane_view'), 1);

    await tester.tap(
      find.descendant(of: pane, matching: find.text('Translate')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(prefs.getInt('side_pane_view'), 0);

    await tester.tap(find.byTooltip('Close side pane').last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SidePane), findsNothing);
    expect(prefs.getInt('side_pane_view'), isNull);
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

  testWidgets('a phone has no side pane', (tester) async {
    await pump(tester, const Size(360, 640));
    expect(find.byTooltip('Side by side'), findsNothing);
    expect(find.byType(SidePane), findsNothing);
    await unmount(tester);
  });
}
