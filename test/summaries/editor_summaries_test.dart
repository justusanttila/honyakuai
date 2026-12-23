import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_explainer.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

mpa.ToolTurn call(String id, String name, Map<String, dynamic> args) =>
    mpa.ToolTurn(
      toolCalls: [mpa.ToolCall(id: id, name: name, arguments: args)],
    );

final done = mpa.ToolTurn(text: 'Done.');

void main() {
  late AppDatabase db;
  late ReviewRepository repo;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db.seedBook('book');
    for (final (i, line) in [
      'Rin lends Kaito the sword.',
      null,
      'Kaito loses the sword.',
    ].indexed) {
      final id = await db.seedChapter('book', i, [
        ('一。', 'One.'),
        ('二。', 'Two.'),
      ]);
      if (line == null) continue;
      final row = (await db.chapterText(id))!.paragraph(2)!.id;
      await db.summariesDao.setLine(row, line);
    }
  });
  tearDown(() => db.close());

  EditorWorkspace workspace({({int chapterIndex, int number})? before}) =>
      EditorWorkspace(
        bookId: 'book',
        repository: repo,
        loadGlossary: () async => const [],
        saveGlossary: (_) async {},
        retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
        onEdit: (_) {},
        summariesBefore: before,
      );

  EditorChat chat(QueueBackend backend) => EditorChat(
    contextLength: () => 128000,
    workspace: workspace(),
    backend: backend,
    model: 'm',
    database: db,
  );

  /// What the model gets back from read_summaries.
  Future<String> read(
    Map<String, dynamic> args, {
    ({int chapterIndex, int number})? before,
    int budget = 24000,
  }) async {
    final ws = workspace(before: before)..resultCharBudget = budget;
    final tool = buildEditorTools(
      ws,
      EditorMode.edit,
      LanguagePair.japaneseToEnglish,
    ).firstWhere((t) => t.definition.name == 'read_summaries');
    final result = await tool.handler(
      mpa.ToolCall(id: 'c1', name: 'read_summaries', arguments: args),
    );
    return result.content;
  }

  Future<List<String>> lines() async => [
    for (final l in await repo.summaries('book')) '${l.alias} ${l.text}',
  ];

  test(
    'read_summaries lists the lines and says which chapters have none',
    () async {
      final all = await read({});
      expect(all, contains('- c1.2: Rin lends Kaito the sword.'));
      expect(all, contains('- c3.2: Kaito loses the sword.'));
      expect(all, matches(RegExp(r'without|no summary', caseSensitive: false)));

      expect(await read({'to': 2}), isNot(contains('loses')));
      final about = await read({'about': 'lends'});
      expect(about, contains('c1.2'));
      expect(about, isNot(contains('c3.2')));
    },
  );

  test('what is read with the reader ends at the passage', () async {
    final text = await read({}, before: (chapterIndex: 2, number: 2));
    expect(text, contains('c1.2'));
    expect(text, isNot(contains('loses')));

    // The Ask panel's conversation gives the tool that end.
    final backend = QueueBackend([call('c1', 'read_summaries', {}), done]);
    await EditorChat.aside(
      workspace: workspace(),
      backend: backend,
      model: 'm',
      database: db,
      systemPrompt: PassageExplainer.followUpPromptFor,
      toolNames: PassageExplainer.followUpTools,
      opening: const [],
      summariesBefore: (chapterIndex: 2, number: 2),
    ).send('Which sword?');
    expect(backend.requests[1].last.content, contains('c1.2'));
    expect(backend.requests[1].last.content, isNot(contains('loses')));
  });

  test('a list too long for one answer keeps its last chapters', () async {
    final text = await read({}, budget: 400);
    expect(text.length, lessThanOrEqualTo(400));
    final row = (await db.chapterTextAt('book', 0))!.paragraph(1)!.id;
    await db.summariesDao.setLine(row, 'x' * 380);
    final cut = await read({}, budget: 600);
    expect(cut, contains('c3.2'));
    expect(cut, isNot(contains('xxx')));
    expect(cut, contains('read_summaries with to:'));
  });

  test(
    'an edit corrects the summary with the text, and undo takes back both',
    () async {
      final c = chat(
        QueueBackend([
          call('c1', 'edit_translation', {
            'from': 'c1.2',
            'lines': ['Kaito lends Rin the sword.'],
            'summary': {'c1.2': 'Kaito lends Rin the sword.'},
          }),
          done,
        ]),
      );
      await c.send('Who lends it?');
      final card = c.pendingProposals.single;
      expect(
        card.preview.rows.map((r) => r.after),
        everyElement('Kaito lends Rin the sword.'),
      );
      expect(card.preview.rows, hasLength(2));
      expect((await lines()).first, 'c1.2 Rin lends Kaito the sword.');

      await c.approve('c1');
      expect((await lines()).first, 'c1.2 Kaito lends Rin the sword.');
      await c.undoTurn(c.entries.whereType<TurnEditsEntry>().single);
      expect((await lines()).first, 'c1.2 Rin lends Kaito the sword.');
      expect((await db.translationsOf('book', 0)).last, 'Two.');
    },
  );

  test(
    'a summary alone is corrected after approval, and can be undone',
    () async {
      final c = chat(
        QueueBackend([
          call('c1', 'edit_summary', {
            'paragraph': 'c3.2',
            'line': 'Rin loses the sword.',
          }),
          done,
        ]),
      );
      await c.send('That summary is wrong.');
      expect(c.awaitingApproval, isTrue);
      expect((await lines()).last, 'c3.2 Kaito loses the sword.');
      await c.approve('c1');
      expect((await lines()).last, 'c3.2 Rin loses the sword.');
      await c.undoTurn(c.entries.whereType<TurnEditsEntry>().single);
      expect((await lines()).last, 'c3.2 Kaito loses the sword.');
    },
  );

  test('the assistant is told how long a summary is, and held to it', () async {
    final backend = QueueBackend([
      call('c1', 'read_chapter', {'chapter': 2, 'from': 1, 'to': 99}),
      call('c2', 'edit_summary', {
        'paragraph': 'c2.1',
        'line': '- 1 Rin leaves.\n- 2 Kaito stays.',
      }),
      done,
    ]);
    final c = chat(backend);
    await c.send('Write its summary.');
    expect(
      backend.requests[1].last.content,
      contains('Summary (about 1 line for the whole chapter): none here'),
    );
    if (c.awaitingApproval) await c.approve('c2');
    expect(await lines(), hasLength(2));
    expect(backend.requests[2].last.content, contains('one sentence'));
  });
}
