import 'dart:async';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/reader/presentation/selection_panel.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/presentation/widgets/ask_panel.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

/// Streams one queued answer per request, a few characters at a time.
class _TextBackend implements mpa.AiService {
  _TextBackend(this.answers);

  final List<String> answers;
  final List<List<mpa.ChatMessage>> requests = [];

  @override
  bool get supportsTools => false;

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async* {
    requests.add(switch (context) {
      mpa.MessagesContext(:final messages) => List.of(messages),
    });
    final answer = answers.removeAt(0);
    for (var i = 0; i < answer.length; i += 5) {
      yield mpa.StreamingChunk.text(
        answer.substring(i, (i + 5).clamp(0, answer.length)),
      );
    }
  }

  @override
  Future<String> generateText(
    mpa.AIContextResult context, {
    required String model,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async => '';

  @override
  Future<List<String>> fetchModels() async => const [];

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => throw UnimplementedError();
}

void main() {
  testWidgets('streams the explanation and answers a follow-up', (
    tester,
  ) async {
    final backend = _TextBackend([
      '**魔王** (maou) literally means demon king.',
      'Maou would keep the Japanese flavour.',
    ]);
    final ai = AIService(
      apiKey: 'x',
      provider: AIProvider.anthropic,
      model: 'test',
      backend: backend,
    );
    final doc = paired('魔王が来た。', 'The Demon King came.');
    final explain = ExplainContext.fromDocument(
      doc,
      first: 1,
      selection: 'Demon King',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskPanel(
            bookId: 'book',
            passage: explain,
            explainer: PassageExplainer(ai: ai, context: explain),
            onBack: () {},
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('“Demon King”'), findsOneWidget);
    expect(find.text('魔王が来た。'), findsOneWidget);
    expect(find.textContaining('literally means demon king'), findsOneWidget);
    expect(backend.requests.single.last.content, contains('JA: 魔王が来た。'));

    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Why not Maou?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Why not Maou?'), findsOneWidget);
    expect(find.textContaining('Japanese flavour'), findsOneWidget);
    final second = backend.requests.last;
    expect(second.map((m) => m.role), ['system', 'user', 'assistant', 'user']);
    expect(second.last.content, 'Why not Maou?');
  });

  testWidgets('the end of the answer moves up with the keyboard, unless '
      'reading further up', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ai = AIService(
      apiKey: 'x',
      provider: AIProvider.anthropic,
      model: 'test',
      backend: _TextBackend([
        [for (var i = 0; i < 40; i++) 'Point $i.'].join('\n\n'),
      ]),
    );
    final explain = ExplainContext.fromDocument(
      paired('魔王が来た。', 'The Demon King came.'),
      first: 1,
      selection: 'Demon King',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Builder(
            builder: (context) => Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 640),
                  child: AskPanel(
                    bookId: 'book',
                    passage: explain,
                    explainer: PassageExplainer(ai: ai, context: explain),
                    onBack: () {},
                    onClose: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('conversation-composer-field'));
    final list = find
        .ancestor(
          of: find.textContaining('Point 39.'),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    ScrollPosition position() =>
        tester.widget<SingleChildScrollView>(list).controller!.position;
    Future<void> keyboard(double from, double to) async {
      for (var i = 1; i <= 10; i++) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: from + (to - from) * i / 10,
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    position().jumpTo(position().maxScrollExtent);
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await keyboard(0, 350);
      expect(tester.getRect(field).bottom, lessThan(450));
      expect(position().pixels, position().maxScrollExtent);
      await keyboard(350, 0);
      expect(position().pixels, position().maxScrollExtent);
    }

    position().jumpTo(100);
    await tester.pump();
    await keyboard(0, 350);
    expect(position().pixels, 100);
  });

  testWidgets('a follow-up moves to the top, its answer below it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final long = [
      for (var i = 0; i < 40; i++) 'Point $i about these words.',
    ].join('\n\n');
    final ai = AIService(
      apiKey: 'x',
      provider: AIProvider.anthropic,
      model: 'test',
      backend: _TextBackend([long, 'Short answer.', long]),
    );
    final explain = ExplainContext.fromDocument(
      paired('魔王が来た。', 'The Demon King came.'),
      first: 1,
      selection: 'Demon King',
    )!;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AskPanel(
            bookId: 'book',
            passage: explain,
            explainer: PassageExplainer(ai: ai, context: explain),
            onBack: () {},
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Reading the start of the answer, not its end.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();

    Future<void> ask(String question) async {
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        question,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      await tester.pumpAndSettle();
    }

    await ask('Why not Maou?');
    final top = tester.getTopLeft(find.byType(SingleChildScrollView)).dy;
    expect(
      tester.getTopLeft(find.text('Why not Maou?')).dy - top,
      lessThan(60),
    );
    expect(
      tester.getBottomLeft(find.textContaining('Short answer.')).dy - top,
      lessThan(200),
    );

    // Also under a long answer, whose end is far below.
    await ask('Tell me more');
    expect(tester.getTopLeft(find.text('Tell me more')).dy - top, lessThan(60));
  });

  group('opened on a book', () {
    /// How often the panel asked for the Assistant tab.
    var assistantOpened = 0;

    /// A page with the reader's panel on c1.1, whose [button] is tapped.
    Future<AppDatabase> pump(
      WidgetTester tester,
      QueueBackend? backend, {
      String? button = 'Explain',
      bool slow = false,
    }) async {
      assistantOpened = 0;
      final db = (await tester.runAsync(() async {
        final db = AppDatabase.connect(
          DatabaseConnection(NativeDatabase.memory()),
        );
        await db.seedBook('book');
        await db.seedChapter('book', 0, [
          ('魔王が来た。', 'The Demon King came.'),
          ('逃げろ。', 'Run.'),
        ]);
        return db;
      }))!;
      SharedPreferences.setMockInitialValues({});
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
            if (slow)
              reviewRepositoryProvider.overrideWithValue(
                _SlowRepository(database: db),
              ),
            aiServiceProvider.overrideWith(
              (ref) => backend == null
                  ? null
                  : AIService(
                      apiKey: 'k',
                      provider: AIProvider.openai,
                      model: 'm',
                      backend: backend,
                    ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: _PanelHost(onAssistant: () => assistantOpened++),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (button != null) await tester.tap(find.text(button));
      return db;
    }

    /// Lets the database and the model answer, then the screen.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    Future<void> ask(WidgetTester tester, String text) async {
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        text,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      await settle(tester);
    }

    Future<List<String>> translations(
      WidgetTester tester,
      AppDatabase db,
    ) async => (await tester.runAsync(() => db.translationsOf('book', 0)))!;

    Future<void> unmount(WidgetTester tester, AppDatabase db) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await db.close();
      });
      await tester.pump(const Duration(seconds: 10));
    }

    final change = mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: 'c1',
          name: 'edit_translation',
          arguments: {
            'from': 'c1.1',
            'lines': ['The Maou came.'],
          },
        ),
      ],
    );

