import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/domain/library_order.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/reader/presentation/reader_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

Book _book(String id, String title, int? project, DateTime added) => Book(
  id: id,
  title: title,
  translatedTitle: title,
  language: 'ja',
  readAsIs: false,
  createdAt: added,
  lastAccessedAt: added,
  projectId: project,
  inputStyle: 'epub',
);

Project _project(int id, String name) =>
    Project(id: id, name: name, createdAt: DateTime(2026));

void main() {
  final projects = [
    _project(1, 'Zeta series'),
    _project(2, 'unused name'),
    _project(3, 'Empty'),
    _project(4, 'alpha series'),
  ];
  final byProject = <int?, List<Book>>{
    1: [
      _book('z1', 'Zeta 1', 1, DateTime(2026, 1, 1)),
      _book('z2', 'Zeta 2', 1, DateTime(2026, 1, 2)),
    ],
    2: [_book('m', 'Middle Book', 2, DateTime(2026, 3, 1))],
    4: [_book('a', 'Alpha 1', 4, DateTime(2026, 2, 1))],
  };

  test('recently read: reading time wins over adding time', () {
    final order = orderSeries(projects, byProject, LibrarySort.recent, {
      'z1': DateTime(2026, 5, 1),
    });
    expect(order.map((p) => p.id), [1, 2, 4, 3]);
    final noReading = orderSeries(
      projects,
      byProject,
      LibrarySort.recent,
      const {},
    );
    expect(noReading.map((p) => p.id), [2, 4, 1, 3]);
  });

  test('recently read: opening a book does not move it', () {
    final opened = {
      ...byProject,
      1: [
        byProject[1]!.first,
        byProject[1]!.last.copyWith(lastAccessedAt: DateTime(2026, 6)),
      ],
    };
    final order = orderSeries(projects, opened, LibrarySort.recent, const {});
    expect(order.map((p) => p.id), [2, 4, 1, 3]);
  });

  test('title: by shown name, ignoring case; one-book series by book', () {
    final order = orderSeries(projects, byProject, LibrarySort.title, {
      'z1': DateTime(2026, 5, 1),
    });
    // "alpha series", "Middle Book" (its one book), "Zeta series", then the
    // empty series.
    expect(order.map((p) => p.id), [4, 2, 1, 3]);
  });

  test('last read book prefers reading time', () {
    final books = byProject.values.expand((b) => b).toList();
    expect(lastReadBook(books, const {})!.id, 'm');
    expect(lastReadBook(books, {'a': DateTime(2026, 4, 1)})!.id, 'a');
  });

  test('opening another book later keeps the one read as last read', () {
    final books = byProject.values.expand((b) => b).toList();
    // Middle Book was opened in March, after Zeta 1 was last read in
    // January: Zeta 1 stays the book being read.
    expect(lastReadBook(books, {'z1': DateTime(2026, 1, 5)})!.id, 'z1');
  });

  test('sort choice and reading times are kept in prefs', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final sort = LibrarySortNotifier(prefs);
    expect(sort.state, LibrarySort.recent);
    sort.set(LibrarySort.title);
    expect(LibrarySortNotifier(prefs).state, LibrarySort.title);

    var now = DateTime(2026, 6, 1, 12);
    final read = LastReadNotifier(prefs, clock: () => now);
    read.markRead('b');
    expect(LastReadNotifier(prefs).state['b'], now);
    final first = now;
    now = now.add(const Duration(seconds: 2));
    read.markRead('b');
    expect(read.state['b'], first);
    now = now.add(const Duration(minutes: 1));
    read.markRead('b');
    expect(read.state['b'], now);
  });

  test('turning a page stamps the book as read; opening it does not', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final position = container.read(readerPositionProvider('b').notifier);
    // The reader keeps the page a new book opens on.
    position.save(const ReaderPosition('c1', 0, 0));
    expect(container.read(lastReadProvider), isNot(contains('b')));
    position.save(const ReaderPosition('c1', 2, 0));
    expect(container.read(lastReadProvider), contains('b'));
  });

  testWidgets('sort menu switches the library to titles', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await tester.runAsync(() async {
      for (final (title, added) in [
        ('Banana', DateTime(2026, 3)),
        ('apple', DateTime(2026, 1)),
        ('Cherry', DateTime(2026, 2)),
      ]) {
        final series = await db.projectsDao.createProject(title);
        await db
            .into(db.books)
            .insert(
              BooksCompanion.insert(
                id: title,
                title: title,
                translatedTitle: Value(title),
                language: 'ja',
                createdAt: added,
                lastAccessedAt: DateTime(2026, 6),
                projectId: Value(series),
                inputStyle: const Value('epub'),
              ),
            );
      }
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

    double top(String id) =>
        tester.getTopLeft(find.byKey(ValueKey('library-book-$id'))).dy;

    await settle();
    expect(top('Banana'), lessThan(top('Cherry')));
    expect(top('Cherry'), lessThan(top('apple')));

    await tester.tap(find.byKey(const Key('library-sort')));
    await settle();
    await tester.tap(find.byKey(const Key('library-sort-title')));
    await settle();
    expect(top('apple'), lessThan(top('Banana')));
    expect(top('Banana'), lessThan(top('Cherry')));
    expect(prefs.getString('library_sort'), 'title');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(db.close);
  });
}
