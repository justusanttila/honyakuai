import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/domain/shelves.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppDatabase _memory() =>
    AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));

Future<void> _addBook(
  AppDatabase db,
  String id,
  String title,
  int series, {
  bool readAsIs = false,
}) => db
    .into(db.books)
    .insert(
      BooksCompanion.insert(
        id: id,
        title: title,
        translatedTitle: Value(title),
        language: 'ja',
        createdAt: DateTime(2026),
        lastAccessedAt: DateTime(2026),
        projectId: Value(series),
        readAsIs: Value(readAsIs),
      ),
    );

void main() {
  setUp(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  group('ShelvesDao', () {
    late AppDatabase db;
    setUp(() => db = _memory());
    tearDown(() => db.close());

    test('shelves keep their order; a name is one shelf', () async {
      final reading = await db.shelvesDao.createShelf('Reading');
      final toRead = await db.shelvesDao.createShelf('To read');
      expect(await db.shelvesDao.createShelf(' reading '), reading);
      expect(
        [for (final s in await db.shelvesDao.getShelves()) s.name],
        ['Reading', 'To read'],
      );
      await db.shelvesDao.reorder([toRead, reading]);
      expect(
        [for (final s in await db.shelvesDao.getShelves()) s.id],
        [toRead, reading],
      );
    });

    test('a series goes on several shelves and comes off them', () async {
      final series = await db.projectsDao.createProject('Saga');
      final reading = await db.shelvesDao.createShelf('Reading');
      final favourites = await db.shelvesDao.createShelf('Favourites');
      await db.shelvesDao.setShelves(series, {reading, favourites});
      expect(await db.shelvesDao.shelvesOf(series), {reading, favourites});
      await db.shelvesDao.setShelves(series, {favourites});
      expect(await db.shelvesDao.shelvesOf(series), {favourites});

      // Deleting a shelf leaves the series; deleting the series leaves the
      // shelf.
      await db.shelvesDao.setShelves(series, {reading, favourites});
      await db.shelvesDao.deleteShelf(favourites);
      expect(await db.shelvesDao.shelvesOf(series), {reading});
      await ProjectLibrary(db).deleteProject(series);
      expect(await db.select(db.shelfSeries).get(), isEmpty);
      expect(await db.shelvesDao.getShelves(), hasLength(1));
    });

    test('a book moved into a series of its own keeps its shelves', () async {
      final series = await db.projectsDao.createProject('Saga');
      await _addBook(db, 'a', 'A', series);
      await _addBook(db, 'b', 'B', series);
      final reading = await db.shelvesDao.createShelf('Reading');
      await db.shelvesDao.addToShelf(reading, series);
      final book = (await db.booksDao.getBook('b'))!;
      final own = await ProjectLibrary(db).moveToNewSeries(book, 'B');
      expect(await db.shelvesDao.shelvesOf(own), {reading});
    });

    test('seriesOnShelf keeps the order and only the shelf\'s', () {
      final now = DateTime(2026);
      final series = [
        for (var i = 1; i <= 3; i++)
          Project(id: i, name: 'S$i', createdAt: now),
      ];
      final shelf = Shelf(id: 7, name: 'Reading', position: 0, createdAt: now);
      expect(seriesOnShelf(series, null, const {}), series);
      expect(
        seriesOnShelf(series, shelf, {
          7: {3, 1},
        }).map((s) => s.id),
        [1, 3],
      );
      expect(seriesOnShelf(series, shelf, const {}), isEmpty);
    });
  });

  test('a database from before shelves gets them and read as is', () async {
    final tmp = await Directory.systemTemp.createTemp('shelves_upgrade');
    addTearDown(() => tmp.delete(recursive: true));
    final file = File('${tmp.path}/v23.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    final series = await first.projectsDao.createProject('Saga');
    await _addBook(first, 'book', 'Book', series);
    await first.close();

    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) {
            raw.execute('DROP TABLE shelf_series');
            raw.execute('DROP TABLE shelves');
            raw.execute('ALTER TABLE books DROP COLUMN read_as_is');
            raw.execute('PRAGMA user_version = 23');
          },
        ),
      ),
    );
    addTearDown(db.close);
    expect((await db.booksDao.getBook('book'))!.readAsIs, isFalse);
    final shelf = await db.shelvesDao.createShelf('Reading');
    await db.shelvesDao.addToShelf(shelf, series);
    expect(await db.shelvesDao.shelvesOf(series), {shelf});
  });

  testWidgets('the library groups by shelf, and asks the chat to sort', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = _memory();
    addTearDown(db.close);
    late int calm;
    await tester.runAsync(() async {
      final one = await db.projectsDao.createProject('One');
      final two = await db.projectsDao.createProject('Two');
      await _addBook(db, 'one', 'First Book', one);
      await _addBook(db, 'two', 'Second Book', two);
      calm = await db.shelvesDao.createShelf('Calm');
      final best = await db.shelvesDao.createShelf('Best');
      await db.shelvesDao.createShelf('Empty');
      await db.shelvesDao.addToShelf(calm, one);
      await db.shelvesDao.addToShelf(best, one);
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
    for (final covers in [false, true]) {
      await tester.tap(find.byKey(const Key('library-sort')));
      await settle();
      await tester.tap(
        find.byKey(Key(covers ? 'library-covers' : 'library-by-shelf')),
      );
      await settle();
      // On two shelves, so in both; an empty shelf has no section.
      expect(find.byKey(const ValueKey('library-book-one')), findsNWidgets(2));
      expect(find.byKey(const ValueKey('library-book-two')), findsOneWidget);
      expect(find.text('On no shelf'), findsOneWidget);
      expect(find.text('Empty'), findsNothing);
    }

    await tester.tap(find.byKey(Key('shelf-section-$calm')));
    await settle();
    expect(find.byKey(const ValueKey('library-book-one')), findsOneWidget);
    expect(prefs.getStringList(FoldedShelvesNotifier.key), ['$calm']);

    await tester.tap(find.byKey(const Key('shelf-sort-ai')));
    await settle();
    expect(
      find.widgetWithText(TextField, 'Sort my library onto shelves'),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('the library shows one shelf at a time', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = _memory();
    addTearDown(db.close);
    late int reading;
    await tester.runAsync(() async {
      final one = await db.projectsDao.createProject('One');
      final two = await db.projectsDao.createProject('Two');
      await _addBook(db, 'one', 'First Book', one);
      await _addBook(db, 'two', '二冊目', two, readAsIs: true);
      reading = await db.shelvesDao.createShelf('Reading');
      await db.shelvesDao.addToShelf(reading, two);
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
    expect(find.byKey(const ValueKey('library-book-one')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-book-two')), findsOneWidget);
    // A book read as is doesn't count translated chapters.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('library-book-two')),
        matching: find.textContaining('Read as is'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(Key('shelf-$reading')));
    await settle();
    expect(find.byKey(const ValueKey('library-book-one')), findsNothing);
    expect(find.byKey(const ValueKey('library-book-two')), findsOneWidget);
    expect(prefs.getInt(LibraryShelfNotifier.key), reading);

    // Putting the first book on the shelf from its menu shows it there.
    await tester.tap(find.byKey(const Key('shelf-all')));
    await settle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('library-book-one')),
        matching: find.byTooltip('Series options'),
      ),
    );
    await settle();
    await tester.tap(find.byKey(const Key('series-shelves')));
    await settle();
    await tester.tap(find.byKey(Key('shelf-check-$reading')));
    await tester.tap(find.byKey(const Key('shelves-save')));
    await settle();
    await tester.tap(find.byKey(Key('shelf-$reading')));
    await settle();
    expect(find.byKey(const ValueKey('library-book-one')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-book-two')), findsOneWidget);

    // A new shelf from the bar opens empty.
    await tester.tap(find.byKey(const Key('shelf-new')));
    await settle();
    await tester.tap(find.text('To read'));
    await settle();
    expect(find.textContaining('Nothing on "To read" yet'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