    testWidgets('explains without tools; a change asked for after that comes '
        'as a card, and can be undone', (tester) async {
      final backend = QueueBackend(
        [change, mpa.ToolTurn(text: 'It says Maou now.')],
        texts: ['It means **demon king**.'],
      );
      final db = await pump(tester, backend);
      await settle(tester);
      expect(find.textContaining('demon king'), findsOneWidget);
      expect(backend.requests, isEmpty);

      await ask(tester, 'Use Maou here');
      final sent = backend.requests.single;
      expect(sent.map((m) => m.role), ['system', 'user', 'assistant', 'user']);
      expect(sent[1].content, contains('JA: 魔王が来た。'));
      expect(sent[2].content, 'It means **demon king**.');
      expect(sent.last.content, 'Use Maou here');
      expect(backend.offered.toSet(), PassageExplainer.followUpTools);
      // The card waits: nothing has changed yet.
      expect((await translations(tester, db)).first, 'The Demon King came.');

      await tester.tap(find.text('Approve'));
      await settle(tester);
      expect((await translations(tester, db)).first, 'The Maou came.');
      expect(find.text('It says Maou now.'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect((await translations(tester, db)).first, 'The Demon King came.');
      await unmount(tester, db);
    });

    testWidgets('a message sent moves to the top, also with the tools', (
      tester,
    ) async {
      final long = [
        for (var i = 0; i < 40; i++) 'Point $i about these words.',
      ].join('\n\n');
      final backend = QueueBackend(
        [mpa.ToolTurn(text: long), mpa.ToolTurn(text: 'Short.')],
        texts: [long],
      );
      final db = await pump(tester, backend, slow: true);
      await settle(tester);
      for (final question in ['Why not Maou?', 'And here?']) {
        final hold = backend.hold = Completer<void>();
        await tester.enterText(
          find.byKey(const Key('conversation-composer-field')),
          question,
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('conversation-composer-submit')));
        // Right away, before anything is read for it or answered.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        final view = find.byType(SingleChildScrollView);
        expect(
          tester.getTopLeft(find.text(question)).dy -
              tester.getTopLeft(view).dy,
          inInclusiveRange(0, 60),
        );
        // And it stays there as the answer comes in.
        hold.complete();
        await settle(tester);
        final top = tester.getTopLeft(find.byType(SingleChildScrollView)).dy;
        expect(
          tester.getTopLeft(find.text(question)).dy - top,
          inInclusiveRange(0, 60),
        );
      }
      await unmount(tester, db);
    });

    testWidgets('a chapter title can be changed from here too', (tester) async {
      final backend = QueueBackend([
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 't1',
              name: 'edit_title',
              arguments: {'chapter': 1, 'title': 'The Maou Arrives'},
            ),
          ],
        ),
        mpa.ToolTurn(text: 'Renamed.'),
      ]);
      final db = await pump(tester, backend, button: null);
      Future<String> title() async => (await tester.runAsync(
        () => ReviewRepository(database: db).chapterTitles('book'),
      ))!.first.translatedTitle;
      final before = await title();
      await ask(tester, 'Call this chapter The Maou Arrives');
      expect(backend.offered, contains('edit_title'));
      expect(await title(), before);

