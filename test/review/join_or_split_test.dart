import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  late EditorWorkspace ws;
  late List<TranslationEdit> edits;

  // The original breaks one sentence over c1.2 and c1.3.
  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    edits = [];
    ws = EditorWorkspace(
      bookId: 'book',
      repository: repo,
      loadGlossary: () async => const [],
      saveGlossary: (_) async {},
      retranslate: (_, _, _, {onlyMissing = false}) async => '',
      onEdit: edits.add,
    );
    await db.seedBook('book');
    await db.seedChapter('book', 0, [
      ('僕は眺めていた。', 'I watched.'),
      ('彼女は隣の', 'She was next to'),
      ('子と話した。', 'the girl talked.'),
      ('またね。', 'See you.'),
    ]);
  });
  tearDown(() => db.close());

  mpa.ToolCall call(Map<String, dynamic> arguments, {String id = 'j'}) =>
      mpa.ToolCall(id: id, name: 'join_or_split', arguments: arguments);

  Future<mpa.ToolResult> run(mpa.ToolCall call) => buildEditorTools(
    ws,
    EditorMode.edit,
  ).singleWhere((t) => t.definition.name == call.name).handler(call);

  Future<List<(String, String?)>> paragraphs() async => [
    for (final p in (await repo.chapter('book', 0)).document.paragraphs)
      (p.alias, p.translation),
  ];

  final join = call({
    'action': 'join',
    'from': 'c1.2',
    'lines': ['She talked to the girl next to her.'],
  });
  const joined = [
    ('c1.1', 'I watched.'),
    ('c1.2', 'She talked to the girl next to her.'),
    ('c1.4', 'See you.'),
  ];

  test('a join shows one card, writes the whole sentence and has one '
      'undo', () async {
    expect(editorMutatingTools, contains('join_or_split'));
    final before = await paragraphs();
    final preview = await previewCall(ws, join);
    expect(preview.error, isNull);
    expect(preview.title, 'Join c1.2 to c1.3 into one paragraph');
    expect(preview.rows.single.source, '彼女は隣の子と話した。');
    expect(preview.rows.single.before, 'She was next to\nthe girl talked.');
    expect(await paragraphs(), before);

    final result = await run(join);
    expect(result.isError, isFalse);
    expect(result.content, contains('It is c1.2 now'));
    expect(await paragraphs(), joined);

    await repo.undo('book', edits.single, const []);
    expect(await paragraphs(), before);
  });

  test('a joined paragraph comes apart with a line for each, and Undo joins '
      'it again', () async {
    await run(join);
    // The model can't see where the lines were cut, so it is told.
    final wrong = await previewCall(
      ws,
      call({
        'action': 'split',
        'from': 'c1.2',
        'lines': ['She talked.'],
      }),
    );
    expect(wrong.error, contains('c1.2: 彼女は隣の\nc1.3: 子と話した。'));

    final split = call({
      'action': 'split',
      'from': 'c1.2',
      'lines': ['She, to the', 'girl beside her, talked.'],
    }, id: 's');
    final preview = await previewCall(ws, split);
    expect(preview.error, isNull);
    expect(preview.title, 'Split c1.2 into 2 paragraphs');
    final result = await run(split);
    expect(result.content, contains('They are c1.2, c1.3 now'));
    expect((await paragraphs()).sublist(1, 3), [
      ('c1.2', 'She, to the'),
      ('c1.3', 'girl beside her, talked.'),
    ]);

    await repo.undo('book', edits.last, const []);
    expect(await paragraphs(), joined);
  });

  test('what cannot be joined or split goes back to the model', () async {
    Future<String?> error(Map<String, dynamic> arguments) async =>
        (await previewCall(ws, call(arguments))).error;
    expect(
      await error({
        'action': 'split',
        'from': 'c1.1',
        'lines': ['I', 'watched.'],
      }),
      contains('one line of the original'),
    );
    expect(
      await error({
        'action': 'join',
        'from': 'c1.4',
        'lines': ['See you.'],
      }),
      contains('last of its chapter'),
    );
    expect(
      await error({
        'action': 'join',
        'from': 'c1.2',
        'to': 'c1.3',
        'lines': ['She was', 'talking.'],
      }),
      contains('exactly 1 entry'),
    );
    expect(
      await error({
        'action': 'join',
        'from': 'c1.3',
        'to': 'c1.2',
        'lines': ['x'],
      }),
      isNotNull,
    );
  });

  test('a paragraph changed since the card was shown is left alone', () async {
    await previewCall(ws, join);
    await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 3,
      to: 3,
      lines: ['a girl.'],
      glossary: const [],
    );
    final before = await paragraphs();
    final result = await run(join);
    expect(result.isError, isTrue);
    expect(await paragraphs(), before);
  });
}
