import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/navigation/top_page.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/book_file_drop.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const Scaffold(body: SizedBox()),
        ),
      ),
    );
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('a dropped EPUB opens Import on Book file with it chosen', (
    tester,
  ) async {
    await pump(tester);
    bookFileDropped(['/home/me/notes.txt.bak', '/home/me/灯守り.epub']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('import-dropped-name')), findsOneWidget);
    expect(find.text('灯守り.epub'), findsOneWidget);
    expect(find.byKey(const Key('import-dropped-file')), findsOneWidget);

    // A saved web page is no book file: web novels come from their link.
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 300));
    bookFileDropped(['/home/me/n1234ab.html']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('import-dropped-name')), findsNothing);
    expect(
      find.textContaining('n1234ab.html is not a book file'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });

  testWidgets('a file the app cannot read says so', (tester) async {
    await pump(tester);
    bookFileDropped(['/home/me/cover.png']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('import-dropped-name')), findsNothing);
    expect(find.textContaining('cover.png is not a book file'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await unmount(tester);
  });
}
