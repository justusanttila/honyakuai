import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('library → book page → Review tab and back', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      final series = await db.projectsDao.createProject('Series A');
      await db.projectsDao.createProject('Empty series');
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: 'book',
              title: '本',
              translatedTitle: const Value('The Book'),
              language: 'ja',
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
              projectId: Value(series),
              inputStyle: const Value('epub'),
              synopsis: const Value('あらすじ'),
              translatedSynopsis: const Value('A synopsis.'),
            ),
          );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: LibraryScreen()),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await settle();
    // A series of one book shows as that book.
    expect(find.text('Series A'), findsNothing);
    expect(find.text('The Book'), findsWidgets);
    expect(find.text('Empty series'), findsOneWidget);
    expect(find.byKey(const Key('library-last-read')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-book-book')));
    await settle();
    expect(find.byType(BookScreen), findsOneWidget);
    expect(find.text('A synopsis.'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(BookScreen)),
    );
    expect(container.read(currentBookIdProvider), 'book');

    await tester.tap(find.byKey(const Key('book-review')));
    await settle();
    expect(find.byType(TranslationScreen), findsOneWidget);
    final tabs = DefaultTabController.of(
      tester.element(find.text('Review').first),
    );
    expect(tabs.index, 1);

    // Back to the book page, then the library.
    await tester.pageBack();
    await settle();
    expect(find.byType(TranslationScreen), findsNothing);
    expect(find.byType(BookScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Library'));
    await settle();
    expect(find.byType(BookScreen), findsNothing);
    expect(find.byType(LibraryScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
