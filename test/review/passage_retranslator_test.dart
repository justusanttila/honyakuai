import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  final glossary = [GlossaryEntry(term: 'リン', preferredEnglish: 'Rin')];

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db.seedBook('book');
    await db.seedChapter('book', 0, [
      ('一。', 'One.'),
      ('リンは笑った。', 'リン laughed.'),
      ('三。', 'Three.'),
    ]);
    await repo.recheck('book', 0, glossary);
  });
  tearDown(() => db.close());

  test('finds flagged paragraphs by kind', () async {
    final chapters = await repo.openChapters('book', {0});
    expect(
      {for (final issue in chapters.single.issues) issue.code},
      {PassageFlagKind.leftoverJapanese, PassageFlagKind.glossary},
    );

    final targets = flaggedPassages(
      chapters,
      kinds: {PassageFlagKind.leftoverJapanese},
    );
    expect(targets.map((t) => t.alias), ['c1.2']);
    expect(targets.single.reasons.single, contains('Japanese'));
    expect(flaggedPassages(chapters, aliases: {'c1.3'}).map((t) => t.alias), [
      'c1.3',
    ]);
  });

  test('Fix flagged leaves glossary notes out while anything else is '
      'flagged', () async {
    var toFix = issuesToFix(await repo.chapters('book'));
    expect(toFix.keys, ['c1.2']);
    expect(toFix['c1.2']!.single.code, PassageFlagKind.leftoverJapanese);

    await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 2,
      to: 2,
      lines: ['Lynn laughed.'],
      glossary: glossary,
    );
    toFix = issuesToFix(await repo.chapters('book'));
    expect(toFix['c1.2']!.single.code, PassageFlagKind.glossary);
  });

  test(
    'translates only the flagged paragraph, clears its flags, and can be undone',
    () async {
      String? prompt;
      final retranslator = PassageRetranslator(
        repository: repo,
        bookId: 'book',
        model: (system, user, {required maxTokens, cancelToken}) async {
          prompt = user;
          return {'c1.2': 'Rin laughed.', 'c1.1': 'Not asked for.'};
        },
      );
      final chapters = await repo.openChapters('book', {0});
      final result = await retranslator.run(
        flaggedPassages(chapters),
        glossary: () async => glossary,
      );

      expect(prompt, contains('c1.2 FIX'));
      expect(prompt, contains('c1.1 (context)'));
      expect(prompt, contains('リン → Rin'));
      expect(result.changed, 1);
      expect(result.stillJapanese, isEmpty);
      final chapter = await repo.chapter('book', 0);
      expect(await db.translationsOf('book', 0), [
        'One.',
        'Rin laughed.',
        'Three.',
      ]);
      expect(chapter.issues, isEmpty);

      await repo.undo('book', result.edits.single, glossary);
      expect(await db.translationsOf('book', 0), [
        'One.',
        'リン laughed.',
        'Three.',
      ]);
    },
  );

  test('reports paragraphs that still hold Japanese or got no line', () async {
    final retranslator = PassageRetranslator(
      repository: repo,
      bookId: 'book',
      model: (system, user, {required maxTokens, cancelToken}) async => {
        'c1.2': 'リン laughed again.',
      },
    );
    final result = await retranslator.run(
      flaggedPassages(
        await repo.openChapters('book', {0}),
        aliases: {'c1.2', 'c1.3'},
      ),
      glossary: () async => glossary,
    );
    expect(result.stillJapanese, ['c1.2']);
    expect(result.skipped, ['c1.3']);
    expect(result.summary(), contains('still contain Japanese'));
  });

  test('reads text answers from models without tool calls', () {
    expect(
      PassageRetranslator.parseLines(
        'c1.2: Rin laughed.\n⟦c1.3⟧ Three.\nnoise',
      ),
      {'c1.2': 'Rin laughed.', 'c1.3': 'Three.'},
    );
    expect(
      passagesFromToolArguments({
        'passages': [
          {'paragraph': '⟦c1.2⟧', 'english': 'Rin laughed.'},
        ],
      }),
      {'c1.2': 'Rin laughed.'},
    );
  });

  test('an ignored glossary flag stays hidden after an edit', () async {
    final flag = (await repo.chapter(
      'book',
      0,
    )).issues.singleWhere((i) => i.code == 'glossary');
    await repo.ignoreIssue('book', 0, flag);
    await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 2,
      to: 2,
      lines: ['She laughed.'],
      glossary: glossary,
    );
    final chapter = await repo.chapter('book', 0);
    expect(chapter.issues, isEmpty);
    expect(chapter.status, ReviewStatus.clean);
  });

  test('the assistant redoes flagged passages after approval', () async {
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c1',
            name: 'retranslate_passages',
            arguments: {
              'flags': ['leftover_japanese'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(text: 'Done.'),
    ]);
    final edits = <TranslationEdit>[];
    final chat = EditorChat(
      contextLength: () => 128000,
      workspace: EditorWorkspace(
        bookId: 'book',
        repository: repo,
        loadGlossary: () async => glossary,
        saveGlossary: (_) async {},
        retranslate: (_, _, _, {onlyMissing = false}) async => 'done',
        retranslatePassages: (targets, cancelToken, turnId) =>
            PassageRetranslator(
              repository: repo,
              bookId: 'book',
              model: (system, user, {required maxTokens, cancelToken}) async =>
                  {for (final t in targets) t.alias: 'Rin laughed.'},
            ).run(targets, glossary: () async => glossary, turnId: turnId),
        onEdit: edits.add,
      ),
      backend: backend,
      model: 'm',
      database: db,
    );
    await chat.send('Fix the leftover Japanese.');
    expect(chat.awaitingApproval, isTrue);
    await chat.approve(chat.pendingProposals.single.call.id);
    expect(edits, hasLength(1));
    expect(await db.translationsOf('book', 0), [
      'One.',
      'Rin laughed.',
      'Three.',
    ]);
    expect(
      backend.requests.last.last.content,
      contains('Translated 1 passage again'),
    );
  });
}
