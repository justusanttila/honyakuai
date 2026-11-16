import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/editor_chat.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  final glossary = [GlossaryEntry(term: 'リン', preferredEnglish: 'Rin')];

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'book',
            title: 'Book',
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
          ),
        );
    final id = await db.batchesDao.insertBatch(
      BatchesCompanion.insert(
        bookId: 'book',
        batchIndex: 1,
        batchType: 'content',
        originalText: '<p>一。</p><p>リンは笑った。</p><p>三。</p>',
        translatedText: '',
      ),
    );
    await db.batchesDao.saveReviewedTranslation(
      id,
      translatedText: '',
      sourceMarkdown: BatchDocument.encodePages(['一。\nリンは笑った。\n三。']),
      translatedMarkdown: BatchDocument.encodePages([
        'One.\nリン laughed.\nThree.',
      ]),
      reviewStatus: ReviewStatus.needsReview,
      issues: '[]',
      isTranslated: true,
    );
    await repo.recheck('book', 1, glossary);
  });
  tearDown(() => db.close());

  test('finds flagged paragraphs by kind', () async {
    final batches = await repo.batches('book');
    final counts = flaggedCounts(batches);
    expect(counts[PassageFlagKind.leftoverJapanese], 1);
    expect(counts[PassageFlagKind.glossary], 1);

    final targets = flaggedPassages(
      batches,
      kinds: {PassageFlagKind.leftoverJapanese},
    );
    expect(targets.map((t) => t.alias), ['b1.2']);
    expect(targets.single.reasons.single, contains('Japanese'));
    expect(flaggedPassages(batches, aliases: {'b1.3'}).map((t) => t.alias), [
      'b1.3',
    ]);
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
          return {'b1.2': 'Rin laughed.', 'b1.1': 'Not asked for.'};
        },
      );
      final batches = await repo.batches('book');
      final result = await retranslator.run(
        flaggedPassages(batches),
        glossary: () async => glossary,
      );

      expect(prompt, contains('b1.2 FIX'));
      expect(prompt, contains('b1.1 (context)'));
      expect(prompt, contains('リン → Rin'));
      expect(result.changed, 1);
      expect(result.stillJapanese, isEmpty);
      final batch = await repo.batch('book', 1);
      expect(
        batch.document.translatedPages.single,
        'One.\nRin laughed.\nThree.',
      );
      expect(batch.issues, isEmpty);

      await repo.undo('book', result.edits.single, glossary);
      expect(
        (await repo.batch('book', 1)).document.translatedPages.single,
        'One.\nリン laughed.\nThree.',
      );
    },
  );

  test('reports paragraphs that still hold Japanese or got no line', () async {
    final retranslator = PassageRetranslator(
      repository: repo,
      bookId: 'book',
      model: (system, user, {required maxTokens, cancelToken}) async => {
        'b1.2': 'リン laughed again.',
      },
    );
    final result = await retranslator.run(
      flaggedPassages(await repo.batches('book'), aliases: {'b1.2', 'b1.3'}),
      glossary: () async => glossary,
    );
    expect(result.stillJapanese, ['b1.2']);
    expect(result.skipped, ['b1.3']);
    expect(result.summary(), contains('still contain Japanese'));
  });

  test('reads text answers from models without tool calls', () {
    expect(
      PassageRetranslator.parseLines(
        'b1.2: Rin laughed.\n⟦b1.3⟧ Three.\nnoise',
      ),
      {'b1.2': 'Rin laughed.', 'b1.3': 'Three.'},
    );
    expect(
      passagesFromToolArguments({
        'passages': [
          {'paragraph': '⟦b1.2⟧', 'english': 'Rin laughed.'},
        ],
      }),
      {'b1.2': 'Rin laughed.'},
    );
  });

  test('an ignored glossary flag stays hidden after an edit', () async {
    final flag = (await repo.batch(
      'book',
      1,
    )).issues.singleWhere((i) => i.code == 'glossary');
    await repo.ignoreIssue('book', 1, flag);
    await repo.replaceParagraphs(
      bookId: 'book',
      batchIndex: 1,
      from: 2,
      to: 2,
      lines: ['She laughed.'],
      glossary: glossary,
    );
    final batch = await repo.batch('book', 1);
    expect(batch.issues, isEmpty);
    expect(batch.status, ReviewStatus.clean);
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
        retranslate: (_, _) async => 'done',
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
    expect(
      (await repo.batch('book', 1)).document.translatedPages.single,
      'One.\nRin laughed.\nThree.',
    );
    expect(
      backend.requests.last.last.content,
      contains('Translated 1 passage again'),
    );
  });
}
