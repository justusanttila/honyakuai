import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/languages.dart';
import 'package:honyakuai/core/navigation/top_page.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/books/presentation/book_details_jobs.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/translation/presentation/widgets/run_status_bar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers when the test says so.
class _Details extends BookDetailsService {
  _Details(super.db);

  final asked = <String>[];
  final _answers = <String, Completer<void>>{};

  @override
  Future<bool> refresh(String bookId) async => false;

  @override
  Future<void> translate(
    String bookId,
    AIService ai, {
    String targetLanguage = Languages.english,
    CancelToken? cancelToken,
  }) {
    asked.add(bookId);
    final answer = _answers[bookId] = Completer<void>();
    unawaited(
      cancelToken?.whenCancel.then((e) {
        if (!answer.isCompleted) answer.completeError(e);
      }),
    );
    return answer.future;
  }

  void finish(String bookId) => _answers[bookId]!.complete();
  void fail(String bookId, String why) =>
      _answers[bookId]!.completeError(StateError(why));
}

void main() {
  late AppDatabase db;
  late _Details details;
  late SharedPreferences prefs;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    details = _Details(db);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final project = await db.projectsDao.ensureProject();
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'a',
            title: '本',
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            projectId: Value(project),
            synopsis: const Value('あらすじ。'),
          ),
        );
  });

  final ai = AIService(apiKey: '', provider: AIProvider.fakeai, model: 'fake');
  late final overrides = [
    sharedPreferencesProvider.overrideWith((_) => prefs),
    databaseProvider.overrideWith((_) => db),
    aiServiceProvider.overrideWith((_) => ai),
    bookDetailsServiceProvider.overrideWith((_) => details),
  ];

  group('the jobs', () {
    late ProviderContainer container;
    setUp(() => container = ProviderContainer(overrides: overrides));
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    BookDetailsJobs jobs() => container.read(bookDetailsJobsProvider.notifier);
    BookDetailsJob? job(String id) =>
        container.read(bookDetailsJobProvider(id));

    test('a book is asked for once, and books go one after another', () async {
      expect(jobs().start('a', title: 'A'), isTrue);
      expect(jobs().start('a', title: 'A'), isFalse);
      expect(jobs().start('b', title: 'B'), isTrue);
      await pumpEventQueue();
      expect(details.asked, ['a']);
      expect(job('a')!.stage, BookDetailsStage.running);
      expect(job('b')!.stage, BookDetailsStage.waiting);

      details.finish('a');
      await pumpEventQueue();
      expect(job('a'), isNull);
      expect(details.asked, ['a', 'b']);
      details.finish('b');
      await pumpEventQueue();
      expect(container.read(bookDetailsJobsProvider), isEmpty);
    });

    test('a failure stays with its reason until it is tried again', () async {
      jobs().start('a', title: 'A');
      await pumpEventQueue();
      details.fail('a', 'No credit left');
      await pumpEventQueue();
      expect(job('a')!.stage, BookDetailsStage.failed);
      expect(job('a')!.error, 'No credit left');

      expect(jobs().start('a', title: 'A'), isTrue);
      await pumpEventQueue();
      expect(job('a')!.error, isNull);
      details.finish('a');
      await pumpEventQueue();
      expect(job('a'), isNull);
    });

    test('stopping ends the running one and starts no other', () async {
      jobs()
        ..start('a', title: 'A')
        ..start('b', title: 'B');
      await pumpEventQueue();
      await jobs().stopAll();
      expect(details.asked, ['a']);
      expect(container.read(bookDetailsJobsProvider), isEmpty);
    });
  });

  testWidgets('the book page opened again shows the translation going on, and '
      'the bottom bar says so everywhere', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [appTopPage],
          builder: (context, child) => RunBarHost(child: child!),
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
    void open() => appNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const BookScreen(bookId: 'a')),
    );
    final button = find.byKey(const Key('translate-details'));
    final bar = find.byKey(const Key('details-status-bar'));

    open();
    await settle();
    expect(bar, findsNothing);
    await tester.tap(button);
    await settle();
    expect(details.asked, ['a']);

    appNavigatorKey.currentState!.pop();
    await settle();
    expect(find.text('home'), findsOneWidget);
    expect(bar, findsOneWidget);

    open();
    await settle();
    expect(find.text('Translating book details…'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    await tester.tap(button, warnIfMissed: false);
    await settle();
    expect(details.asked, ['a']);

    details.fail('a', 'No credit left');
    await settle();
    expect(bar, findsNothing);
    expect(find.text('Not translated: No credit left'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await db.close();
    });
  });
}
