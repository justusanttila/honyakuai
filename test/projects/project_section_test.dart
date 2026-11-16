import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/project_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/projects/presentation/project_controller.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/file_input_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    BookPaths.clear();
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);
    await tester.runAsync(() async {
      final first = await db.projectsDao.ensureProject();
      final second = await db.projectsDao.createProject('Slime series');
      final library = ProjectLibrary(db);
      await library.addOrOpenFile(projectId: first, path: '/b/knight 1.epub');
      await library.addOrOpenFile(projectId: first, path: '/b/knight 2.epub');
      await library.addOrOpenFile(projectId: second, path: '/b/slime 1.epub');
      await container.read(projectControllerProvider).start();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: FileInputSection()),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('shows the open project\'s books and opens the one tapped', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('My books'), findsOneWidget);
    expect(find.text('knight 1'), findsOneWidget);
    expect(find.text('knight 2'), findsOneWidget);
    expect(find.text('slime 1'), findsNothing);

    await tester.tap(find.text('knight 2'));
    await settle(tester);
    expect(container.read(epubPathProvider), '/b/knight 2.epub');
  });

  testWidgets('switching project shows its books and opens its last book', (
    tester,
  ) async {
    await pump(tester);

    await tester.tap(find.byKey(const Key('project-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slime series').last);
    await settle(tester);

    expect(find.text('slime 1'), findsOneWidget);
    expect(find.text('knight 1'), findsNothing);
    expect(container.read(epubPathProvider), '/b/slime 1.epub');
    final second = (await tester.runAsync(db.projectsDao.getProjects))!.last;
    expect(container.read(currentProjectIdProvider), second.id);
  });

  testWidgets('a new project starts empty and is opened', (tester) async {
    await pump(tester);

    await tester.tap(find.byTooltip('Project options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New project…'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('project-name-field')),
      'Dragon series',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);

    expect(find.text('Dragon series'), findsOneWidget);
    expect(
      find.text('No books in this project yet. Add the first one below.'),
      findsOneWidget,
    );
    expect(container.read(epubPathProvider), isNull);
  });

  testWidgets('books and projects can be opened while a translation runs, '
      'but the running book can\'t be deleted', (tester) async {
    await pump(tester);
    final running = bookIdForPath('/b/knight 1.epub');
    container.read(isTranslatingProvider.notifier).state = true;
    container.read(activeRunProvider.notifier).state = ActiveRun(
      bookId: running,
      epubPath: '/b/knight 1.epub',
    );
    await settle(tester);
    // The running book shows a spinner, which never settles.

    await tester.tap(find.text('knight 2'));
    await settle(tester);
    expect(container.read(epubPathProvider), '/b/knight 2.epub');

    // The running book's menu offers no delete or move.
    await tester.tap(find.byTooltip('Book options').first);
    await tester.pump(const Duration(milliseconds: 400));
    final delete = tester.widget<PopupMenuItem<Object>>(
      find.ancestor(
        of: find.text('Delete book data…'),
        matching: find.byType(PopupMenuItem<Object>),
      ),
    );
    expect(delete.enabled, isFalse);
    await tester.tapAt(Offset.zero);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byKey(const Key('project-dropdown')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Slime series').last);
    await settle(tester);
    expect(container.read(epubPathProvider), '/b/slime 1.epub');
  });
}
