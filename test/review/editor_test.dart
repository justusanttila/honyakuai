import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/database/daos/ai_sessions_dao.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/added_paragraphs.dart';
import 'package:honyakuai/features/review/domain/chat_title.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/translation/domain/session/context_pruning.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/review_position.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/selected_place.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/services/background_work.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

mpa.ToolTurn call(String id, String name, Map<String, dynamic> args) =>
    mpa.ToolTurn(toolCalls: [mpa.ToolCall(id: id, name: name, arguments: args)]);

mpa.ToolTurn say(String text) => mpa.ToolTurn(text: text);

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  final glossary = <GlossaryEntry>[];

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db.seedBook('book');
    await db.seedChapter('book', 0, [('一。', 'One.'), ('二です。', '二です。')]);
  });
  tearDown(() => db.close());

  group('ReviewRepository', () {
    test('an edit re-runs the checks and can be undone', () async {
      final before = await repo.recheck('book', 0, glossary);
      expect(before.map((i) => i.code), contains('leftover_japanese'));

      final edit = await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        to: 2,
        lines: ['It is two.'],
        glossary: glossary,
      );
      var chapter = await repo.chapter('book', 0);
      expect(await db.translationsOf('book', 0), ['One.', 'It is two.']);
      expect(chapter.issues, isEmpty);
      expect(chapter.status, ReviewStatus.clean);

      await repo.undo('book', edit, glossary);
      chapter = await repo.chapter('book', 0);
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
    });

    test('an edit written against older text of its paragraph is refused', () async {
      await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Uno.'], glossary: glossary);
      expect(
        () => repo.replaceParagraphs(
          bookId: 'book',
          chapterIndex: 0,
          from: 1,
          to: 1,
          lines: ['Ichi.'],
          glossary: glossary,
          expectedBefore: {1: 'One.'},
        ),
        throwsA(isA<StaleEditException>()),
      );
    });

    test('edits to other paragraphs since do not block an edit', () async {
      await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Uno.'], glossary: glossary);
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        to: 2,
        lines: ['Dos.'],
        glossary: glossary,
        expectedBefore: {2: '二です。'},
      );
            expect(await db.translationsOf('book', 0), ['Uno.', 'Dos.']);
    });

    test('edits saved at the same time all land', () async {
      await Future.wait([
        repo.replaceParagraphs(
            bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Uno.'], glossary: glossary),
        repo.replaceParagraphs(
            bookId: 'book', chapterIndex: 0, from: 2, to: 2, lines: ['Dos.'], glossary: glossary),
      ]);
            expect(await db.translationsOf('book', 0), ['Uno.', 'Dos.']);
    });

    test('undo keeps later edits to other paragraphs', () async {
      final first = await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Uno.'], glossary: glossary);
      await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 2, to: 2, lines: ['Dos.'], glossary: glossary);
      await repo.undo('book', first, glossary);
            expect(await db.translationsOf('book', 0), ['One.', 'Dos.']);
    });

    test('undo refuses when its paragraph changed again', () async {
      final first = await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Uno.'], glossary: glossary);
      await repo.replaceParagraphs(
          bookId: 'book', chapterIndex: 0, from: 1, to: 1, lines: ['Ichi.'], glossary: glossary);
      expect(() => repo.undo('book', first, glossary), throwsA(isA<StaleEditException>()));
    });
  });

  group('EditorChat', () {
    Future<List<StoredSession>> recent() => db.aiSessionsDao
        .watchSessions('book', EditorChat.kind, limit: 100)
        .first;

    EditorChat chatWith(QueueBackend backend, List<TranslationEdit> edits,
            {int contextLength = 128000, ReviewPosition? Function()? position,
            void Function()? onRetranslate,
            Future<String?> Function(List<EditorEntry>)? writeTitle}) =>
        EditorChat(
          writeTitle: writeTitle,
          contextLength: () => contextLength,
          position: position,
          workspace: EditorWorkspace(
            bookId: 'book',
            repository: repo,
            loadGlossary: () async => glossary,
            saveGlossary: (_) async {},
            retranslate: (_, _, _, {onlyMissing = false}) async {
              onRetranslate?.call();
              return 'done';
            },
            onEdit: edits.add,
          ),
          backend: backend,
          model: 'm',
          database: db,
        );

    test('many chapters read do not push out what was said, in Ask or after '
        'moving to the Assistant', () async {
      await db.seedBook('long');
      await db.seedChapter('long', 0, [
        for (var i = 0; i < 150; i++)
          (
            '彼女は静かに部屋に入ってきて、何も言わずに椅子に座った。$i',
            'She came quietly into the room and sat down on the chair. $i',
          ),
      ]);
      mpa.ToolTurn read(String id) => call(
          id, 'read_chapter', {'chapter': 1, 'from': 1, 'to': 150});
      final backend = QueueBackend([
        read('r1'),
        say('Second answer.'),
        // Never done reading: this message ends at the limit of steps.
        for (var i = 0; i < 24; i++) read('s$i'),
        say('What I found so far.'),
        say('Fourth answer.'),
        say('Fifth answer.'),
      ]);
      final workspace = EditorWorkspace(
        bookId: 'long',
        repository: repo,
        loadGlossary: () async => glossary,
        saveGlossary: (_) async {},
        retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
        onEdit: (_) {},
      );
      final aside = EditorChat.aside(
        workspace: workspace,
        backend: backend,
        model: 'm',
        database: db,
        contextLength: () => 32000,
        systemPrompt: PassageExplainer.followUpPromptFor,
        toolNames: PassageExplainer.followUpTools,
        opening: PassageExplainer(
          ai: AIService(apiKey: 'k', provider: AIProvider.openai, model: 'm'),
          context: ExplainContext.fromDocument(
            (await repo.chapter('long', 0)).document,
            first: 1,
            selection: 'quietly',
          )!,
        ).opening([ExplainTurn(null)..answer = 'First answer.']),
      );
      void expectSent(List<String> texts) {
        final sent = backend.requests.last.map((m) => m.content).join('\n');
        for (final text in texts) {
          expect(sent, contains(text));
        }
      }

      await aside.send('Second question');
      await aside.send('Third question');
      expect((aside.entries.last as ErrorEntry).message,
          startsWith('Stopped after too many steps'));
      expect(aside.entries.whereType<AssistantEntry>().last.text,
          'What I found so far.');
      await aside.send('Fourth question');
      const said = [
        'First answer.',
        'Second question',
        'Second answer.',
        'Third question',
        'What I found so far.',
        'Fourth question',
      ];
      expectSent(said);

      final chat = EditorChat(
        workspace: workspace,
        backend: backend,
        model: 'm',
        database: db,
        contextLength: () => 32000,
      );
      await chat.load();
      await chat.continueFrom(aside);
      await chat.send('Fifth question');
      expectSent([...said, 'Fourth answer.', 'Fifth question']);
    });

    group('one long answer', () {
      late EditorWorkspace workspace;
      const lines = 150;

      setUp(() async {
        await db.seedBook('long');
        for (var c = 0; c < 20; c++) {
          await db.seedChapter('long', c, [
            for (var i = 0; i < lines; i++)
              (
                '彼女は静かに部屋に入ってきて、何も言わずに椅子に座った。$i',
                'She came quietly into the room and sat down on the chair. $i',
              ),
          ]);
        }
        workspace = EditorWorkspace(
          bookId: 'long',
          repository: repo,
          loadGlossary: () async => glossary,
          saveGlossary: (_) async {},
          retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
          onEdit: (_) {},
        );
      });

      EditorChat chatOn(QueueBackend backend, int contextLength) => EditorChat(
            workspace: workspace,
            backend: backend,
            model: 'm',
            database: db,
            contextLength: () => contextLength,
          );

      mpa.ToolCall read(int chapter) => mpa.ToolCall(
          id: 'r$chapter',
          name: 'read_chapter',
          arguments: {'chapter': chapter, 'from': 1, 'to': lines});

      Map<String, String> results(List<mpa.ChatMessage> request) => {
            for (final m in request)
              if (m.toolCallId != null) m.toolCallId!: m.content,
          };

      test('leaves out the chapters read first between its steps', () async {
        const limit = 32000;
        final backend = QueueBackend([
          for (var c = 1; c <= 20; c++) mpa.ToolTurn(toolCalls: [read(c)]),
          say('Done.'),
        ]);
        final chat = chatOn(backend, limit);
        await chat.send('Read the whole book');

        expect(chat.entries.last, isA<AssistantEntry>());
        expect(backend.requests, hasLength(21));
        var cuts = 0;
        for (final (step, request) in backend.requests.indexed) {
          expect(ContextPruner.estimate(request), lessThan(limit - 8000));
          expect(request.map((m) => m.content),
              contains(contains('Read the whole book')));
          if (step == 0) continue;
          final now = results(request);
          expect(now, hasLength(step));
          // The chapter just read is always there.
          expect(now['r$step'], contains('彼女は'));
          final before = results(backend.requests[step - 1]);
          if (before.entries.any((e) => now[e.key] != e.value)) cuts++;
        }
        expect(results(backend.requests.last)['r1'], ContextPruner.shedNote);
        // Not at every step, so most are served from the prompt cache.
        expect(cuts, lessThan(15));
        // The next message goes on from the shortened conversation.
        expect(chat.contextTokens, lessThan(limit));
      });

      test('gets the first of the chapters it asked for at once when they '
          'do not fit together', () async {
        final backend = QueueBackend([
          mpa.ToolTurn(toolCalls: [for (var c = 1; c <= 12; c++) read(c)]),
          say('Done.'),
        ]);
        await chatOn(backend, 32000).send('Read twelve chapters');
        final got = results(backend.requests.last);
        expect(ContextPruner.estimate(backend.requests.last), lessThan(24000));
        expect(got['r1'], contains('彼女は'));
        expect(got['r12'], ContextPruner.crowdedNote);
      });

      test('still reads one chapter in the smallest context', () async {
        final backend = QueueBackend([
          for (var c = 1; c <= 3; c++) mpa.ToolTurn(toolCalls: [read(c)]),
          say('Done.'),
        ]);
        await chatOn(backend, 16000).send('Read three chapters');
        expect(results(backend.requests.last)['r3'], contains('彼女は'));
      });

      test('a long Japanese chapter is cut, not refused', () async {
        await db.seedChapter('long', 20, [
          for (var i = 0; i < lines; i++) ('${'彼女は静かに。' * 50}$i', '$i'),
        ]);
        final backend = QueueBackend([
          mpa.ToolTurn(toolCalls: [read(21)]),
          say('Done.'),
        ]);
        await chatOn(backend, 200000).send('Read it');
        final got = results(backend.requests.last)['r21']!;
        expect(got, contains('彼女は'));
        expect(got, contains('[Cut here'));
      });

      test('that cannot sum up at the last step still says it stopped',
          () async {
        final backend = QueueBackend([
          for (var i = 0; i < 24; i++)
            call('l$i', 'list_chapters', const {}),
        ], failures: {24: StateError('gone')});
        final chat = chatOn(backend, 128000);
        await chat.send('Look');
        expect((chat.entries.last as ErrorEntry).message,
            startsWith('Stopped after too many steps'));
        expect(backend.requests.last.last.content,
            contains('last step this message could take'));
      });
    });

    test('a search shows the text around each match and counts the rest by '
        'chapter', () async {
      await db.seedBook('names');
      final long = '${'Before. ' * 100}Mira came in.${' After.' * 100}';
      await db.seedChapter('names', 0, [
        ('ミラだ。', 'It is Mira.'),
        for (var i = 0; i < 19; i++) ('${'前' * 300}ミラ${'後' * 300}', long),
      ]);
      await db.seedChapter('names', 1, [
        for (var i = 0; i < 10; i++) ('ミラだ。', 'Mira $i.'),
      ]);
      final backend = QueueBackend([
        call('all', 'search', {'query': 'mira'}),
        call('ja', 'search', {'query': 'ミラ', 'in': 'source'}),
        call('rest', 'search', {'query': 'mira', 'after': 'c2.5'}),
        call('one', 'search', {'query': 'mira', 'chapter': 2}),
        say('Done.'),
      ]);
      final chat = EditorChat(
        workspace: EditorWorkspace(
          bookId: 'names',
          repository: repo,
          loadGlossary: () async => glossary,
          saveGlossary: (_) async {},
          retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
          onEdit: (_) {},
        ),
        backend: backend,
        model: 'm',
        database: db,
        contextLength: () => 128000,
      );
      await chat.send('Where is Mira?');
      final answers = {
        for (final m in backend.requests.last)
          if (m.toolCallId != null) m.toolCallId!: m.content.split('\n'),
      };
      final all = answers['all']!;
      expect(all, hasLength(26));
      expect(all[0], 'c1.1 EN: It is Mira.');
      expect(all[1], allOf(startsWith('c1.2 EN: …'), endsWith('…')));
      expect(all[1], contains('Mira came in.'));
      expect(all[1].length, lessThan(220));
      expect(
        all.last,
        '5 later, not listed: chapter 2 (5). List them with after: c2.5.',
      );
      expect(answers['ja']![1], contains('前ミラ後'));
      expect(answers['ja']![1].length, lessThan(100));
      expect(answers['rest'], [for (var i = 5; i < 10; i++) 'c2.${i + 1} EN: Mira $i.']);
      expect(answers['one'], hasLength(10));
      final before = 20 * long.length;
      expect(all.join('\n').length, lessThan(before ~/ 5));
    });

    test('a search looks back from where the user is, and in Ask it does '
        'not tell what comes later', () async {
      await db.seedBook('long');
      for (var c = 0; c < 40; c++) {
        await db.seedChapter('long', c, [
          ('ミラだ。', 'Mira $c.'),
          ('雨。', 'Rain.'),
        ]);
      }
      Future<List<List<String>>> ask(
        List<Map<String, Object?>> searches, {
        ({int chapterIndex, int number})? upTo,
      }) async {
        final tools = buildEditorTools(
          EditorWorkspace(
            bookId: 'long',
            repository: repo,
            loadGlossary: () async => glossary,
            saveGlossary: (_) async {},
            retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
            onEdit: (_) {},
            summariesBefore: upTo,
            readersPlace: () async => (chapterIndex: 29, number: null),
          ),
          EditorMode.edit,
        );
        final search = tools.firstWhere((t) => t.definition.name == 'search');
        return [
          for (final args in searches)
            (await search.handler(
              mpa.ToolCall(id: 's', name: 'search', arguments: args),
            )).content.split('\n'),
        ];
      }

      final [near, back, on] = await ask([
        {'query': 'mira'},
        {'query': 'mira', 'before': 'c6.1'},
        {'query': 'mira', 'after': 'c30.1'},
      ]);
      expect(near.first, startsWith('5 earlier, not listed: chapter 5 (1), '));
      expect(near.first, endsWith('List them with before: c6.1.'));
      expect(near[1], 'c6.1 EN: Mira 5.');
      expect(near[25], 'c30.1 EN: Mira 29.');
      expect(near.last, startsWith('10 later, not listed: chapter 31 (1), '));
      expect(near.last, endsWith('List them with after: c30.1.'));
      expect(back.take(5), [
        for (var c = 0; c < 5; c++) 'c${c + 1}.1 EN: Mira $c.',
      ]);
      expect(on, hasLength(10));

      final [aside, ahead, everywhere] = await ask(
        [
          {'query': 'mira'},
          {'query': 'mira', 'chapter': 12},
          {'query': 'mira', 'after': 'c10.1'},
        ],
        upTo: (chapterIndex: 9, number: 1),
      );
      expect(aside.take(10), [
        for (var c = 0; c < 10; c++) 'c${c + 1}.1 EN: Mira $c.',
      ]);
      expect(aside, hasLength(11));
      expect(aside.last, startsWith('30 more after the passage'));
      expect(aside.last, isNot(contains('Mira')));
      expect(ahead.first, 'No matches up to the passage.');
      expect(everywhere.first, 'c11.1 EN: Mira 10.');
    });

    test('a chapter is read from one paragraph to another, and a read '
        'without them is refused', () async {
      await db.seedBook('parts');
      await db.seedChapter('parts', 0, [
        for (var i = 1; i <= 90; i++) ('原文$i。', 'Line $i.'),
      ]);
      final backend = QueueBackend([
        call('none', 'read_chapter', {'chapter': 1}),
        call('part', 'read_chapter', {'chapter': 1, 'from': 40, 'to': 42}),
        call('end', 'read_chapter', {'chapter': 1, 'from': 89, 'to': 500}),
        call('past', 'read_chapter', {'chapter': 1, 'from': 91, 'to': 95}),
        say('Done.'),
      ]);
      final chat = EditorChat(
        workspace: EditorWorkspace(
          bookId: 'parts',
          repository: repo,
          loadGlossary: () async => glossary,
          saveGlossary: (_) async {},
          retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
          onEdit: (_) {},
        ),
        backend: backend,
        model: 'm',
        database: db,
        contextLength: () => 128000,
      );
      await chat.send('Read');
      final answers = {
        for (final m in backend.requests.last)
          if (m.toolCallId != null) m.toolCallId!: m.content,
      };
      expect(answers['none'], contains('from is required'));
      List<String> read(String id) => [
            for (final m in RegExp(r'EN: (.*)').allMatches(answers[id]!)) m[1]!,
          ];
      expect(read('part'), ['Line 40.', 'Line 41.', 'Line 42.']);
      expect(answers['part'], contains('90 paragraphs'));
      expect(read('end'), ['Line 89.', 'Line 90.']);
      expect(answers['past'], startsWith('Chapter 1 has 90 paragraphs:'));
      expect(chat.entries.whereType<ToolEntry>().map((e) => e.label),
          contains('Read chapter 1, 40–42'));
    });

    test('the task list goes with each message until it is done, also after '
        'the turn that made it is gone', () async {
      Map<String, dynamic> tasks(String second) => {
            'tasks': [
              {'task': 'Check chapter 1', 'status': 'done'},
              {'task': 'Check chapter 2', 'status': second},
            ],
            'notes': 'Yuki, not Yukki.',
          };
      final backend = QueueBackend([
        call('t1', 'update_tasks', tasks('doing')),
        say('Half done.'),
        say('x' * 40000),
        say('Going on.'),
        call('t2', 'update_tasks', tasks('done')),
        say('All done.'),
        say('Hello.'),
      ]);
      final chat = chatWith(backend, [], contextLength: 16000);
      await chat.send('Check the book');
      await chat.send('Tell me a lot');
      await chat.send('Go on');
      final sent = backend.requests.last;
      expect(sent.any((m) => m.content.contains('Check the book')), isFalse);
      expect(
          sent.last.content,
          '[Your task list for the job you are on:\n'
          '- [x] Check chapter 1\n'
          '- [doing] Check chapter 2\n'
          'Notes: Yuki, not Yukki.\n'
          '[End of the task list.]\n'
          'Go on');

      // It comes back with the chat.
      final again = chatWith(backend, [], contextLength: 16000);
      await again.load();
      expect(again.tasks!.current, 'Check chapter 2');
      await again.send('And now?');
      expect(again.tasks!.isDone, isTrue);
      await again.send('Hi');
      expect(again.tasks, isNull);
      expect(backend.requests.last.last.content, 'Hi');
    });

    test('a task list the user removes is not sent again', () async {
      final backend = QueueBackend([
        call('t1', 'update_tasks', {
          'tasks': [
            {'task': 'Check chapter 1', 'status': 'todo'},
          ],
        }),
        say('Shall I start?'),
        say('Fine.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Check the book');
      await chat.dropTasks();
      await chat.send('No');
      expect(backend.requests.last.last.content, 'No');
      expect(
          backend.requests.last
              .any((m) => m.content == '[The user removed your task list.]'),
          isTrue);
      expect(chat.entries.whereType<UserEntry>().map((e) => e.text),
          ['Check the book', 'No']);
    });

    test('calls over the limit are answered as not run', () async {
      final backend = QueueBackend([
        for (var turn = 0; turn < 5; turn++)
          mpa.ToolTurn(toolCalls: [
            for (var i = 0; i < 16; i++)
              mpa.ToolCall(
                  id: 't$turn-$i', name: 'list_chapters', arguments: const {}),
          ]),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Look at everything');
      await chat.send('Go on');
      final answers = {
        for (final m in backend.requests.last)
          if (m.toolCallId != null) m.toolCallId!: m.content,
      };
      expect(answers, hasLength(80));
      expect(answers['t4-0'], startsWith('Not run: too many tool calls'));
    });

    test('a conversation taken along from Ask is a chat of its own and is '
        'read back short', () async {
      final chat = chatWith(QueueBackend([say('Hello.')]), []);
      await chat.send('Hi');
      final aside = EditorChat.aside(
        workspace: chat.workspace,
        backend: QueueBackend([say('Because it fits.')]),
        model: 'm',
        database: db,
        systemPrompt: PassageExplainer.followUpPromptFor,
        toolNames: PassageExplainer.followUpTools,
        opening: PassageExplainer(
          ai: AIService(apiKey: 'k', provider: AIProvider.openai, model: 'm'),
          context: ExplainContext.fromDocument(
            (await repo.chapter('book', 0)).document,
            first: 1,
            selection: 'One',
          )!,
        ).opening([ExplainTurn(null)..answer = 'It is the number.']),
      );
      await aside.send('Why?');
      // Nothing of it is stored on its own.
      var stored = chatWith(QueueBackend([]), []);
      await stored.load();
      expect(stored.entries, hasLength(2));

      expect(await chat.continueFrom(aside), isTrue);
      aside.dispose();
      const texts = [
        'Explain “One”.',
        'It is the number.',
        'Why?',
        'Because it fits.',
      ];
      List<String> shown(EditorChat chat) => [
        for (final e in chat.entries)
          if (e is UserEntry) e.text else if (e is AssistantEntry) e.text,
      ];
      expect(shown(chat), texts);
      expect({for (final e in chat.entries) e.id}, hasLength(4));
      stored = chatWith(QueueBackend([]), []);
      await stored.load();
      expect(shown(stored), texts);

      // The one that was open is still there to go back to.
      final hi = (await recent()).last;
      expect(hi.question, 'Hi');
      await chat.open(hi.id);
      expect(shown(chat), ['Hi', 'Hello.']);
    });

    group('recent chats:', () {
      List<String> texts(EditorChat chat) => [
        for (final e in chat.entries)
          if (e is UserEntry) e.text else if (e is AssistantEntry) e.text,
      ];

      test('a new one keeps the old, and only the open one is sent', () async {
        final backend = QueueBackend([say('A.'), say('B.'), say('C.')]);
        final chat = chatWith(backend, []);
        await chat.send('First');
        final first = chat.sessionId!;
        await chat.startNew();
        expect(chat.entries, isEmpty);
        expect((await recent()).single.active, isFalse);
        await chat.send('Second');

        await chat.open(first);
        await chat.send('More');
        expect(texts(chat), ['First', 'A.', 'More', 'C.']);
        final sent = backend.requests.last.map((m) => m.content).join('\n');
        expect(sent, contains('First'));
        expect(sent, isNot(contains('Second')));
        // What is open now is what the app comes back to.
        final again = chatWith(QueueBackend([]), []);
        await again.load();
        expect(texts(again), texts(chat));
      });

      test('a card that waited can be approved after another chat', () async {
        final chat = chatWith(
          QueueBackend([
            call('c1', 'edit_translation', {
              'from': 'c1.1',
              'lines': ['Uno.'],
            }),
            say('Hello.'),
            say('Done.'),
          ]),
          [],
        );
        await chat.send('Make it Spanish.');
        final first = chat.sessionId!;
        expect((await recent()).single.waits, isTrue);
        await chat.startNew();
        chat.setMode(EditorMode.discuss);
        await chat.send('Hi');
        expect(chat.pendingProposals, isEmpty);
        expect(await db.translationsOf('book', 0), ['One.', '二です。']);

        await chat.open(first);
        await chat.approve(chat.pendingProposals.single.call.id);
        expect(await db.translationsOf('book', 0), ['Uno.', '二です。']);
        expect(texts(chat).last, 'Done.');
        expect((await recent()).any((c) => c.waits), isFalse);
      });

      test('the ones used last are kept', () async {
        const extra = 3;
        final chat = chatWith(
          QueueBackend([
            for (var i = 0; i < EditorChat.keptChats + extra; i++) say('Ok.'),
          ]),
          [],
        );
        // Another book's chat is not counted.
        await db.seedBook('other');
        await db.aiSessionsDao.startSession('other', EditorChat.kind);
        for (var i = 0; i < EditorChat.keptChats + extra; i++) {
          await chat.startNew();
          await chat.send('Question $i');
        }
        final kept = await recent();
        expect(kept, hasLength(EditorChat.keptChats));
        expect(kept.last.question, 'Question $extra');
        expect(kept.first.active, isTrue);
        expect(await db.select(db.aiSessions).get(), hasLength(kept.length + 1));
      });

      test('deleting the open one leaves an empty chat', () async {
        final chat = chatWith(QueueBackend([say('A.'), say('B.')]), []);
        await chat.send('First');
        final first = chat.sessionId!;
        await chat.startNew();
        await chat.send('Second');
        await chat.delete(first);
        expect(texts(chat), ['Second', 'B.']);
        await chat.delete(chat.sessionId!);
        expect(chat.entries, isEmpty);
        expect(await recent(), isEmpty);
      });

      test('the open one stays while the assistant works in it', () async {
        final backend = QueueBackend([say('A.'), say('B.')]);
        final chat = chatWith(backend, []);
        await chat.send('First');
        final first = chat.sessionId!;
        await chat.startNew();
        final hold = backend.hold = Completer<void>();
        final sending = chat.send('Second');
        await chat.open(first);
        await chat.startNew();
        expect(texts(chat), ['Second']);
        hold.complete();
        await sending;
        expect(texts(chat), ['Second', 'B.']);
      });

      test('one whose answer failed is kept too', () async {
        final chat = chatWith(
          QueueBackend([], failures: {0: Exception('No network')}),
          [],
        );
        await chat.send('First');
        await chat.startNew();
        expect((await recent()).single.question, 'First');
      });

      test('the model names one after the first answer, also when it was left '
          'meanwhile', () async {
        final title = Completer<String?>();
        var asked = 0;
        final chat = chatWith(
          QueueBackend([say('A.'), say('B.'), say('C.')]),
          [],
          writeTitle: (entries) {
            asked++;
            return asked == 1 ? title.future : Future.value('Second title');
          },
        );
        await chat.send('why is this he?');
        final first = chat.sessionId!;
        expect((await recent()).single.title, isNull);
        await chat.startNew();
        await chat.send('Second');
        title.complete('Haruka\'s pronoun');
        await pumpEventQueue();
        final byId = {for (final c in await recent()) c.id: c};
        expect(byId[first]!.title, 'Haruka\'s pronoun');
        expect(byId[chat.sessionId]!.title, 'Second title');

        // It stays, and isn't asked for again.
        await chat.open(first);
        await chat.send('And here?');
        expect((await recent()).first.title, 'Haruka\'s pronoun');
        expect(asked, 2);
      });

      test('a title that fails is tried once more', () async {
        var asked = 0;
        final chat = chatWith(
          QueueBackend([say('A.'), say('B.'), say('C.')]),
          [],
          writeTitle: (_) async {
            asked++;
            throw Exception('No network');
          },
        );
        for (final text in ['1', '2', '3']) {
          await chat.send(text);
          await pumpEventQueue();
        }
        expect(asked, 2);
        expect(chat.entries.whereType<ErrorEntry>(), isEmpty);
        expect((await recent()).single.question, '1');
      });

      test('one stored by an older version goes by its first question', () async {
        await db.aiSessionsDao.startSession(
          'book',
          EditorChat.kind,
          messages: jsonEncode([
            mpa.ChatMessage(role: 'system', content: 'Rules').toJson(),
            mpa.ChatMessage(role: 'user', content: 'Is this right?').toJson(),
          ]),
          state: 'broken',
        );
        final old = (await recent()).single;
        expect(old.title ?? old.question, isNull);
        expect(EditorChat.questionInMessages(old.messages!), 'Is this right?');
      });
    });

    test('a title is read from what models put around it', () {
      expect(chatTitleIn('Haruka\'s pronoun'), 'Haruka\'s pronoun');
      expect(chatTitleIn('\n**Title: "The Holy Capital"**\n'), 'The Holy Capital');
      expect(chatTitleIn('「春香の代名詞」'), '春香の代名詞');
      expect(chatTitleIn('  '), isNull);
      expect(chatTitleIn('word ' * 40).toString().length, lessThan(82));
    });

    test('an edit waits for approval, then applies and can be undone per turn', () async {
      final backend = QueueBackend([
        call('c1', 'read_chapter', {'chapter': 1, 'from': 1, 'to': 99}),
        call('c2', 'edit_translation', {
          'from': 'c1.2',
          'lines': ['It is two.'],
          'reason': 'leftover Japanese',
        }),
        say('Fixed c1.2.'),
      ]);
      final edits = <TranslationEdit>[];
      final chat = chatWith(backend, edits);

      await chat.send('Fix the leftover Japanese.');
      expect(chat.awaitingApproval, isTrue);
      final proposal = chat.pendingProposals.single;
      expect(proposal.preview.rows.single.before, '二です。');
      expect(proposal.preview.rows.single.after, 'It is two.');
      // The read ran without asking; the chapter is unchanged so far.
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);

      await chat.approve(proposal.call.id);
      expect(chat.awaitingApproval, isFalse);
      expect(await db.translationsOf('book', 0), ['One.', 'It is two.']);
      expect(edits, hasLength(1));
      expect(chat.entries.whereType<AssistantEntry>().last.text, 'Fixed c1.2.');

      final turn = chat.entries.whereType<TurnEditsEntry>().single;
      await chat.undoTurn(turn);
      expect(turn.undone, isTrue);
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
    });

    test('Undo of a turn one of whose lines changed since can be tried again', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        call('c2', 'edit_translation', {'from': 'c1.2', 'lines': ['Dos.']}),
        say('Done.'),
        say('Sure.'),
      ]);
      final chat = chatWith(backend, [])..setAutoApprove(true);
      await chat.send('Make it Spanish.');
      final turn = chat.entries.whereType<TurnEditsEntry>().single;
      final later = await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 1,
        to: 1,
        lines: ['Ein.'],
        glossary: glossary,
      );

      await chat.undoTurn(turn);
      expect(turn.undone, isFalse);
      expect(turn.undoError, isNotNull);
      expect(turn.edits, hasLength(1));
      expect(await db.translationsOf('book', 0), ['Ein.', '二です。']);

      await repo.undo('book', later, glossary);
      await chat.undoTurn(turn);
      expect(turn.undone, isTrue);
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
      // What went back at the first try was told then.
      await chat.send('Thanks.');
      expect(
        backend.requests.last.where(
          (m) => m.content.startsWith('[The user undid'),
        ),
        hasLength(2),
      );
    });

    test('checking the book goes past a chapter being translated', () async {
      await db.seedChapter('book', 1, [('三。', 'Three.')]);
      repo = ReviewRepository(
        database: db,
        isChapterBusy: (_, chapterIndex) => chapterIndex == 0,
      );
      final backend = QueueBackend([call('c1', 'run_checks', {}), say('Ok.')]);
      final chat = chatWith(backend, []);
      await chat.send('Check the book.');
      expect(
        backend.requests.last.last.content,
        allOf(
          contains('Checked 1 chapter(s)'),
          contains('Not checked, being translated right now: chapter 1.'),
        ),
      );
    });

    test('an edit that leaves the quotes off a line of dialogue keeps them, on '
        'the card and in the text', () async {
      await db.seedChapter('book', 1, [('「早く来い」', '"Come here."')]);
      final backend = QueueBackend([
        call('c1', 'edit_translation', {
          'from': 'c2.1',
          'lines': ['<p>Come quickly.</p>'],
        }),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it more urgent.');
      final proposal = chat.pendingProposals.single;
      expect(proposal.preview.rows.single.after, '"Come quickly."');
      await chat.approve(proposal.call.id);
      expect(
        await db.translationsOf('book', 1),
        ['"Come quickly."'],
      );
    });

    test('every round, also the one after an approval, holds background work', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {
          'from': 'c1.2',
          'lines': ['It is two.'],
          'reason': 'leftover Japanese',
        }),
        say('Fixed c1.2.'),
      ]);
      final chat = chatWith(backend, []);
      final work = BackgroundWork.instance;
      final heldWhileBusy = <bool>[];
      chat.addListener(() {
        if (chat.busy) heldWhileBusy.add(work.isHeld(chat.backgroundWorkKey));
      });

      await chat.send('Fix it.');
      expect(chat.awaitingApproval, isTrue);
      expect(heldWhileBusy, isNotEmpty);
      expect(heldWhileBusy, everyElement(isTrue));
      // Waiting for the user is not background work.
      expect(work.isHeld(chat.backgroundWorkKey), isFalse);

      heldWhileBusy.clear();
      await chat.approve('c1');
      expect(heldWhileBusy, isNotEmpty);
      expect(heldWhileBusy, everyElement(isTrue));
      expect(work.isHeld(chat.backgroundWorkKey), isFalse);
    });

    test('several proposals for one chapter, approved one by one, all apply', () async {
      final backend = QueueBackend([
        mpa.ToolTurn(toolCalls: [
          mpa.ToolCall(id: 'c1', name: 'edit_translation', arguments: {
            'from': 'c1.1',
            'lines': ['Uno.'],
          }),
          mpa.ToolCall(id: 'c2', name: 'edit_translation', arguments: {
            'from': 'c1.2',
            'lines': ['Dos.'],
          }),
        ]),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      expect(chat.pendingProposals, hasLength(2));
      await chat.approve('c1');
      await chat.approve('c2');

      expect(chat.entries.whereType<ErrorEntry>(), isEmpty);
      expect(await db.translationsOf('book', 0), ['Uno.', 'Dos.']);
      final results = backend.requests.last.where((m) => m.toolCallId != null);
      expect(results.map((m) => m.content), everyElement(startsWith('Applied')));
    });

    test('streamed text between tool calls shows once', () async {
      final backend = QueueBackend(streamText: true, [
        mpa.ToolTurn(
          text: 'Let me read it first.',
          toolCalls: [mpa.ToolCall(id: 'c1', name: 'read_chapter', arguments: {'chapter': 1, 'from': 1, 'to': 99})],
        ),
        mpa.ToolTurn(
          text: 'Now the issues.',
          toolCalls: [mpa.ToolCall(id: 'c2', name: 'list_issues', arguments: {})],
        ),
        say('All good.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Check chapter 1.');

      expect(
        chat.entries.whereType<AssistantEntry>().map((e) => e.text),
        ['Let me read it first.', 'Now the issues.', 'All good.'],
      );
      expect(chat.entries.map((e) => e.runtimeType), [
        UserEntry,
        AssistantEntry,
        ToolEntry,
        AssistantEntry,
        ToolEntry,
        AssistantEntry,
      ]);
    });

    test('a range edit with the wrong number of lines goes back to the model', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {
          'from': 'c1.1',
          'to': 'c1.2',
          'lines': ['It is two.'],
        }),
        call('c2', 'edit_translation', {
          'from': 'c1.1',
          'to': 'c1.2',
          'lines': ['One.', 'It is two.'],
        }),
        say('Fixed.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Fix the leftover Japanese.');

      // The first call never reached the user; the model heard why.
      final result = backend.requests[1].last;
      expect(result.toolCallId, 'c1');
      expect(result.content, startsWith('Not applied'));
      expect(result.content, contains('exactly 2 entries'));
      final failed = chat.entries.whereType<ToolEntry>().single;
      expect(failed.failed, isTrue);
      expect(chat.entries.whereType<ProposalEntry>(), hasLength(1));
      expect(chat.pendingProposals.single.call.id, 'c2');
    });

    test('a rejection reaches the model and nothing changes', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('Understood, leaving it.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      await chat.reject(chat.pendingProposals.single.call.id, reason: 'Keep English');

      final lastRequest = backend.requests.last;
      expect(lastRequest.last.toolCallId, 'c1');
      expect(lastRequest.last.content, contains('Keep English'));
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
    });

    group('an approved edit', () {
      mpa.ToolTurn two() => mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c1',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.1',
              'lines': ['Uno.'],
            },
          ),
          mpa.ToolCall(
            id: 'c2',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.2',
              'lines': ['Dos.'],
            },
          ),
        ],
      );
      Map<String?, String> results(QueueBackend backend) => {
        for (final m in backend.requests.last)
          if (m.toolCallId != null) m.toolCallId: m.content,
      };

      test('applies at once, and a new message before the others are decided '
          'does not take it back', () async {
        final backend = QueueBackend([two(), say('Ok.')]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        await chat.approve('c1');
        expect(await db.translationsOf('book', 0), ['Uno.', '二です。']);
        expect(backend.requests, hasLength(1));

        await chat.send('What about the second?');
        expect(results(backend)['c1'], startsWith('Applied'));
        expect(results(backend)['c2'], startsWith('Not applied yet'));
        final turn = chat.entries.whereType<TurnEditsEntry>().single;
        await chat.undoTurn(turn);
        expect(await db.translationsOf('book', 0), ['One.', '二です。']);
      });

      test('is reported as approved, not as waiting', () async {
        final backend = QueueBackend([two(), say('Done.')]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        // One applies while the other waits, the last as the model goes on.
        await chat.approve('c1');
        await chat.approve('c2');
        expect(backend.requests, hasLength(2));
        expect(
          results(backend).values,
          everyElement(contains('The user has approved this change')),
        );
      });

      test('that auto-approve let through is reported as not shown', () async {
        final backend = QueueBackend([two(), say('Done.')]);
        final chat = chatWith(backend, [])..setAutoApprove(true);
        await chat.send('Make it Spanish.');
        expect(
          results(backend).values,
          everyElement(
            allOf(contains('auto-approve on'), isNot(contains('has approved'))),
          ),
        );
      });

      test('that could not be applied is not reported as approved', () async {
        final backend = QueueBackend([two(), say('Hm.')]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        await repo.replaceParagraphs(
          bookId: 'book',
          chapterIndex: 0,
          from: 1,
          to: 1,
          lines: ['Ein.'],
          glossary: glossary,
        );
        await chat.approveAll();
        expect(results(backend)['c1'], isNot(contains('has approved')));
        expect(results(backend)['c2'], contains('has approved'));
      });

      test('and a reason to reject the other are known to a chat that closed '
          'before the model answered', () async {
        final first = QueueBackend([two(), say('Done.')]);
        final chat = chatWith(first, []);
        await chat.send('Make it Spanish.');
        await chat.reject('c2', reason: 'too short');
        final hold = first.hold = Completer<void>();
        final approving = chat.approve('c1');
        while (first.requests.length < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        final backend = QueueBackend([say('Ok.')]);
        final again = chatWith(backend, []);
        await again.load();
        await again.send('Go on.');
        expect(results(backend)['c1'], startsWith('Applied'));
        expect(results(backend)['c2'], contains('too short'));
        hold.complete();
        await approving;
      });

      test('a rejection is known to a chat that closed before the model '
          'answered', () async {
        final first = QueueBackend([two(), say('Done.')]);
        final chat = chatWith(first, []);
        await chat.send('Make it Spanish.');
        await chat.reject('c1', reason: 'too short');
        final hold = first.hold = Completer<void>();
        final rejecting = chat.reject('c2', reason: 'too long');
        while (first.requests.length < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        final backend = QueueBackend([say('Ok.')]);
        final again = chatWith(backend, []);
        await again.load();
        expect(again.pendingProposals, isEmpty);
        await again.send('Go on.');
        expect(results(backend)['c1'], contains('too short'));
        expect(results(backend)['c2'], contains('too long'));
        hold.complete();
        await rejecting;
      });

      test('a long reason stays when the conversation is made shorter', () {
        final reason = 'It should sound like something she would say. ' * 10;
        final messages = [
          mpa.ChatMessage.toolResult(
            toolCallId: 'c0',
            content: 'Chapter text. ' * 200,
          ),
          mpa.ChatMessage.toolResult(
            toolCallId: 'c1',
            content: '${ContextPruner.rejected} and said why: "$reason"',
            isError: true,
          ),
        ];
        final shed = ContextPruner.shedResults(
          messages: messages,
          limit: 10,
          incoming: 0,
        );
        expect(shed.first.content, ContextPruner.shedNote);
        expect(shed.last.content, contains(reason));
      });

      test('counts when the message is sent right after the tap', () async {
        final backend = QueueBackend([two(), say('Ok.')]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        final approving = chat.approve('c1');
        await chat.send('What about the second?');
        await approving;
        expect(results(backend)['c1'], startsWith('Applied'));
        expect(await db.translationsOf('book', 0), ['Uno.', '二です。']);
      });

      test('a rejection before a new message keeps its reason', () async {
        final backend = QueueBackend([two(), say('Ok.')]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        await chat.reject('c1', reason: 'too short');
        await chat.send('Go on.');
        expect(results(backend)['c1'], contains('too short'));
      });

      test('is known to a chat opened again while others wait', () async {
        final chat = chatWith(QueueBackend([two()]), []);
        await chat.send('Make it Spanish.');
        await chat.approve('c1');
        final backend = QueueBackend([say('Ok.')]);
        final again = chatWith(backend, []);
        await again.load();
        await again.send('Go on.');
        expect(results(backend)['c1'], startsWith('Applied'));
        expect(results(backend)['c2'], startsWith('Not applied'));
      });

      test('is known to a chat opened again before the model answered', () async {
        final first = QueueBackend([
          call('c1', 'edit_translation', {
            'from': 'c1.1',
            'lines': ['Uno.'],
          }),
          say('Done.'),
        ]);
        final chat = chatWith(first, []);
        await chat.send('Make it Spanish.');
        final hold = first.hold = Completer<void>();
        final approving = chat.approve('c1');
        while (first.requests.length < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        final backend = QueueBackend([say('Ok.')]);
        final again = chatWith(backend, []);
        await again.load();
        await again.send('Go on.');
        expect(results(backend)['c1'], startsWith('Applied'));
        hold.complete();
        await approving;
      });

      test('proposed again word for word goes back without a card', () async {
        Map<String, dynamic> edit() => {
          'from': 'c1.1',
          'lines': ['Uno.'],
        };
        final backend = QueueBackend([
          call('c1', 'edit_translation', edit()),
          call('c2', 'edit_translation', edit()),
          say('It is done.'),
        ]);
        final chat = chatWith(backend, []);
        await chat.send('Make it Spanish.');
        await chat.approve('c1');
        expect(chat.awaitingApproval, isFalse);
        expect(chat.entries.whereType<ProposalEntry>(), hasLength(1));
        expect(results(backend)['c2'], contains('already reads exactly'));
        expect(chat.entries.whereType<AssistantEntry>().last.text, 'It is done.');
      });

      test('stopped while it is applied ends the turn', () async {
        final backend = QueueBackend([
          call('c1', 'retranslate_chapters', {
            'chapters': [1],
          }),
          say('Ok.'),
        ]);
        late EditorChat chat;
        chat = chatWith(backend, [], onRetranslate: () => chat.cancel());
        await chat.send('Translate it again.');
        await chat.approve('c1').timeout(const Duration(seconds: 5));
        expect(chat.busy, isFalse);
        expect(chat.entries.whereType<ErrorEntry>().single.message, 'Stopped.');
        await chat.send('Go on.');
        expect(results(backend)['c1'], startsWith('Stopped before'));
      });
    });

    group('the cards of a chat opened again', () {
      mpa.ToolCall edit(String id, String at, String line) => mpa.ToolCall(
        id: id,
        name: 'edit_translation',
        arguments: {
          'from': at,
          'lines': [line],
          'reason': 'Spanish',
        },
      );
      Future<EditorChat> reopen(QueueBackend backend) async {
        final chat = chatWith(backend, []);
        await chat.load();
        return chat;
      }

      List<EditProposal> cards(EditorChat chat) => [
        for (final e in chat.entries)
          if (e is ProposalEntry) e.proposal,
      ];

      test('still wait, and the model goes on once they are decided', () async {
        final chat = chatWith(
          QueueBackend([
            mpa.ToolTurn(
              text: 'Two changes.',
              toolCalls: [
                mpa.ToolCall(
                  id: 'c0',
                  name: 'read_chapter',
                  arguments: {'chapter': 1, 'from': 1, 'to': 2},
                ),
                edit('c1', 'c1.1', 'Uno.'),
                edit('c2', 'c1.2', 'Dos.'),
              ],
            ),
          ]),
          [],
        );
        await chat.send('Make it Spanish.');
        await chat.approve('c1');

        final backend = QueueBackend([say('Done.')]);
        final again = await reopen(backend);
        expect(
          again.entries.map((e) => e.runtimeType),
          chat.entries.map((e) => e.runtimeType),
        );
        expect(again.awaitingApproval, isTrue);
        expect(cards(again).first.approved, isTrue);
        final waiting = again.pendingProposals.single;
        expect(waiting.preview.rows.single.after, 'Dos.');
        expect(waiting.preview.reason, 'Spanish');

        await again.approve('c2');
        expect(await db.translationsOf('book', 0), ['Uno.', 'Dos.']);
        final results = [
          for (final m in backend.requests.single)
            if (m.toolCallId != null) (m.toolCallId, m.content),
        ];
        expect(results.map((r) => r.$1), ['c0', 'c1', 'c2']);
        expect(results.skip(1).map((r) => r.$2), everyElement(startsWith('Applied')));

        // Both edits are undone together, also after another reopening.
        final last = await reopen(QueueBackend([]));
        expect(last.awaitingApproval, isFalse);
        await last.undoTurn(last.entries.whereType<TurnEditsEntry>().single);
        expect(await db.translationsOf('book', 0), ['One.', '二です。']);
        final undone = await reopen(QueueBackend([]));
        expect(undone.entries.whereType<TurnEditsEntry>().single.undone, isTrue);
      });

      test('keep what was decided, and the one passed over can be applied', () async {
        final chat = chatWith(
          QueueBackend([
            mpa.ToolTurn(
              toolCalls: [
                edit('c1', 'c1.1', 'Uno.'),
                edit('c2', 'c1.2', 'Dos.'),
              ],
            ),
            say('Ok.'),
          ]),
          [],
        );
        await chat.send('Make it Spanish.');
        await chat.reject('c1', reason: 'too short');
        expect(cards(await reopen(QueueBackend([]))).first.approved, isFalse);
        await chat.send('What about the second?');

        final again = await reopen(QueueBackend([]));
        expect(cards(again).first.rejectReason, 'too short');
        expect(cards(again).last.skipped, isTrue);
        await again.applySkipped('c2');
        expect(await db.translationsOf('book', 0), ['One.', 'Dos.']);
        final last = await reopen(QueueBackend([]));
        expect(cards(last).last.approved, isTrue);

        await last.startNew();
        expect((await reopen(QueueBackend([]))).entries, isEmpty);
      });

      test('are not applied over text that changed since', () async {
        final chat = chatWith(
          QueueBackend([
            mpa.ToolTurn(toolCalls: [edit('c1', 'c1.1', 'Uno.')]),
          ]),
          [],
        );
        await chat.send('Make it Spanish.');
        await repo.replaceParagraphs(
          bookId: 'book',
          chapterIndex: 0,
          from: 1,
          to: 1,
          lines: ['By hand.'],
          glossary: glossary,
        );
        final again = await reopen(QueueBackend([say('Ok.')]));
        await again.approve('c1');
        expect(await db.translationsOf('book', 0), ['By hand.', '二です。']);
        expect(again.entries.whereType<ErrorEntry>(), hasLength(1));
      });

      test('stay when their turn no longer fits the model\'s context', () async {
        final chat = chatWith(
          QueueBackend([
            mpa.ToolTurn(toolCalls: [edit('c1', 'c1.1', 'Uno.')]),
            for (var i = 0; i < 6; i++) say('word ' * 4000),
          ]),
          [],
          contextLength: 16000,
        );
        await chat.send('Make it Spanish.');
        await chat.approve('c1');
        for (var i = 0; i < 5; i++) {
          await chat.send('Go on.');
        }
        expect(chat.contextUsage.dropped, greaterThan(0));
        final again = await reopen(QueueBackend([]));
        expect(cards(again).single.approved, isTrue);
        expect(again.entries.whereType<UserEntry>(), hasLength(6));
      });
    });

    test('a new message while an edit waits gets one answer, after it', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('It means one.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      expect(chat.awaitingApproval, isTrue);
      final proposal = chat.pendingProposals.single;

      await chat.send('Actually, what does it mean?');

      // The model was asked once more, not once for the proposal and once
      // for the message.
      expect(backend.requests, hasLength(2));
      final request = backend.requests.last;
      expect(request.last.role, 'user');
      expect(request.last.content, 'Actually, what does it mean?');
      final result = request[request.length - 2];
      expect(result.toolCallId, 'c1');
      expect(result.content, startsWith('Not applied'));

      expect(chat.awaitingApproval, isFalse);
      expect(proposal.approved, isFalse);
      expect(proposal.skipped, isTrue);
      final kinds = chat.entries.map((e) => e.runtimeType).toList();
      expect(kinds, [UserEntry, ProposalEntry, UserEntry, AssistantEntry]);
      expect(chat.entries.whereType<AssistantEntry>().single.text, 'It means one.');
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
    });

    test('an edit asked about can still be applied, and undone', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('It means one.'),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      final proposal = chat.pendingProposals.single;
      await chat.send('What does it mean?');
      expect(proposal.skipped, isTrue);

      await chat.applySkipped('c1');
      expect(proposal.approved, isTrue);
      expect(proposal.applyError, isNull);
      expect(await db.translationsOf('book', 0), ['Uno.', '二です。']);
      // Applying asks the model nothing, but its next request says so.
      expect(backend.requests, hasLength(2));
      await chat.send('Thanks.');
      expect(
        backend.requests.last.map((m) => m.content),
        contains(startsWith('[The user applied the change')),
      );

      await chat.undoTurn(chat.entries.whereType<TurnEditsEntry>().single);
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
    });

    test('an edit asked about can still be rejected, with a reason', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('It means one.'),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      final proposal = chat.pendingProposals.single;
      await chat.send('What does it mean?');

      await chat.reject('c1', reason: 'Too literal');
      expect(proposal.approved, isFalse);
      expect(proposal.skipped, isFalse);
      expect(proposal.rejectReason, 'Too literal');
      // Rejected for good: it can't be applied any more.
      await chat.applySkipped('c1');
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
      // Rejecting asks the model nothing, but its next request says so.
      expect(backend.requests, hasLength(2));
      await chat.send('Thanks.');
      expect(
        backend.requests.last.map((m) => m.content),
        contains(
          allOf(
            startsWith('[The user rejected the change'),
            contains('Too literal'),
          ),
        ),
      );
    });

    test('an edit asked about can be rejected while the answer comes', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('It means one.'),
        say('Done.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      final proposal = chat.pendingProposals.single;
      final hold = backend.hold = Completer<void>();
      final answer = chat.send('What does it mean?');
      while (backend.requests.length < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(chat.busy, isTrue);
      await chat.reject('c1');
      expect(proposal.skipped, isFalse);
      hold.complete();
      await answer;

      await chat.send('Thanks.');
      final said = backend.requests.last.map((m) => m.content).toList();
      final note = said.indexWhere(
        (c) => c.startsWith('[The user rejected the change'),
      );
      expect(note, greaterThan(said.indexOf('It means one.')));
      expect(said.last, 'Thanks.');
    });

    test('a second message or another chat waits while one is put together', () async {
      final chat = chatWith(QueueBackend([say('Hello.')]), []);
      final first = chat.send('Hi');
      expect(chat.busy, isTrue);
      await Future.wait([chat.send('Hi again'), chat.startNew()]);
      await first;
      expect(
        [for (final e in chat.entries) if (e is UserEntry) e.text],
        ['Hi'],
      );
      expect(chat.busy, isFalse);
    });

    test('an edit asked about is not applied over newer text', () async {
      final chat = chatWith(QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        say('It means one.'),
      ]), []);
      await chat.send('Make it Spanish.');
      final proposal = chat.pendingProposals.single;
      await chat.send('What does it mean?');
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 1,
        to: 1,
        lines: ['Single.'],
        glossary: glossary,
      );
      // Trying twice makes no difference.
      for (var i = 0; i < 2; i++) {
        await chat.applySkipped('c1');
        expect(proposal.approved, isFalse);
        expect(proposal.applyError, isNotNull);
      }
      expect(await db.translationsOf('book', 0), ['Single.', '二です。']);
    });

    test('an old edit applied while another waits reaches the model later', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        call('c2', 'edit_translation', {'from': 'c1.2', 'lines': ['Dos.']}),
        say('Applied.'),
        say('Fine.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Make it Spanish.');
      await chat.send('And the second?');
      expect(chat.awaitingApproval, isTrue);
      await chat.applySkipped('c1');
      await chat.approve('c2');
      expect(await db.translationsOf('book', 0), ['Uno.', 'Dos.']);
      // A call is still followed by its result.
      expect(backend.requests[2].last.toolCallId, 'c2');
      await chat.send('Thanks.');
      expect(
        backend.requests.last.map((m) => m.content),
        contains(startsWith('[The user applied the change')),
      );
    });

    test('a stored conversation with an unanswered edit can go on', () async {
      final chat = chatWith(QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
      ]), []);
      await chat.send('Make it Spanish.');
      final backend = QueueBackend([say('Sure.')]);
      final again = chatWith(backend, []);
      await again.load();
      await again.send('Hello?');
      final request = backend.requests.single;
      expect(request[request.length - 2].toolCallId, 'c1');
      expect(request.last.content, 'Hello?');
    });

    test('Discuss mode cannot edit, but can flag issues', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.1', 'lines': ['Uno.']}),
        call('c2', 'flag_issue', {
          'paragraph': 'c1.2',
          'severity': 'warning',
          'message': 'Untranslated',
          'suggestion': 'It is two.',
        }),
        say('Flagged it.'),
      ]);
      final chat = chatWith(backend, [])..setMode(EditorMode.discuss);
      await chat.send('What is wrong here?');

      expect(chat.awaitingApproval, isFalse);
      expect(backend.requests[1].last.content, contains('disabled'));
      final chapter = await repo.chapter('book', 0);
      expect(await db.translationsOf('book', 0), ['One.', '二です。']);
      final flagged = chapter.issues.single;
      expect(flagged.origin, IssueOrigin.review);
      expect(flagged.suggestion, 'It is two.');
    });

    test('a note the assistant fixes in the same reply closes when the edit applies', () async {
      final backend = QueueBackend([
        mpa.ToolTurn(toolCalls: [
          mpa.ToolCall(id: 'c1', name: 'flag_issue', arguments: {
            'paragraph': 'c1.2',
            'severity': 'warning',
            'message': 'Untranslated',
          }),
          mpa.ToolCall(id: 'c2', name: 'edit_translation', arguments: {
            'from': 'c1.2',
            'lines': ['It is two, really.'],
          }),
        ]),
        say('Fixed.'),
      ]);
      final chat = chatWith(backend, []);
      await chat.send('Check it.');
      expect((await repo.chapter('book', 0)).issues.map((i) => i.origin),
          contains(IssueOrigin.review));
      await chat.approve('c2');
      final chapter = await repo.chapter('book', 0);
      expect(await db.translationsOf('book', 0), ['One.', 'It is two, really.']);
      expect(chapter.issues, isEmpty);
    });

    test('flagging a paragraph already edited this turn records nothing', () async {
      final backend = QueueBackend([
        call('c1', 'edit_translation', {'from': 'c1.2', 'lines': ['It is two.']}),
        call('c2', 'flag_issue', {
          'paragraph': 'c1.2',
          'severity': 'warning',
          'message': 'Was untranslated',
        }),
        say('Fixed.'),
      ]);
      final chat = chatWith(backend, [])..autoApprove = true;
      await chat.send('Fix it.');
      expect((await repo.chapter('book', 0)).issues, isEmpty);
      final result = backend.requests.last.lastWhere((m) => m.toolCallId == 'c2');
      expect(result.content, contains('No note recorded'));

      // A later turn can flag it again.
      final next = chatWith(QueueBackend([
        call('c3', 'flag_issue', {
          'paragraph': 'c1.2',
          'severity': 'info',
          'message': 'Tone',
        }),
        say('Noted.'),
      ]), []);
      await next.load();
      await next.send('Anything else?');
      expect((await repo.chapter('book', 0)).issues.single.message, 'Tone');
    });

    test('the conversation is stored and loaded again', () async {
      final chat = chatWith(QueueBackend([say('Hello.')]), []);
      await chat.send('Hi');
      final again = chatWith(QueueBackend([]), []);
      await again.load();
      expect(again.entries.whereType<UserEntry>().single.text, 'Hi');
      expect(again.entries.whereType<AssistantEntry>().single.text, 'Hello.');
    });

    test('each message says what is open in Review, outside the system message', () async {
      ReviewPosition? where = const ReviewPosition(
        chapterIndex: 0,
        label: 'Chapter 1 · Prologue',
        paragraphCount: 2,
        firstVisible: 'c1.1',
        lastVisible: 'c1.2',
        selected: 'c1.2',
      );
      final backend = QueueBackend([say('Yes.'), say('Ok.')]);
      final chat = chatWith(backend, [], position: () => where)
        ..setMode(EditorMode.discuss);
      await chat.send('Is this chapter fine?');

      final sent = backend.requests.first;
      expect(sent.first.content, editorSystemPrompt);
      expect(
        sent.last.content,
        '[Open in Review: Chapter 1 · Prologue; on screen c1.1–c1.2 of 2 '
        'paragraphs; selected c1.2.]\n'
        '[Discuss mode: do not edit.]\n'
        'Is this chapter fine?',
      );

      where = null;
      chat.setMode(EditorMode.edit);
      await chat.send('Thanks');
      expect(backend.requests.last.last.content, 'Thanks');

      // The stored chat shows only what the person typed.
      final again = chatWith(QueueBackend([]), []);
      await again.load();
      final shown = again.entries.whereType<UserEntry>().toList();
      expect(shown.first.text, 'Is this chapter fine?');
      expect(shown.first.mode, EditorMode.discuss);
      expect(shown.last.text, 'Thanks');
    });

    test('of several same words in an added paragraph the ones meant are marked', () async {
      final backend = QueueBackend([say('Him.')]);
      final chat = chatWith(backend, [])..setMode(EditorMode.discuss);
      await chat.send('Who?', added: [
        AddedParagraph(
          chapterIndex: 0,
          number: 2,
          words: '彼',
          place: SelectedPlace.of('彼は彼に会った。', 2, 3),
        ),
      ]);
      expect(
        backend.requests.first.last.content,
        contains('Selected in it: "彼"\n${SelectedPlace.of('彼は彼に会った。', 2, 3)!.told}\n[End'),
      );
      // Read back, the words are still found.
      expect(chat.entries.whereType<UserEntry>().single.words, {'c1.2': '彼'});
    });

    test('added paragraphs go with the message and show as aliases', () async {
      final backend = QueueBackend([say('Looks fine.')]);
      final chat = chatWith(backend, [])..setMode(EditorMode.discuss);
      await chat.send('Is this right?', added: const [
        AddedParagraph(chapterIndex: 0, number: 2, preview: '二です。', words: '二'),
        AddedParagraph(chapterIndex: 0, number: 9),
      ]);

      expect(
        backend.requests.first.last.content,
        '[Paragraphs the user added: c1.2, c1.9]\n'
        'c1.2\n'
        'Japanese: 二です。\n'
        'English: 二です。\n'
        'Selected in it: "二"\n'
        'c1.9\n'
        '(This paragraph no longer exists.)\n'
        '[End of added paragraphs]\n'
        '[Discuss mode: do not edit.]\n'
        'Is this right?',
      );
      expect(chat.entries.whereType<UserEntry>().single.added, ['c1.2', 'c1.9']);

      final again = chatWith(QueueBackend([]), []);
      await again.load();
      final shown = again.entries.whereType<UserEntry>().single;
      expect(shown.text, 'Is this right?');
      expect(shown.mode, EditorMode.discuss);
      expect(shown.added, ['c1.2', 'c1.9']);
    });

    test('old turns leave the model\'s context whole, the system message stays', () async {
      final long = 'word ' * 2400; // about 4,800 estimated tokens
      final backend = QueueBackend([for (var i = 0; i < 6; i++) say('$i $long')]);
      final chat = chatWith(backend, [], contextLength: 16000);
      for (var i = 0; i < 6; i++) {
        await chat.send('Question $i');
      }

      final last = backend.requests.last;
      expect(last.first.role, 'system');
      expect(last[1].role, 'user');
      expect(last.length, lessThan(backend.requests[2].length + 3 * 2));
      expect(last.map((m) => m.content), isNot(contains('Question 0')));
      expect(last.last.content, 'Question 5');
      // The person still sees the whole chat.
      expect(chat.entries.whereType<UserEntry>(), hasLength(6));
    });

    test('a tool result too long for the context is cut with a note', () {
      final cut = capToolResult(
        mpa.ToolResult(toolCallId: 'c', content: List.filled(50, 'a line of text').join('\n')),
        100,
      );
      expect(cut.content.length, lessThan(320));
      expect(cut.content, contains('Cut here'));
      expect(cut.content.split('\n').first, 'a line of text');
    });
  });

  group('foldToolRuns', () {
    ToolEntry tool(String id, {bool failed = false}) =>
        ToolEntry(id, id, done: true, failed: failed);

    test('folds finished runs of two or more tool rows', () {
      final entries = <EditorEntry>[
        UserEntry('u', 'Check it.'),
        tool('t1'),
        tool('t2', failed: true),
        AssistantEntry('a', 'Looked.'),
        tool('t3'),
        AssistantEntry('b', 'Done.'),
      ];
      final shown = foldToolRuns(entries, busy: false);
      expect(shown.map((e) => e.runtimeType), [
        UserEntry,
        ToolGroupEntry,
        AssistantEntry,
        ToolEntry,
        AssistantEntry,
      ]);
      final group = shown[1] as ToolGroupEntry;
      expect(group.tools.map((t) => t.id), ['t1', 't2']);
      expect(group.failedCount, 1);
      expect(group.id, 'tools-t1');
    });

    test('the run still in progress stays open', () {
      final entries = <EditorEntry>[
        UserEntry('u', 'Check it.'),
        tool('t1'),
        tool('t2'),
      ];
      expect(foldToolRuns(entries, busy: true).whereType<ToolEntry>(), hasLength(2));
      expect(foldToolRuns(entries, busy: false).last, isA<ToolGroupEntry>());
    });
  });
}