      await tester.tap(find.text('Approve'));
      await settle(tester);
      expect(await title(), 'The Maou Arrives');
      expect(find.text('Renamed.'), findsOneWidget);
      await unmount(tester, db);
    });

    testWidgets('translations one paragraph off can be moved from here, and '
        'moved back with Undo', (tester) async {
      final backend = QueueBackend([
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 's1',
              name: 'shift_translations',
              arguments: {'from': 'c1.1', 'to': 'c1.2', 'direction': 'down'},
            ),
          ],
        ),
        mpa.ToolTurn(text: 'Moved.'),
      ]);
      final db = await pump(tester, backend, button: null);
      final before = await translations(tester, db);
      await ask(tester, 'Every line is one too early');
      expect(backend.offered, contains('shift_translations'));
      expect(await translations(tester, db), before);

      await tester.ensureVisible(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve'));
      await settle(tester);
      final after = await translations(tester, db);
      expect(after.first, isEmpty);
      expect(after.last, contains('The Demon King came.'));

      await tester.ensureVisible(find.text('Undo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(await translations(tester, db), before);
      await unmount(tester, db);
    });

    testWidgets('Fix this asks for the change in one tap, and the original '
        'words can be searched', (tester) async {
      final backend = QueueBackend(
        [change, mpa.ToolTurn(text: 'Done.')],
        texts: ['**魔王** means demon king; Maou may read better.'],
      );
      final db = await pump(tester, backend);
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ask-search-source')),
          matching: find.text('魔王'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('ask-fix')));
      await settle(tester);
      expect(backend.requests.single.last.content, 'Fix this');
      expect(find.text('Approve'), findsOneWidget);
      // The conversation is under way: the shortcuts have done their part.
      expect(find.byKey(const ValueKey('ask-fix')), findsNothing);
      await unmount(tester, db);
    });

    testWidgets('the message field is the Assistant\'s: Enter sends, and it '
        'says what the model is doing until Stop', (tester) async {
      final backend = QueueBackend(
        [mpa.ToolTurn(text: 'Because it fits.')],
        texts: ['It means demon king.'],
      );
      final db = await pump(tester, backend);
      await settle(tester);
      final hold = backend.hold = Completer<void>();
      final field = find.byKey(const Key('conversation-composer-field'));
      await tester.enterText(field, 'Why?');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(backend.requests.single.last.content, 'Why?');
      expect(
        find.descendant(of: field, matching: find.text('Thinking…')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('conversation-composer-cancel')),
        findsOneWidget,
      );
      hold.complete();
      await settle(tester);
      expect(find.text('Because it fits.'), findsOneWidget);
      expect(
        find.byKey(const Key('conversation-composer-submit')),
        findsOneWidget,
      );
      await unmount(tester, db);
    });

    testWidgets('the conversation goes on in the Assistant tab', (
      tester,
    ) async {
      final backend = QueueBackend(
        [change, mpa.ToolTurn(text: 'Done.')],
        texts: ['It means demon king.', 'Maou or Demon King'],
      );
      final db = await pump(tester, backend);
      await settle(tester);
      await ask(tester, 'Use Maou here');
      final container = ProviderScope.containerOf(
        tester.element(find.byType(_PanelHost)),
      );
      await tester.tap(find.byKey(const ValueKey('ask-more')));
      await tester.pumpAndSettle();
      final sub = container.listen(editorChatProvider('book'), (_, _) {});
      await tester.tap(find.text('Continue in Assistant'));
      await settle(tester);

      expect(find.byType(AskPanel), findsNothing);
      expect(assistantOpened, 1);
      final chat = sub.read()!;
      expect(chat.entries.first, isA<UserEntry>());
      expect((chat.entries.first as UserEntry).text, 'Explain “Demon King”.');
      expect((chat.entries.first as UserEntry).added, ['c1.1']);
      // The change that was waiting still waits there.
      expect(chat.pendingProposals.single.call.id, 'c1');
      await tester.runAsync(() => chat.approve('c1'));
      expect((await translations(tester, db)).first, 'The Maou came.');
      sub.close();
      await unmount(tester, db);
    });

    testWidgets('Edit asks the model nothing and saves what was typed', (
      tester,
    ) async {
      // Works without a model too.
      final db = await pump(tester, null, button: 'Edit');
      await settle(tester);
      expect(find.text('魔王が来た。'), findsOneWidget);
      final field = find.byKey(const ValueKey('ask-field-c1.1'));
      // The cursor starts at the selected words.
      expect(
        tester.widget<TextField>(field).controller!.selection.baseOffset,
        'The '.length,
      );
      await tester.enterText(field, 'The Maou came.');
      await tester.tap(find.byKey(const ValueKey('ask-save')));
      await settle(tester);
      expect(find.byType(AskPanel), findsNothing);
      expect(await translations(tester, db), ['The Maou came.', 'Run.']);

      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect((await translations(tester, db)).first, 'The Demon King came.');
      await unmount(tester, db);
    });

    testWidgets('typed text is not lost by closing the panel', (tester) async {
      final backend = QueueBackend([], texts: ['It means demon king.']);
      final db = await pump(tester, backend, button: 'Edit');
      await settle(tester);
      expect(backend.textRequests, isEmpty);
      final field = find.byKey(const ValueKey('ask-field-c1.1'));
      await tester.enterText(field, 'The Maou came.');
      await tester.pump();

      // Pulled down or tapped beside, it asks.
      await tester.fling(find.text('“Demon King”'), const Offset(0, 400), 2000);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('The Maou came.'), findsOneWidget);

      // Back leads to the buttons, for something else to do with the words.
      await tester.tap(find.byKey(const ValueKey('ask-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(AskPanel), findsNothing);
      expect((await translations(tester, db)).first, 'The Demon King came.');
      await tester.tap(find.text('Explain'));
      await settle(tester);
      expect(find.text('It means demon king.'), findsOneWidget);

      // From the explanation, the pencil and Back keep what was typed.
      await tester.tap(find.byKey(const ValueKey('ask-edit')));
      await settle(tester);
      await tester.enterText(field, 'The Maou came.');
      await tester.tap(find.byKey(const ValueKey('ask-back')));
      await settle(tester);
      expect(find.text('It means demon king.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ask-edit')));
      await settle(tester);
      expect(find.text('The Maou came.'), findsOneWidget);
      await unmount(tester, db);
    });

    testWidgets('a question of one\'s own is asked right away, with the '
        'passage and the tools, and no explanation first', (tester) async {
      final backend = QueueBackend([
        change,
        mpa.ToolTurn(text: 'It says Maou now.'),
      ]);
      final db = await pump(tester, backend, button: null);
      expect(find.text('Ask about this…'), findsOneWidget);
      await ask(tester, 'Use Maou here');
      expect(backend.textRequests, isEmpty);
      final sent = backend.requests.single;
      expect(sent.map((m) => m.role), ['system', 'user']);
      expect(sent.first.content, contains('You have tools:'));
      expect(sent.last.content, contains('Selected words: "Demon King"'));
      expect(sent.last.content, contains('JA: 魔王が来た。'));
      expect(sent.last.content, endsWith('Use Maou here'));
      expect(backend.offered.toSet(), PassageExplainer.followUpTools);
      expect(find.text('Use Maou here'), findsOneWidget);
      // Only as tall as it needs to be.
      expect(tester.getSize(find.byType(AskPanel)).height, lessThan(400));

      await tester.tap(find.text('Approve'));
      await settle(tester);
      expect((await translations(tester, db)).first, 'The Maou came.');

      // Taken along, it shows the question with its paragraph.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(_PanelHost)),
      );
      await tester.tap(find.byKey(const ValueKey('ask-more')));
      await tester.pumpAndSettle();
      final sub = container.listen(editorChatProvider('book'), (_, _) {});
      await tester.tap(find.text('Continue in Assistant'));
      await settle(tester);
      final first = sub.read()!.entries.first as UserEntry;
      expect(first.text, 'Use Maou here');
      expect(first.added, ['c1.1']);
      sub.close();
      await unmount(tester, db);
    });

    testWidgets('pulling the small panel down closes it, a little pull '
        'does not', (tester) async {
      final db = await pump(tester, null, button: null);
      await tester.drag(find.text('Explain'), const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(find.byType(SelectionPanel), findsOneWidget);
      await tester.fling(find.text('Explain'), const Offset(0, 80), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(SelectionPanel), findsNothing);
      await unmount(tester, db);
    });

    testWidgets('without a model a question stays typed', (tester) async {
      final db = await pump(tester, null, button: null);
      await ask(tester, 'Why?');
      expect(find.text('Choose a model in Settings first.'), findsOneWidget);
      expect(find.text('Why?'), findsOneWidget);
      expect(find.byType(AskPanel), findsNothing);
      await unmount(tester, db);
    });

    testWidgets('Flag in Edit takes a note, and changes or removes it '
        'later', (tester) async {
      final db = await pump(tester, null, button: null);
      expect(find.text('Flag'), findsNothing);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      final field = find.byKey(const ValueKey('ask-field-c1.1'));
      await tester.enterText(field, 'The Maou came.');
      await tester.pump();
      await tester.tap(find.text('Flag'));
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(_PanelHost)),
      );
      final note = find.byKey(const ValueKey('flag-note'));
      Future<String?> stored() async => tester.runAsync<String?>(
        () => flagNoteOf(
          container.read(reviewRepositoryProvider),
          'book',
          const ParagraphRef(0, 1),
        ),
      );
      // Back leaves it unflagged, with what was typed.
      await tester.tap(find.byKey(const ValueKey('flag-back')));
      await tester.pumpAndSettle();
      expect(find.text('The Maou came.'), findsOneWidget);
      expect(await stored(), isNull);
      // So does saving the flag.
      await tester.tap(find.text('Flag'));
      await settle(tester);
      await tester.enterText(note, 'Wrong');
      await tester.tap(find.byKey(const ValueKey('flag-save')));
      await settle(tester);
      expect(await stored(), 'Wrong');
      expect(find.text('The Maou came.'), findsOneWidget);
      // With nothing typed the panel is done.
      await tester.enterText(field, 'The Demon King came.');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ask-flag')));
      await settle(tester);
      await tester.enterText(note, 'Wrong name');
      await tester.tap(find.byKey(const ValueKey('flag-save')));
      await settle(tester);
      expect(find.byType(SelectionPanel), findsNothing);
      expect(await stored(), 'Wrong name');

      tester
          .state<_PanelHostState>(find.byType(_PanelHost))
          .open(flagged: true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await settle(tester);
      await tester.tap(find.text('Edit flag'));
      await settle(tester);
      expect(find.text('Wrong name'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('flag-remove')));
      await settle(tester);
      expect(await stored(), isNull);
      await unmount(tester, db);
    });

    testWidgets('an edit is refused when the paragraph changed meanwhile', (
      tester,
    ) async {
      final db = await pump(tester, null, button: 'Edit');
      await settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(_PanelHost)),
      );
      await tester.runAsync(
        () => container
            .read(reviewRepositoryProvider)
            .replaceParagraphs(
              bookId: 'book',
              chapterIndex: 0,
              from: 1,
              to: 1,
              lines: ['The Demon Lord came.'],
              glossary: const [],
            ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('ask-field-c1.1')),
        'The Maou came.',
      );
      await tester.tap(find.byKey(const ValueKey('ask-save')));
      await settle(tester);
      expect(find.byType(AskPanel), findsOneWidget);
      expect((await translations(tester, db)).first, 'The Demon Lord came.');
      await unmount(tester, db);
    });
  });
}

