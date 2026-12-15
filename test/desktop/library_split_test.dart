import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/translation/presentation/widgets/novel_search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> seedBook(AppDatabase db) async {
    final project = await db.projectsDao.ensureProject();
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'book',
            title: '灯守りの少女',
            translatedTitle: const Value('The Lantern Keeper'),
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            projectId: Value(project),
            inputStyle: const Value('epub'),
            totalChapters: const Value(24),
          ),
        );
  }

  late SharedPreferences prefs;

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await seedBook(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: LibraryScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('a wide library opens books and Find a novel beside the list', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    expect(find.byKey(const Key('library-empty-pane')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-book-book')));
    await settle(tester);
    // The page shows beside the list, on the same route.
    expect(find.byType(BookScreen), findsOneWidget);
    expect(find.byType(LibraryScreen), findsOneWidget);
    expect(find.byKey(const Key('library-empty-pane')), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    // Reading and translating sit side by side.
    expect(find.byKey(const Key('book-actions-row')), findsOneWidget);

    await tester.tap(find.byKey(const Key('find-novel-button')));
    await settle(tester);
    expect(find.byType(NovelSearchPage), findsOneWidget);
    expect(find.byType(BookScreen), findsNothing);
    expect(find.byType(LibraryScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a narrowed window opens the shown book as a page', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    await tester.tap(find.byKey(const ValueKey('library-book-book')));
    await settle(tester);

    tester.view.physicalSize = const Size(800, 900);
    await settle(tester);
    expect(find.byType(BookScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a narrow library opens books as pages', (tester) async {
    await pump(tester, const Size(800, 900));
    await tester.tap(find.byKey(const ValueKey('library-book-book')));
    await settle(tester);
    expect(find.byType(BookScreen), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the line beside the library list drags and is remembered', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    final list = find.byKey(const ValueKey('library-book-book'));
    final before = tester.getTopRight(find.byType(Scaffold).at(1)).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('library-line'))),
    );
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(list, findsOneWidget);
    expect(
      tester.getTopRight(find.byType(Scaffold).at(1)).dx,
      closeTo(before + 100, 1),
    );
    expect(prefs.getDouble('library_list_width'), closeTo(before + 100, 1));
    await unmount(tester);
  });

  testWidgets('Ctrl+F searches the library and Escape closes it', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'lantern',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'dragon',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsNothing);
    expect(find.textContaining('No book or series matches'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const Key('library-search-field')), findsNothing);
    expect(find.byKey(const ValueKey('library-book-book')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the library can show covers, and a right click opens a '
      "book's menu", (tester) async {
    await pump(tester, const Size(1400, 900));
    await tester.tap(find.byKey(const Key('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-covers')));
    await tester.pumpAndSettle();
    expect(prefs.getBool('library_covers'), isTrue);
    final tile = find.byKey(const ValueKey('library-book-book'));
    // The list is about 430 px wide: three covers a row.
    expect(tester.getSize(tile).width, inInclusiveRange(120, 150));

    await tester.tap(tile, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Read'), findsOneWidget);
    expect(find.text('Shelves…'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.byType(BookScreen), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a phone searches the library from its top bar', (tester) async {
    await pump(tester, const Size(360, 740));
    await tester.tap(find.byKey(const Key('library-search')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'dragon',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsNothing);
    await tester.tap(find.byKey(const Key('library-search-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('a desktop window with room keeps the search field open', (
    tester,
  ) async {
    await pump(tester, const Size(700, 900));
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);
    expect(find.byKey(const Key('library-search')), findsNothing);
    expect(find.byKey(const Key('library-search-close')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'dragon',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsNothing);
    // The X empties the field; the field stays.
    await tester.tap(find.byKey(const Key('library-search-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('library-book-book')), findsOneWidget);
    expect(find.byKey(const Key('library-search-field')), findsOneWidget);
    expect(find.text('dragon'), findsNothing);
    await unmount(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('a phone shows three covers a row', (tester) async {
    await pump(tester, const Size(360, 740));
    await tester.tap(find.byKey(const Key('library-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library-covers')));
    await tester.pumpAndSettle();
    final width = tester
        .getSize(find.byKey(const ValueKey('library-book-book')))
        .width;
    // 360 less the list's padding, shared by three with 12 px gaps.
    expect(width * 3 + 24, lessThanOrEqualTo(360 - 16));
    expect(width, greaterThan(90));
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
