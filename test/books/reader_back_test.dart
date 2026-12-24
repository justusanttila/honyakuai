import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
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
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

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

  testWidgets('Back leaves the reader after a jump to another chapter, also '
      'when it was opened by two taps', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      final series = await db.projectsDao.createProject('Series A');
      await db.seedBook('book', projectId: series);
      for (var i = 0; i < 6; i++) {
        await db.seedChapter('book', i, [
          ('文。', 'Text $i.'),
        ], translatedTitle: 'Title $i');
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: BookScreen(bookId: 'book')),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await settle();
    // The second tap comes while the first is still opening the book.
    await tester.tap(find.byKey(const Key('book-read')));
    await tester.tap(find.byKey(const Key('book-read')));
    await settle();
    expect(find.byType(ReaderView, skipOffstage: false), findsOneWidget);
    await tester.tapAt(const Offset(200, 400));
    await settle();
    await tester.tap(find.byTooltip('Contents'));
    await settle();
    await tester.tap(find.textContaining('Title 4').last);
    await settle();
    expect(find.textContaining('Text 4'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle();
    expect(find.byType(ReaderView, skipOffstage: false), findsNothing);
    expect(find.byType(BookScreen), findsOneWidget);
    expect(find.text('Continue reading'), findsOneWidget);

    // While a book takes a moment to open, its button says so and takes no taps.
    FilledButton button() => tester.widget(
      find.descendant(
        of: find.byKey(const Key('book-read')),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(button().onPressed, isNotNull);
    final opening = ProviderScope.containerOf(
      tester.element(find.byType(BookScreen)),
    ).read(openingReaderProvider.notifier);
    opening.state = 'book';
    await tester.pump();
    expect(find.text('Opening…'), findsOneWidget);
    expect(button().onPressed, isNull);
    opening.state = null;
    await tester.pump();
    expect(button().onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
