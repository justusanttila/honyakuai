import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/data/save_request.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/translation/domain/request/translation_request.dart';
import 'package:honyakuai/features/translation/domain/services/request_translator.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';
import 'package:honyakuai/features/translation/domain/session/translation_context_settings.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  const defaults = TranslationContextSettings(seed: SessionSeed.none);

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book');
  });
  tearDown(() => db.close());

  AIService service(QueueBackend backend) => AIService(
    apiKey: 'k',
    provider: AIProvider.openai,
    model: 'm',
    backend: backend,
  );

  /// Translates the chapter at [index], stored with [source] if it isn't
  /// yet, and saves what comes back, as a run does.
  Future<RequestOutput> translate(
    TranslationSessionService sessions,
    int index,
    String source, {
    List<GlossaryEntry> glossary = const [],
    TranslationContextSettings? settings,
  }) async {
    var text = await db.chapterTextAt('book', index);
    if (text == null) {
      await db.seedChapter('book', index, [(source, null)]);
      text = await db.chapterTextAt('book', index);
    }
    final output = await sessions.translate(
      bookId: 'book',
      request: requestFor([text!]),
      glossary: glossary,
      settings: settings ?? defaults,
    );
    await db.saveRequest(output);
    return output;
  }

  /// Takes the translation of the chapters from [index] on away.
  Future<void> resetFrom(int index) => db.customStatement(
    "UPDATE paragraphs SET translation = '' WHERE chapter_id IN "
    '(SELECT id FROM chapters WHERE chapter_index >= ?)',
    [index],
  );

  test('each batch appends to the same conversation', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}),
      submit('c2', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    final glossary = [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')];

    final first = await translate(sessions, 0, '刃更、こんにちは。', glossary: glossary);
    final second = await translate(
      sessions,
      1,
      '刃更、さようなら。',
      glossary: glossary,
    );

    expect(first.translated.single.translation, 'Hello.');
    expect(second.translated.single.translation, 'Goodbye.');

    final a = backend.requests[0];
    final b = backend.requests[1];
    // The second request repeats the first one exactly, then adds to it.
    for (var i = 0; i < a.length; i++) {
      expect(b[i].role, a[i].role);
      expect(b[i].content, a[i].content);
    }
    expect(b.length, a.length + 3); // assistant call, tool result, new batch
    expect(b[a.length + 1].toolCallId, 'c1');
    // The glossary entry is sent once, not again for the second batch.
    expect(a.last.content, contains('刃更 → Basara'));
    expect(b.last.content, isNot(contains('刃更 → Basara')));
  });

  test('thinking goes back with its turn and progress is reported', () async {
    final thinking = {'type': 'thinking', 'thinking': '', 'signature': 's1'};
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}, thinkingBlocks: [thinking]),
      submit('c2', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    final phases = <GenerationPhase>[];
    var characters = 0;
    var translated = 0;

    await withGenerationProgress((phase, chars, translatedChars) {
      if (phases.isEmpty || phases.last != phase) phases.add(phase);
      characters = chars;
      translated = translatedChars;
    }, () => translate(sessions, 0, 'こんにちは。'));
    await translate(sessions, 1, 'さようなら。');

    expect(phases, [
      GenerationPhase.waiting,
      GenerationPhase.thinking,
      GenerationPhase.writing,
    ]);
    expect(characters, greaterThanOrEqualTo(42));
    // Only the page text counts, not the JSON or the glossary around it.
    expect(translated, 'Hello.'.length);
    final assistant = backend.requests[1].firstWhere(
      (m) => m.role == 'assistant',
    );
    expect(assistant.thinkingBlocks, [thinking]);
  });

  mpa.ToolTurn withTitles(
    String id,
    Map<String, String> pages,
    Map<String, String> titles,
  ) => mpa.ToolTurn(
    toolCalls: [
      mpa.ToolCall(
        id: id,
        name: 'submit_translation',
        arguments: {
          'pages': pages,
          'glossary_entries': [],
          'better_titles': titles,
        },
      ),
    ],
  );

  test('a better title replaces one the user never touched', () async {
    await db.seedChapter(
      'book',
      0,
      [('一。', null)],
      title: '目覚め',
      translatedTitle: 'Alarm Clock',
    );
    final sessions = TranslationSessionService(
      aiService: service(
        QueueBackend([
          withTitles('c1', {'p0': 'One.'}, {'1': 'Awakening'}),
        ]),
      ),
      db: db,
    );
    final text = (await db.chapterTextAt('book', 0))!;
    await db.saveRequest(
      await sessions.translate(
        bookId: 'book',
        request: TranslationRequest([
          RequestPart(chapter: text, paragraphs: text.paragraphs),
        ]),
        glossary: const [],
        settings: defaults,
      ),
    );
    final chapter = (await db.chapterTextAt('book', 0))!;
    expect(chapter.translatedTitle, 'Awakening');
    expect(chapter.suggestedTitle, isNull);
    // The model's title is still not the user's: a later one may replace it.
    expect(
      (await db.chaptersDao.getChapter(chapter.chapterId))!.titleByHand,
      isFalse,
    );
  });

  test('beside a title the user wrote, a better one is only suggested, once '
      'the chapter ends', () async {
    await db.seedChapter('book', 0, [('一。', null), ('二。', null)], title: '目覚め');
    final own = await db.chaptersDao.getChapterByBookAndIndex('book', 0);
    await db.chaptersDao.setTranslatedTitleByHand(own!.id, 'Alarm Clock');
    final backend = QueueBackend([
      withTitles('c1', {'p0': 'One.'}, {'1': 'Too Early'}),
      withTitles('c2', {'p0': 'Two.'}, {'1': 'Awakening', '7': 'Other'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    Future<void> translateLine(int i) async {
      final text = (await db.chapterTextAt('book', 0))!;
      await db.saveRequest(
        await sessions.translate(
          bookId: 'book',
          request: TranslationRequest([
            RequestPart(chapter: text, paragraphs: [text.paragraphs[i]]),
          ]),
          glossary: const [],
          settings: defaults,
        ),
      );
    }

    // Asked for only with the text the chapter ends with.
    await translateLine(0);
    expect(backend.requests[0].last.content, isNot(contains('better_titles')));
    expect((await db.chapterTextAt('book', 0))!.suggestedTitle, isNull);

    await translateLine(1);
    expect(
      backend.requests[1].last.content,
      contains('"1": Alarm Clock (目覚め)'),
    );
    final chapter = (await db.chapterTextAt('book', 0))!;
    expect(chapter.suggestedTitle, 'Awakening');
    expect(chapter.translatedTitle, 'Alarm Clock');

    // Choosing a title settles it.
    await db.chaptersDao.setTranslatedTitleByHand(
      chapter.chapterId,
      'Awakening',
    );
    final settled = (await db.chapterTextAt('book', 0))!;
    expect(settled.translatedTitle, 'Awakening');
    expect(settled.suggestedTitle, isNull);
  });

  test('the same title in other marks is no suggestion', () {
    final text = textOf(
      [('一。', null)],
      title: '目覚め',
      translatedTitle: 'The Awakening',
    );
    final output = answered(requestFor([text]), [
      {
        'pages': {'p0': '⟦1⟧ One.'},
        'better_titles': {'1': '“The awakening”'},
      },
    ]);
    expect(output.isComplete, isTrue);
    expect(output.betterTitles, isEmpty);
  });

  test('passages of a translated chapter ask for no title', () {
    final text = textOf(
      [('一。', 'One.'), ('二。', 'Two.')],
      title: '目覚め',
      translatedTitle: 'Awakening',
    );
    TranslationRequest of(List<int> lines) => TranslationRequest([
      RequestPart(
        chapter: text,
        paragraphs: [for (final i in lines) text.paragraphs[i]],
      ),
    ]);
    expect(of([1]).titleQuestion, isNull);
    expect(of([0, 1]).titleQuestion, isNotNull);
  });

  test('a refused submission is retried inside the conversation', () async {
    final backend = QueueBackend([
      submit('c1', {}),
      submit('c2', {'p0': 'Hello.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );

    final result = await translate(sessions, 0, 'こんにちは。');

    expect(result.isComplete, isTrue);
    final retry = backend.requests[1];
    expect(retry.last.toolCallId, 'c1');
    expect(retry.last.content, contains('Nothing was saved'));
  });

  test(
    'a batch that fails every attempt leaves the conversation as it was',
    () async {
      final backend = QueueBackend([
        submit('c1', {}),
        submit('c2', {}),
        submit('c3', {}),
        submit('c4', {'p0': 'Goodbye.'}),
      ]);
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );

      final failed = await translate(sessions, 0, 'こんにちは。');
      await translate(sessions, 1, 'さようなら。');

      expect(failed.isComplete, isFalse);
      final next = backend.requests.last;
      expect(next.map((m) => m.role), ['system', 'user']);
      expect(next.last.content, contains('Next: chapter 2.'));
    },
  );

  test('only the accepted answer stays after a retry', () async {
    final backend = QueueBackend([
      submit('c1', {}),
      submit('c2', {'p0': 'Hello.'}),
      submit('c3', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );

    for (final (i, text) in ['こんにちは。', 'さようなら。'].indexed) {
      await translate(sessions, i, text);
    }

    final next = backend.requests.last;
    expect(next.map((m) => m.role), [
      'system',
      'user',
      'assistant',
      'tool',
      'user',
    ]);
    expect(next[2].toolCalls.single.id, 'c2');
    expect(next[3].content, isNot(contains('Nothing was saved')));
  });

  test('an interrupted answer is a temporary error and adds nothing', () async {
    final backend = QueueBackend(
      [
        submit('c2', {'p0': 'Hello.'}),
      ],
      failures: {
        0: const mpa.ProviderInterruptedFailure(
          'Anthropic stopped the stream: Overloaded',
        ),
      },
    );
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );

    await expectLater(
      translate(sessions, 0, 'こんにちは。'),
      throwsA(isA<ProviderTemporaryError>()),
    );
    await translate(sessions, 0, 'こんにちは。');
    // No retry note about a shorter answer, and nothing left over.
    expect(backend.requests.last.map((m) => m.role), ['system', 'user']);
    expect(backend.requests.last.last.content, isNot(contains('compact')));
  });

  test(
    'a prompt too long for the model drops the earlier batches once',
    () async {
      final tooLong = DioException(
        requestOptions: RequestOptions(path: '/chat'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/chat'),
          statusCode: 400,
          data: {
            'error': {
              'message': 'prompt is too long: 210000 tokens > 200000 maximum',
            },
          },
        ),
      );
      final backend = QueueBackend(
        [
          submit('c1', {'p0': 'Hello.'}),
          submit('c2', {'p0': 'Goodbye.'}),
        ],
        failures: {1: tooLong},
      );
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );
      final glossary = [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')];

      await translate(sessions, 0, '刃更、こんにちは。', glossary: glossary);
      final second = await translate(
        sessions,
        1,
        '刃更、さようなら。',
        glossary: glossary,
      );

      expect(second.isComplete, isTrue);
      expect(backend.requests[1].length, 5);
      final retry = backend.requests[2];
      expect(retry.map((m) => m.role), ['system', 'user']);
      // The glossary given with the dropped batch is given again.
      expect(retry.last.content, contains('刃更 → Basara'));
    },
  );

  test(
    'past the context length the oldest batches are dropped, never the system message',
    () async {
      const small = TranslationContextSettings(
        seed: SessionSeed.none,
        contextLength: 16000,
      );
      final backend = QueueBackend([
        for (var i = 1; i <= 8; i++)
          submit('c$i', {'p0': 'Line $i. ${'word ' * 600}'}),
      ]);
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );
      for (var i = 1; i <= 8; i++) {
        await translate(
          sessions,
          i - 1,
          '${'こんにちは。' * 300}$i',
          settings: small,
        );
      }

      var prunes = 0;
      for (var i = 1; i < backend.requests.length; i++) {
        final before = backend.requests[i - 1];
        final now = backend.requests[i];
        // The instructions are always first.
        expect(now.first.role, 'system');
        expect(now.first.content, before.first.content);
        final grew =
            now.length == before.length + 3 &&
            now[1].content == before[1].content;
        if (!grew) {
          prunes++;
          // Several batches left at once, and what stays starts at a batch.
          expect(now.length, lessThan(before.length));
          expect(now[1].role, 'user');
          expect(now[1].content, contains('{"pages":'));
        }
        // Every tool result still follows its call.
        for (var k = 0; k < now.length; k++) {
          if (now[k].toolCallId != null) {
            expect(now[k - 1].toolCalls.single.id, now[k].toolCallId);
          }
        }
      }
      expect(prunes, greaterThan(0));
      // Most requests only add to the one before, so the cache can serve it.
      expect(prunes, lessThan(backend.requests.length ~/ 2));
    },
  );

  test('the stored session keeps the context the provider counted', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}, input: 3000),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    await translate(sessions, 3, 'こんにちは。');
    final row = await db.aiSessionsDao
        .watchActiveState('book', TranslationSessionService.translatorKind)
        .first;
    final usage = ContextUsage.fromTranslationState(
      row!.state,
      limit: 128000,
      model: 'm',
      provider: 'openai',
    )!;
    // prompt_tokens plus the answer's 10.
    expect(usage.used, 3010);
    expect(usage.reported, isTrue);
    expect(usage.remembered, 1);
    // Another model's session is not shown: the next batch starts anew.
    expect(
      ContextUsage.fromTranslationState(row.state, limit: 128000, model: 'x'),
      isNull,
    );
  });

  group('text to be translated again', () {
    final glossary = [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')];

    String sent(QueueBackend backend) => [
      for (final m in backend.requests.last) ...[
        m.content,
        for (final c in m.toolCalls) '${c.arguments}',
      ],
    ].join('\n');

    test('leaves the conversation, with later text that was reset', () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'First text.'}),
        submit('c2', {'p0': 'Old second text.'}),
        submit('c3', {'p0': 'Old third text.'}),
        submit('c4', {'p0': 'New second text.'}),
        submit('c5', {'p0': 'New third text.'}),
      ]);
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );
      for (var i = 0; i < 3; i++) {
        await translate(sessions, i, '刃更、第$i話。', glossary: glossary);
      }
      await resetFrom(1);

      await translate(sessions, 1, '', glossary: glossary);
      final second = sent(backend);
      expect(second, contains('First text.'));
      expect(second, isNot(contains('Old second text.')));
      expect(second, isNot(contains('Old third text.')));

      await translate(sessions, 2, '', glossary: glossary);
      final third = sent(backend);
      expect(third, contains('New second text.'));
      expect(third, isNot(contains('Old')));
    });

    test('an earlier chapter is asked for after what comes before it in the '
        'book, not after the later ones', () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'Old first text.'}),
        submit('c2', {'p0': 'Second text.'}),
        submit('c3', {'p0': 'New first text.'}),
        submit('c4', {'p0': 'Third text.'}),
      ]);
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );
      await translate(sessions, 0, '第一。', glossary: glossary);
      await translate(sessions, 1, '第二。', glossary: glossary);
      await translate(sessions, 0, '', glossary: glossary);
      expect(backend.requests.last.map((m) => m.role), ['system', 'user']);

      // The next chapter follows both, in the order of the book.
      await translate(sessions, 2, '第三。', glossary: glossary);
      final all = sent(backend);
      expect(all, isNot(contains('Old first text.')));
      expect(
        all.indexOf('New first text.'),
        lessThan(all.indexOf('Second text.')),
      );
    });
  });

  test(
    'text before the batch that the conversation lacks goes along',
    () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'And then.'}),
        submit('c2', {'p0': 'The end.'}),
      ]);
      final sessions = TranslationSessionService(
        aiService: service(backend),
        db: db,
      );
      await db.seedChapter('book', 0, [('昔々。', 'Once upon a time.')]);
      const seeded = TranslationContextSettings();
      await translate(sessions, 1, 'そして。', settings: seeded);
      expect(backend.requests.last.last.content, contains('Once upon a time.'));
      // The batch after it has it in the conversation already.
      await translate(sessions, 2, '終わり。', settings: seeded);
      expect(
        backend.requests.last.last.content,
        isNot(contains('Once upon a time.')),
      );
      expect(backend.requests.last.last.content, isNot(contains('And then.')));
    },
  );

  test('a new run follows the text as it was corrected', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'He gave her the sword.'}),
      submit('c2', {'p0': 'She thanked him.'}),
      submit('c3', {'p0': 'They left.'}),
    ]);
    final requests = RequestTranslator(aiService: service(backend), db: db);
    Future<void> run(int index, String source) async {
      await db.seedChapter('book', index, [(source, null)]);
      await requests.startOver('book');
      final text = await db.chapterTextAt('book', index);
      await db.saveRequest(
        await requests.translate(
          requestFor([text!]),
          bookId: 'book',
          glossary: const [],
          settings: const TranslationContextSettings(),
          languages: LanguagePair.japaneseToEnglish,
        ),
      );
    }

    await run(0, '剣をくれた。');
    await db.customStatement(
      "UPDATE paragraphs SET translation = 'She gave me the sword.'",
    );
    await run(1, 'お礼を言った。');

    final sent = backend.requests.last;
    expect(sent.map((m) => m.role), ['system', 'user']);
    expect(
      sent.last.content,
      contains('JA: 剣をくれた。\nEN: She gave me the sword.'),
    );
    expect(sent.last.content, isNot(contains('He gave her the sword.')));

    await run(2, '去った。');
    expect(backend.requests.last.last.content, contains('She thanked him.'));
  });

  test('only the text the conversation lacks goes along', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'First.'}),
      submit('c2', {'p0': 'Third.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    const seeded = TranslationContextSettings();
    await translate(sessions, 0, '第一。', settings: seeded);
    await db.seedChapter('book', 1, [('第二。', 'Second.')]);
    await translate(sessions, 2, '第三。', settings: seeded);
    final asked = backend.requests.last.last.content;
    expect(asked, contains('Second.'));
    expect(asked, isNot(contains('First.')));
  });

  test(
    'a chapter translated again leaves the run\'s conversation alone',
    () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'First.'}),
        submit('c2', {'p0': 'Second.'}),
        submit('c3', {'p0': 'Second, again.'}),
      ]);
      final ai = service(backend);
      final sessions = TranslationSessionService(aiService: ai, db: db);
      await translate(sessions, 0, '第一。');
      await translate(sessions, 1, '第二。');
      final before = await db.aiSessionsDao.activeSession(
        'book',
        TranslationSessionService.translatorKind,
      );
      await db.customStatement(
        "UPDATE paragraphs SET translation = 'First, corrected.' "
        "WHERE translation = 'First.'",
      );

      await ReviewRepository(database: db).retranslate(
        bookId: 'book',
        chapterIndex: 1,
        aiService: ai,
        glossary: const [],
        settings: const TranslationContextSettings(),
      );

      expect(await db.translationsOf('book', 1), ['Second, again.']);
      final sent = backend.requests.last;
      expect(sent.map((m) => m.role), ['system', 'user']);
      expect(sent.last.content, contains('First, corrected.'));
      final after = await db.aiSessionsDao.activeSession(
        'book',
        TranslationSessionService.translatorKind,
      );
      expect(after?.messages, before!.messages);
      expect(
        await db.aiSessionsDao.activeSession(
          'book',
          TranslationSessionService.chapterKind,
        ),
        isNull,
      );
    },
  );

  test('only the paragraphs still open are asked for again', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': '⟦1⟧ One.\n⟦3⟧ Three.'}),
      submit('c2', {'p0': 'Two.'}),
    ]);
    final sessions = TranslationSessionService(
      aiService: service(backend),
      db: db,
    );
    await db.seedChapter('book', 0, [('一。', null), ('二。', null), ('三。', null)]);
    final output = await translate(sessions, 0, '');
    expect(output.isComplete, isTrue);
    expect(await db.translationsOf('book', 0), ['One.', 'Two.', 'Three.']);
    final retry = backend.requests.last.last;
    expect(retry.toolCallId, 'c1');
    expect(retry.content, contains('⟦2⟧'));
    expect(retry.content, isNot(contains('⟦1⟧')));
  });
}
