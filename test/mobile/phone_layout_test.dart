import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/settings/presentation/screens/settings_screen.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/screens/translation_screen.dart';
import 'package:honyakuai/features/translation/presentation/widgets/syosetu_import_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A small phone in portrait. Layout overflows fail these tests, since the
/// framework reports them as errors.
const phone = Size(360, 640);

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    Future<void> Function(AppDatabase db)? seed,
  }) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    if (seed != null) await seed(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  // Drift closes a watched query on a zero-length timer, so the tree is
  // taken down and that timer run before the test ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('the translate screen fits a phone', (tester) async {
    await pump(tester, const TranslationScreen());
    expect(find.text('Start translation'), findsOneWidget);
    await unmount(tester);
  });

  Future<void> seedBook(AppDatabase db) async {
    final project = await db.projectsDao.ensureProject();
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'book',
            title: '転生したらとても長いタイトルの小説の主人公だった件について',
            translatedTitle: const Value(
              'I Was Reincarnated as the Hero of a Novel With a Very Long Title',
            ),
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            projectId: Value(project),
            inputStyle: const Value('epub'),
            synopsis: Value('あらすじ。' * 80),
            tags: const Value('["異世界転生","ファンタジー","主人公最強","ざまぁ"]'),
            totalChapters: const Value(240),
            storyStatus: const Value('ongoing'),
          ),
        );
  }

  testWidgets('the library fits a phone', (tester) async {
    await pump(tester, const LibraryScreen(), seed: seedBook);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Import'), findsOneWidget);
    expect(find.textContaining('I Was Reincarnated'), findsWidgets);
    expect(find.text('Continue reading'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a book page fits a phone', (tester) async {
    await pump(tester, const BookScreen(bookId: 'book'), seed: seedBook);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('I Was Reincarnated'), findsWidgets);
    expect(find.text('240 chapters in all'), findsOneWidget);
    expect(find.text('Start reading'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 100));
    // The whole synopsis shows, with no More button.
    expect(find.text('More'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Details and titles'), findsOneWidget);
    expect(find.text('主人公最強'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the Syosetu import dialog fits a phone', (tester) async {
    await pump(tester, const LibraryScreen());
    await tester.tap(find.text('Import'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SyosetuImportDialog), findsOneWidget);
    // The book file side of the import screen fits too.
    await tester.tap(find.text('Book file'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Choose file…'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the run bar and the queue fit a phone', (tester) async {
    await pump(tester, const TranslationScreen(), seed: seedBook);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TranslationScreen)),
    );
    container.read(activeRunProvider.notifier).state = ActiveRun(
      bookId: 'other',
      epubPath: '/b/other.epub',
      title: 'A rather long translated title of another book in the series',
    );
    final queue = container.read(translationQueueProvider.notifier);
    queue.pause();
    await tester.runAsync(() => queue.add(bookId: 'book'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.textContaining('Preparing A rather long translated title'),
      findsWidgets,
    );
    // The queue shows in the Translate tab's run panel, not the top bar.
    expect(find.byTooltip('Translation queue'), findsNothing);
    expect(find.text('Queue paused: 1 book waiting'), findsOneWidget);

    await tester.tap(find.text('Show queue'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Translation queue'), findsOneWidget);
    expect(find.text('Paused, 1 waiting.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the settings screen fits a phone', (tester) async {
    await pump(tester, const SettingsScreen());
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await unmount(tester);
  });
}
