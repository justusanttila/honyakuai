import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/books/domain/book_titles.dart';
import 'package:honyakuai/features/books/presentation/book_titles_jobs.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';

mpa.ToolTurn _titles(Map<String, String> titles) => mpa.ToolTurn(
  toolCalls: [
    mpa.ToolCall(id: 't', name: 'submit_titles', arguments: {'titles': titles}),
  ],
);

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> add(
    String id,
    String title, {
    String? translated,
    String language = 'ja',
    bool readAsIs = false,
    String? synopsis,
  }) async {
    final series = await db.projectsDao.createProject(title);
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: id,
            title: title,
            language: language,
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            projectId: Value(series),
            translatedTitle: Value(translated),
            readAsIs: Value(readAsIs),
            synopsis: Value(synopsis),
          ),
        );
  }

  Future<Map<String, String?>> titles() async => {
    for (final b in await db.booksDao.getAllBooks()) b.id: b.translatedTitle,
  };

  ProviderContainer containerWith(QueueBackend backend) {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWith((_) => prefs),
        databaseProvider.overrideWith((_) => db),
        aiServiceProvider.overrideWith(
          (_) => AIService(
            apiKey: 'k',
            provider: AIProvider.openai,
            model: 'm',
            backend: backend,
          ),
        ),
      ],
    );
    return container;
  }

  test('only a title the reader can\'t read needs one', () async {
    await add('ja', '薬屋のひとりごと');
    await add('latin', 'Re:Monster');
    await add('done', '本', translated: 'Book');
    await add('asIs', '本', readAsIs: true);
    await add('en', 'A Book', language: 'en');
    await add('de', 'Ein Buch', language: 'de');
    final needing = {
      for (final b in await db.booksDao.getAllBooks())
        if (titleNeedsTranslation(b, 'en')) b.id,
    };
    expect(needing, {'ja', 'de'});
    await db.close();
  });

  test('books go many to a request; a title written meanwhile stays, and one '
      'left in Japanese is reported', () async {
    for (var i = 0; i < 22; i++) {
      await add('b$i', '物語$i', synopsis: i == 0 ? 'ユキが旅に出る。' : null);
    }
    final backend = QueueBackend([
      _titles({
        for (var i = 1; i <= 20; i++) '$i': i == 3 ? '物語2' : 'Story ${i - 1}',
      }),
      _titles({'1': 'Story 20', '2': 'Story 21'}),
    ])..hold = Completer<void>();
    final container = containerWith(backend);
    final notifier = container.read(bookTitlesProvider.notifier);

    final done = notifier.translate([for (var i = 0; i < 22; i++) 'b$i']);
    unawaited(notifier.translate(['b0']));
    expect(container.read(bookTitlesProvider).busy, isTrue);
    expect(container.read(bookTitlesProvider).total, 22);
    while (backend.requests.isEmpty) {
      await pumpEventQueue();
    }
    expect(backend.requests.single.last.content, contains('ユキが旅に出る。'));
    await db.booksDao.setTranslatedTitle('b1', 'Mine');
    backend.hold!.complete();
    await done;

    expect(backend.requests, hasLength(2));
    final now = await titles();
    expect(now['b0'], 'Story 0');
    expect(now['b1'], 'Mine');
    expect(now['b2'], isNull);
    expect(now['b21'], 'Story 21');
    // A series of one book follows its title.
    final book = (await db.booksDao.getBook('b0'))!;
    expect((await db.projectsDao.getProject(book.projectId!))!.name, 'Story 0');
    final state = container.read(bookTitlesProvider);
    expect(state.busy, isFalse);
    expect(state.error, contains('1 book'));
    container.dispose();
    await db.close();
  });

  test('a new book gets its title only when the switch asks for it', () async {
    await add('a', '物語');
    final backend = QueueBackend([
      _titles({'1': 'Story'}),
    ]);
    final container = containerWith(backend);
    final notifier = container.read(bookTitlesProvider.notifier);
    notifier.onBookAdded('a');
    expect(container.read(bookTitlesProvider).busy, isFalse);
    container.read(translateNewTitlesProvider.notifier).set(true);
    notifier.onBookAdded('a');
    await notifier.translate(const []);
    expect((await titles())['a'], 'Story');
    container.dispose();
    await db.close();
  });

  testWidgets('the library offers to translate titles until every book has '
      'one', (tester) async {
    await tester.runAsync(() => add('a', '物語'));
    final backend = QueueBackend([
      _titles({'1': 'Story'}),
    ]);
    final container = containerWith(backend);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: LibraryScreen()),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    expect(find.text('Translate titles (1)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('translate-titles')));
    await settle();
    expect(find.byKey(const Key('translate-titles')), findsNothing);
    expect(find.text('Story'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(Duration.zero);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await db.close();
    });
  });
}
