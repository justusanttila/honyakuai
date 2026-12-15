import 'dart:async';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_navigation.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Review opened from the reader goes back to the reader', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      final series = await db.projectsDao.createProject('Series A');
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
    await tester.tap(find.byKey(const ValueKey('library-book-book')));
    await settle();
    expect(find.byType(BookScreen), findsOneWidget);

    // A stand-in for the reader, under the reader's route name.
    Navigator.of(tester.element(find.byType(BookScreen))).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: BookRoutes.read('book')),
        builder: (_) => const Scaffold(body: Text('Reader stand-in')),
      ),
    );
    await settle();

    unawaited(
      BookRoutes.openWork(
        tester.element(find.text('Reader stand-in')),
        'book',
        tab: 1,
      ),
    );
    await settle();
    expect(find.byType(TranslationScreen), findsOneWidget);

    // Back comes to the reader, still open, then the book page.
    await tester.pageBack();
    await settle();
    expect(find.byType(TranslationScreen), findsNothing);
    expect(find.text('Reader stand-in'), findsOneWidget);
    Navigator.of(tester.element(find.text('Reader stand-in'))).pop();
    await settle();
    expect(find.byType(BookScreen), findsOneWidget);

    // From the book page, Translate still goes over the page.
    await tester.tap(find.byKey(const Key('book-translate')));
    await settle();
    expect(find.byType(TranslationScreen), findsOneWidget);
    await tester.pageBack();
    await settle();
    expect(find.byType(BookScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
