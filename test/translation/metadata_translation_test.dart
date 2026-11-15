import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart'
    as model;
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';

TranslatableChapter chapter(int i) => TranslatableChapter(
  id: 'chapter_$i',
  title: '第${i + 1}話',
  htmlContent: '<p id="L1">本文$i。</p>',
  htmlPrefix: '',
  htmlSuffix: '',
  imageRefs: const [],
  originalFilename: 'chapter_$i.xhtml',
  pageType: 'chapter',
  sourceHref: 'chapter_$i.xhtml',
);

/// A submit_metadata answer with English titles [from]..[to) (1-based
/// chapter numbers), or [japanese] left untranslated at those positions.
mpa.ToolTurn answer(int from, int to, {Set<int> japanese = const {}}) =>
    mpa.ToolTurn(
      toolCalls: [
        mpa.ToolCall(
          id: 'c$from',
          name: 'submit_metadata',
          arguments: {
            'title': 'Test Novel',
            'author': 'Taro Yamada',
            'chapters': [
              for (var n = from; n < to; n++)
                japanese.contains(n) ? '第$n話' : 'Episode $n',
            ],
          },
        ),
      ],
    );

void main() {
  late AppDatabase db;
  late TranslationRepository repo;
  const bookId = 'book';
  const meta = {'title': 'テスト小説', 'author': '山田太郎'};

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = TranslationRepository(db: db);
    final chapters = [for (var i = 0; i < 250; i++) chapter(i)];
    final ids = await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: meta,
    );
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: chapters,
      bookTitle: meta['title']!,
      bookAuthor: meta['author']!,
      oneChapterPerContentBatch: true,
    );
    await repo.saveBatchesBulk(
      bookId: bookId,
      batches: batches,
      chapterIdMap: ids,
    );
  });
  tearDown(() => db.close());

  Future<void> run(QueueBackend backend) async {
    final orchestrator = TranslationOrchestrator(
      aiService: AIService(
        apiKey: 'k',
        provider: AIProvider.openai,
        model: 'm',
        backend: backend,
      ),
      translationRepository: repo,
      epubPipelineFactory: (_) => throw UnimplementedError(),
    );
    expect(
      (await repo.getBatchByBookAndIndex(bookId, 0))!.batchType,
      'metadata',
    );
    await orchestrator.translateMetadataBatch(
      const model.TranslationBatch(
        id: 0,
        label: 'Metadata',
        pageIds: [],
        chapters: [],
        pageCount: 0,
        approxContentLength: 0,
        batchType: 'metadata',
        batchIndex: 0,
      ),
      bookId,
      meta,
      const [],
      null,
    );
  }

  Future<bool> metadataBatchTranslated() async =>
      (await repo.getBatchByBookAndIndex(bookId, 0))!.isTranslated;

  Future<List<String>> titles() async => [
    for (final ch in await repo.getChaptersByBook(bookId)) ch.translatedTitle,
  ];

  test('a long book is asked for in parts, and a cut-off or untranslated '
      'part fails the batch and is the only thing asked for again', () async {
    final first = QueueBackend([
      answer(1, 101),
      answer(101, 160), // cut off: 59 of 100
      answer(201, 251, japanese: {250}),
    ]);
    await expectLater(
      run(first),
      throwsA(
        isA<MetadataTranslationException>().having(
          (e) => e.message,
          'message',
          contains('101 of 250 chapter titles'),
        ),
      ),
    );
    expect(first.requests, hasLength(3));
    expect(first.requests[0].last.content, contains('100. 第100話'));
    expect(first.requests[0].last.content, isNot(contains('第101話')));

    final saved = await titles();
    expect(saved[0], 'Episode 1');
    expect(saved[100], '');
    expect(saved[200], 'Episode 201');
    expect(saved[249], '');
    expect((await repo.getBook(bookId))!.translatedTitle, 'Test Novel');
    expect(await metadataBatchTranslated(), isFalse);

    // The retry sends only the 101 titles still missing.
    final retry = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'r',
            name: 'submit_metadata',
            arguments: {
              'title': 'Another Title',
              'author': 'Taro Yamada',
              'chapters': [for (var n = 101; n <= 200; n++) 'Episode $n'],
            },
          ),
        ],
      ),
      answer(250, 251),
    ]);
    await run(retry);
    expect(retry.requests, hasLength(2));
    expect(retry.requests[0].last.content, contains('1. 第101話'));
    expect(retry.requests[1].last.content, contains('1. 第250話'));

    final done = await titles();
    expect(done, [for (var n = 1; n <= 250; n++) 'Episode $n']);
    // The book title from the first run stays.
    expect((await repo.getBook(bookId))!.translatedTitle, 'Test Novel');
    expect((await metadataBatchTranslated()), isTrue);
  });

  test('an empty answer is not reported as translated', () async {
    final backend = QueueBackend([
      for (var i = 0; i < 3; i++)
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(id: 'e$i', name: 'submit_metadata', arguments: {}),
          ],
        ),
    ]);
    await expectLater(
      run(backend),
      throwsA(
        isA<MetadataTranslationException>().having(
          (e) => e.message,
          'message',
          allOf(contains('the book title'), contains('250 of 250')),
        ),
      ),
    );
    expect((await titles()).every((t) => t.isEmpty), isTrue);
    expect((await metadataBatchTranslated()), isFalse);
  });
}
