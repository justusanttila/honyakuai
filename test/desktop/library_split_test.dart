import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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

  Future<void> pump(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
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
}