/// Holds the reader's panel until it closes.
class _PanelHost extends StatefulWidget {
  const _PanelHost({required this.onAssistant});

  final VoidCallback onAssistant;

  @override
  State<_PanelHost> createState() => _PanelHostState();
}

class _PanelHostState extends State<_PanelHost> {
  final _focus = FocusNode();
  bool _shown = true;
  bool _flagged = false;

  void open({required bool flagged}) => setState(() {
    _shown = true;
    _flagged = flagged;
  });

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_shown
      ? const SizedBox.expand()
      : SelectionPanel(
          bookId: 'book',
          selection: PanelSelection(
            text: 'Demon King',
            passages: const [SelectedPassage(ParagraphRef(0, 1), 'Demon King')],
            flagged: {if (_flagged) const ParagraphRef(0, 1)},
          ),
          focusNode: _focus,
          onHold: () {},
          onExpanded: (_) {},
          onScrollPage: (_) {},
          onPageLetGo: (_) {},
          onClosing: () {},
          onClosed: () => setState(() => _shown = false),
          onTranslate: () {},
          onReview: () {},
          openAssistant: widget.onAssistant,
        );
}

/// Reads the book's languages as slowly as a phone's storage may.
class _SlowRepository extends ReviewRepository {
  _SlowRepository({required super.database});

  @override
  Future<LanguagePair> languages(String bookId) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return super.languages(bookId);
  }
}
