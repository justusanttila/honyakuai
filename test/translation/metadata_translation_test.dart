import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/services/translation_orchestrator.dart';
import 'package:honyakuai/services/background_work.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

/// A submit_metadata answer with English titles [from]..[to) (1-based
/// chapter numbers), or [japanese] left untranslated at those positions,
/// and with [details] a synopsis and tags.
mpa.ToolTurn answer(
  int from,
  int to, {
  Set<int> japanese = const {},
  bool details = false,
}) => mpa.ToolTurn(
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
        if (details) ...{
          'synopsis': 'Yuki sets out.',
          'tags': ['Fantasy', 'Adventure'],
        },
      },
    ),
  ],
);

void main() {
  late AppDatabase db;
  late TranslationRepository repo;
  const bookId = 'book';

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = TranslationRepository(db: db);
    await db.seedBook(bookId, title: 'テスト小説');
    await repo.saveBook(
      bookId: bookId,
      title: 'テスト小説',
      author: '山田太郎',
      language: 'ja',
      epubPath: null,
    );
    await db.transaction(() async {
      for (var i = 0; i < 250; i++) {
        await db.seedChapter(bookId, i, [('本文$i。', null)]);
      }
    });
  });
  tearDown(() => db.close());

  AIService ai(QueueBackend backend) => AIService(
    apiKey: 'k',
    provider: AIProvider.openai,
    model: 'm',
    backend: backend,
  );

  Future<void> run(QueueBackend backend) => translateBookMetadata(
    repo: repo,
    ai: ai(backend),
    bookId: bookId,
    originalTitle: 'テスト小説',
    originalAuthor: '山田太郎',
  );

  Future<bool> detailsTranslated() => repo.bookDetailsTranslated(bookId);

  Future<List<String>> titles() async => [
    for (final ch in await repo.getChaptersByBook(bookId)) ch.translatedTitle,
  ];

  test('a long book is asked for in parts, and a cut-off or untranslated '
      'part fails and is the only thing asked for again', () async {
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
    expect(await detailsTranslated(), isFalse);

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
    expect((await detailsTranslated()), isTrue);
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
    expect((await detailsTranslated()), isFalse);
  });

  group('with a synopsis and tags', () {
    setUp(
      () => db.booksDao.saveDetails(
        bookId,
        synopsis: 'ユキが旅に出る。',
        tags: ['ファンタジー', '冒険'],
      ),
    );

    Future<Book> book() async => (await repo.getBook(bookId))!;

    test('the run translates them with the first titles', () async {
      final backend = QueueBackend([
        answer(1, 101, details: true),
        answer(101, 201),
        answer(201, 251),
      ]);
      await run(backend);
      expect(backend.requests[0].last.content, contains('ユキが旅に出る。'));
      expect(backend.requests[0].last.content, contains('"冒険"'));
      expect(backend.requests[1].last.content, isNot(contains('ユキが')));
      expect((await book()).translatedSynopsis, 'Yuki sets out.');
      expect((await book()).translatedTagList, ['Fantasy', 'Adventure']);
      expect(await detailsTranslated(), isTrue);
    });

    test('a synopsis left out fails, and the retry asks for '
        'only it', () async {
      final first = QueueBackend([
        answer(1, 101),
        answer(101, 201),
        answer(201, 251),
      ]);
      await expectLater(
        run(first),
        throwsA(
          isA<MetadataTranslationException>().having(
            (e) => e.message,
            'message',
            contains('the synopsis and tags'),
          ),
        ),
      );
      expect(await detailsTranslated(), isFalse);

      final retry = QueueBackend([answer(1, 1, details: true)]);
      await run(retry);
      expect(retry.requests, hasLength(1));
      expect(retry.requests[0].last.content, contains('ユキが旅に出る。'));
      expect(retry.requests[0].last.content, isNot(contains('第1話')));
      expect((await book()).translatedSynopsis, 'Yuki sets out.');
      expect(await detailsTranslated(), isTrue);
    });

    test('each part is translated on its own, under background '
        'work', () async {
      final service = BookDetailsService(db);
      final key = BookDetailsService.backgroundWorkKey(bookId);
      final backend = QueueBackend([
        answer(1, 1),
        answer(1, 1, details: true),
        answer(1, 101),
        answer(101, 201),
        answer(201, 251),
      ])..hold = Completer<void>();
      final title = service.translate(
        bookId,
        ai(backend),
        parts: {BookDetailsPart.title},
      );
      await pumpEventQueue();
      expect(BackgroundWork.instance.isHeld(key), isTrue);
      backend.hold!.complete();
      await title;
      expect(BackgroundWork.instance.isHeld(key), isFalse);
      expect((await book()).translatedTitle, 'Test Novel');
      expect((await book()).translatedAuthor, 'Taro Yamada');
      expect((await book()).translatedSynopsis, isNull);
      expect((await titles()).first, '');

      await service.translate(
        bookId,
        ai(backend),
        parts: {BookDetailsPart.about},
      );
      expect((await book()).translatedSynopsis, 'Yuki sets out.');
      expect((await titles()).first, '');

      await service.translate(bookId, ai(backend));
      expect(backend.requests, hasLength(5));
      // The synopsis now only sets the tone; it is not asked for again.
      expect(backend.requests[2].last.content, contains('Yuki sets out.'));
      expect(
        backend.requests[2].last.content,
        isNot(contains('Also translate the synopsis')),
      );
      expect(await titles(), [for (var n = 1; n <= 250; n++) 'Episode $n']);
      expect(await detailsTranslated(), isTrue);

      // Nothing left: no request.
      await service.translate(bookId, ai(backend));
      expect(backend.requests, hasLength(5));
    });

    test('a title written by hand stays when the book is translated for the '
        'first time', () async {
      await db.booksDao.setTranslatedTitle(bookId, 'My own title');
      await run(
        QueueBackend([
          answer(1, 101, details: true),
          answer(101, 201),
          answer(201, 251),
        ]),
      );
      expect((await book()).translatedTitle, 'My own title');
      expect((await book()).translatedAuthor, 'Taro Yamada');
      expect((await titles()).first, 'Episode 1');
    });

    test('a run over some chapters asks for their titles only', () async {
      final backend = QueueBackend([answer(3, 5)]);
      await translateBookMetadata(
        repo: repo,
        ai: ai(backend),
        bookId: bookId,
        originalTitle: 'テスト小説',
        originalAuthor: '山田太郎',
        parts: {BookDetailsPart.title, BookDetailsPart.chapterTitles},
        onlyChapters: {2, 3},
      );
      expect(backend.requests.single.last.content, contains('2. 第4話'));
      expect(
        await repo.bookDetailsTranslated(bookId, chapters: {2, 3}),
        isTrue,
      );
      expect(await repo.bookDetailsTranslated(bookId), isFalse);
      expect((await titles()).take(5), ['', '', 'Episode 3', 'Episode 4', '']);
    });

    test('a failed book page translation lets go of background work', () async {
      final backend = QueueBackend([
        for (var i = 0; i < 3; i++)
          mpa.ToolTurn(
            toolCalls: [
              mpa.ToolCall(id: 'e$i', name: 'submit_metadata', arguments: {}),
            ],
          ),
      ]);
      await expectLater(
        BookDetailsService(db).translate(bookId, ai(backend)),
        throwsA(isA<MetadataTranslationException>()),
      );
      expect(
        BackgroundWork.instance.isHeld(
          BookDetailsService.backgroundWorkKey(bookId),
        ),
        isFalse,
      );
    });
  });
}
