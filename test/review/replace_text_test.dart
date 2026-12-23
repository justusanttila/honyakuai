import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/text_replacement.dart';
import 'package:honyakuai/features/review/presentation/widgets/editor_entry_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

mpa.ToolCall replace(
  String find,
  String replace,
  List<String> where, {
  String id = 'c1',
  Map<String, dynamic> more = const {},
}) => mpa.ToolCall(
  id: id,
  name: 'replace_text',
  arguments: {'find': find, 'replace': replace, 'where': where, ...more},
);

void main() {
  group('TextReplacement', () {
    String apply(
      String find,
      String to,
      String text, {
      bool matchCase = true,
      bool wholeWords = true,
    }) => TextReplacement(
      find: find,
      replace: to,
      matchCase: matchCase,
      wholeWords: wholeWords,
    ).applyTo(text);

    test('changes whole words, with what is attached to them', () {
      expect(
        apply('Yuki', 'Yuka', 'Yuki\'s cat saw *Yuki* and Yukiko.'),
        'Yuka\'s cat saw *Yuka* and Yukiko.',
      );
      expect(apply('cafe', 'bar', 'cafeé cafe'), 'cafeé bar');
      expect(apply('Yuki', 'Yuka', 'Yukiko', wholeWords: false), 'Yukako');
    });

    test('takes both texts as they are written', () {
      expect(apply('Wait... (no)', r'$1 \n', 'Wait... (no)!'), r'$1 \n!');
      expect(apply('hero', 'x', 'Hero hero'), 'Hero x');
      expect(apply('hero', 'x', 'Hero hero', matchCase: false), 'x x');
      expect(() => apply(' ', 'x', 'a b'), throwsArgumentError);
    });

    test('finds words in scripts without spaces', () {
      expect(apply('小雪', '小雨', '我叫小雪吧'), '我叫小雨吧');
    });

    test('leaves the marks of pictures alone', () {
      const text = 'Room 2 {{IMG:2}}';
      final two = TextReplacement(find: '2', replace: 'two');
      expect(two.applyTo(text), 'Room two {{IMG:2}}');
      expect(two.countIn(text), 1);
    });
  });

  group('replace_text', () {
    late AppDatabase db;
    late ReviewRepository repo;
    final busy = <int>{};

    setUp(() async {
      busy.clear();
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      repo = ReviewRepository(
        database: db,
        isChapterBusy: (_, index) => busy.contains(index),
      );
      await db.seedBook('book');
      await db.seedChapter('book', 0, [
        ('一。', 'Yukki ran. Yukki fell.'),
        ('二。', 'Nobody saw.'),
        ('三。', null),
      ]);
      await db.seedChapter('book', 1, [
        ('四。', 'It was Yukki.'),
        ('五。', 'The Yukkis left.'),
      ]);
    });
    tearDown(() => db.close());

    EditorChat chatWith(QueueBackend backend) => EditorChat(
      workspace: EditorWorkspace(
        bookId: 'book',
        repository: repo,
        loadGlossary: () async => <GlossaryEntry>[],
        saveGlossary: (_) async {},
        retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
        onEdit: (_) {},
      ),
      backend: backend,
      model: 'm',
      database: db,
    );

    Future<(EditorChat, QueueBackend)> ask(
      List<mpa.ToolCall> calls, {
      List<mpa.ToolTurn> then = const [],
    }) async {
      final backend = QueueBackend([
        mpa.ToolTurn(toolCalls: calls),
        ...then,
        mpa.ToolTurn(text: 'Done.'),
      ]);
      final chat = chatWith(backend);
      await chat.send('Call her Yuki.');
      return (chat, backend);
    }

    String answer(QueueBackend backend, [String id = 'c1']) =>
        backend.requests.last.lastWhere((m) => m.toolCallId == id).content;

    Future<List<String?>> book() async => [
      ...await db.translationsOf('book', 0),
      ...await db.translationsOf('book', 1),
    ];

    test('changes the whole book as one card and is undone as one', () async {
      final before = await book();
      final (chat, _) = await ask([
        replace('Yukki', 'Yuki', ['book']),
      ]);
      final card = chat.pendingProposals.single;
      expect(card.preview.title, 'Replace “Yukki” with “Yuki”');
      expect(card.preview.reason, '3 places in 2 paragraphs of 2 chapters.');
      expect(card.preview.rows.map((r) => r.alias), ['c1.1', 'c2.1']);
      expect(await book(), before);

      await chat.approve('c1');
      expect((await book()).whereType<String>().where((t) => t.isNotEmpty), [
        'Yuki ran. Yuki fell.',
        'Nobody saw.',
        'It was Yuki.',
        'The Yukkis left.',
      ]);

      await chat.undoTurn(chat.entries.whereType<TurnEditsEntry>().single);
      expect(await book(), before);
    });

    test('keeps to the places named', () async {
      final (chat, _) = await ask([
        replace(
          'Yukki',
          'Yuki',
          ['c1', 'c2.1'],
          more: {
            'except': ['c1.1'],
          },
        ),
      ]);
      expect(chat.pendingProposals.single.preview.rows.single.alias, 'c2.1');
    });

    test('goes back to the model when there is nothing to change', () async {
      final (chat, backend) = await ask([
        replace('yukki', 'Yuki', ['c1']),
      ]);
      expect(chat.pendingProposals, isEmpty);
      expect(answer(backend), contains('c1.1: see match_case'));
    });

    test('is refused where it would leave a paragraph empty', () async {
      final (_, backend) = await ask([
        replace('Nobody saw.', '', ['book']),
      ]);
      expect(answer(backend), contains('would leave c1.2 empty'));
    });

    test('leaves a paragraph that changed after the card was shown, also '
        'when the chat was opened again', () async {
      await ask([
        replace('Yukki', 'Yuki', ['book']),
      ]);
      Future<void> write(int chapter, int number, String line) =>
          repo.replaceParagraphs(
            bookId: 'book',
            chapterIndex: chapter,
            from: number,
            to: number,
            lines: [line],
            glossary: const [],
          );
      await write(0, 1, 'Yukki walked.');
      // Has the name only now, so the card did not show it.
      await write(1, 2, 'Yukki left.');

      final backend = QueueBackend([mpa.ToolTurn(text: 'Done.')]);
      final chat = chatWith(backend);
      await chat.load();
      await chat.approve('c1');
      expect((await db.translationsOf('book', 0)).first, 'Yukki walked.');
      expect(await db.translationsOf('book', 1), [
        'It was Yuki.',
        'Yukki left.',
      ]);
      expect(answer(backend), contains('c1.1, c2.2'));
    });

    test('proposed twice in one reply changes the text once', () async {
      final (chat, backend) = await ask([
        replace('Yukki', 'little Yukki', ['c2']),
        replace('Yukki', 'little Yukki', ['c2'], id: 'c2'),
      ]);
      await chat.approveAll();
      expect(
        (await db.translationsOf('book', 1)).first,
        'It was little Yukki.',
      );
      expect(answer(backend, 'c2'), startsWith('Not applied.'));
    });

    test('says which chapter it could not change', () async {
      final (chat, backend) = await ask([
        replace('Yukki', 'Yuki', ['book']),
      ]);
      busy.add(0);
      await chat.approve('c1');
      expect((await db.translationsOf('book', 1)).first, 'It was Yuki.');
      expect(answer(backend), startsWith('Applied:'));
      expect(answer(backend), contains('Chapter 1 is being translated'));
    });
  });

  testWidgets('a long replacement shows a few paragraphs until all are asked '
      'for', (tester) async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final chat = EditorChat(
      workspace: EditorWorkspace(
        bookId: 'book',
        repository: ReviewRepository(database: db),
        loadGlossary: () async => <GlossaryEntry>[],
        saveGlossary: (_) async {},
        retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
        onEdit: (_) {},
      ),
      backend: QueueBackend([]),
      model: 'm',
      database: db,
    );
    final entry = ProposalEntry(
      'p',
      EditProposal(
        call: replace('a', 'b', ['book']),
        preview: EditPreview(
          title: 'Replace “a” with “b”',
          rows: [
            for (var i = 1; i <= 9; i++)
              (alias: 'c1.$i', source: '一', before: 'a', after: 'b'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            key: const ValueKey('list'),
            child: EditorEntryView(entry: entry, chat: chat),
          ),
        ),
      ),
    );
    expect(find.textContaining('c1.3'), findsOneWidget);
    expect(find.textContaining('c1.4'), findsNothing);
    await tester.tap(find.text('Show all 9 paragraphs'));
    await tester.pump();
    expect(find.textContaining('c1.9'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(db.close);
  });
}
