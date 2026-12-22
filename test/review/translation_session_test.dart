import 'package:drift/drift.dart' hide isNull;
import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';
import 'package:honyakuai/features/translation/domain/session/translation_context_settings.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';

void main() {
  late AppDatabase db;
  const settings = TranslationContextSettings(seed: SessionSeed.none);

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.into(db.books).insert(BooksCompanion.insert(
          id: 'book',
          title: 'Book',
          language: 'ja',
          createdAt: DateTime(2026),
          lastAccessedAt: DateTime(2026),
        ));
  });
  tearDown(() => db.close());

  AIService service(QueueBackend backend) => AIService(
        apiKey: 'k',
        provider: AIProvider.openai,
        model: 'm',
        backend: backend,
      );

  test('each batch appends to the same conversation', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}),
      submit('c2', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    final glossary = [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')];

    final first = await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 1,
      batchText: '<p>刃更、こんにちは。</p>',
      glossary: glossary,
      settings: settings,
    );
    final second = await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 2,
      batchText: '<p>刃更、さようなら。</p>',
      glossary: glossary,
      settings: settings,
    );

    expect(first.output!.document.translatedPages.single, 'Hello.');
    expect(second.output!.document.translatedPages.single, 'Goodbye.');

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
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    final phases = <GenerationPhase>[];
    var characters = 0;
    var translated = 0;

    await withGenerationProgress((phase, chars, translatedChars) {
      if (phases.isEmpty || phases.last != phase) phases.add(phase);
      characters = chars;
      translated = translatedChars;
    }, () => sessions.translateBatch(
          bookId: 'book',
          batchIndex: 1,
          batchText: '<p>こんにちは。</p>',
          glossary: const [],
          settings: settings,
        ));
    await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 2,
      batchText: '<p>さようなら。</p>',
      glossary: const [],
      settings: settings,
    );

    expect(phases, [
      GenerationPhase.waiting,
      GenerationPhase.thinking,
      GenerationPhase.writing,
    ]);
    expect(characters, greaterThanOrEqualTo(42));
    // Only the page text counts, not the JSON or the glossary around it.
    expect(translated, 'Hello.'.length);
    final assistant = backend.requests[1].firstWhere((m) => m.role == 'assistant');
    expect(assistant.thinkingBlocks, [thinking]);
  });

  test('a rejected submission is retried inside the conversation', () async {
    final backend = QueueBackend([
      submit('c1', {}),
      submit('c2', {'p0': 'Hello.'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);

    final result = await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 1,
      batchText: '<p>こんにちは。</p>',
      glossary: const [],
      settings: settings,
    );

    expect(result.output!.hasErrors, isFalse);
    final retry = backend.requests[1];
    expect(retry.last.toolCallId, 'c1');
    expect(retry.last.content, contains('Rejected'));
  });

  test('a batch that fails every attempt leaves the conversation as it was', () async {
    final backend = QueueBackend([
      submit('c1', {}),
      submit('c2', {}),
      submit('c3', {}),
      submit('c4', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);

    final failed = await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 1,
      batchText: '<p>こんにちは。</p>',
      glossary: const [],
      settings: settings,
    );
    await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 2,
      batchText: '<p>さようなら。</p>',
      glossary: const [],
      settings: settings,
    );

    expect(failed.output!.hasErrors, isTrue);
    final next = backend.requests.last;
    expect(next.map((m) => m.role), ['system', 'user']);
    expect(next.last.content, contains('Batch 2.'));
  });

  test('only the accepted answer stays after a retry', () async {
    final backend = QueueBackend([
      submit('c1', {}),
      submit('c2', {'p0': 'Hello.'}),
      submit('c3', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);

    for (final (i, text) in ['<p>こんにちは。</p>', '<p>さようなら。</p>'].indexed) {
      await sessions.translateBatch(
        bookId: 'book',
        batchIndex: i + 1,
        batchText: text,
        glossary: const [],
        settings: settings,
      );
    }

    final next = backend.requests.last;
    expect(next.map((m) => m.role), ['system', 'user', 'assistant', 'tool', 'user']);
    expect(next[2].toolCalls.single.id, 'c2');
    expect(next[3].content, isNot(contains('Rejected')));
  });

  test('an interrupted answer is a temporary error and adds nothing', () async {
    final backend = QueueBackend(
      [submit('c2', {'p0': 'Hello.'})],
      failures: {
        0: const mpa.ProviderInterruptedFailure(
          'Anthropic stopped the stream: Overloaded',
        ),
      },
    );
    final sessions = TranslationSessionService(aiService: service(backend), db: db);

    await expectLater(
      sessions.translateBatch(
        bookId: 'book',
        batchIndex: 1,
        batchText: '<p>こんにちは。</p>',
        glossary: const [],
        settings: settings,
      ),
      throwsA(isA<ProviderTemporaryError>()),
    );
    await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 1,
      batchText: '<p>こんにちは。</p>',
      glossary: const [],
      settings: settings,
    );
    // No retry note about a shorter answer, and nothing left over.
    expect(backend.requests.last.map((m) => m.role), ['system', 'user']);
    expect(backend.requests.last.last.content, isNot(contains('compact')));
  });

  test('a prompt too long for the model drops the earlier batches once', () async {
    final tooLong = DioException(
      requestOptions: RequestOptions(path: '/chat'),
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: RequestOptions(path: '/chat'),
        statusCode: 400,
        data: {
          'error': {'message': 'prompt is too long: 210000 tokens > 200000 maximum'},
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
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    final glossary = [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')];

    await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 1,
      batchText: '<p>刃更、こんにちは。</p>',
      glossary: glossary,
      settings: settings,
    );
    final second = await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 2,
      batchText: '<p>刃更、さようなら。</p>',
      glossary: glossary,
      settings: settings,
    );

    expect(second.output!.hasErrors, isFalse);
    expect(backend.requests[1].length, 5);
    final retry = backend.requests[2];
    expect(retry.map((m) => m.role), ['system', 'user']);
    // The glossary given with the dropped batch is given again.
    expect(retry.last.content, contains('刃更 → Basara'));
  });

  test('past the context length the oldest batches are dropped, never the system message', () async {
    const small = TranslationContextSettings(seed: SessionSeed.none, contextLength: 16000);
    final backend = QueueBackend([
      for (var i = 1; i <= 8; i++) submit('c$i', {'p0': 'Line $i. ${'word ' * 600}'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    for (var i = 1; i <= 8; i++) {
      await sessions.translateBatch(
        bookId: 'book',
        batchIndex: i,
        batchText: '<p>${'こんにちは。' * 300}$i</p>',
        glossary: const [],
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
      final grew = now.length == before.length + 3 &&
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
  });

  test('the stored session keeps the context the provider counted', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}, input: 3000),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    await sessions.translateBatch(
      bookId: 'book',
      batchIndex: 4,
      batchText: '<p>こんにちは。</p>',
      glossary: const [],
      settings: settings,
    );
    final row = await db.aiSessionsDao
        .watchActiveState('book', TranslationSessionService.kind)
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
    expect(usage.firstRemembered, 4);
    // Another model's session is not shown: the next batch starts anew.
    expect(
      ContextUsage.fromTranslationState(row.state, limit: 128000, model: 'x'),
      isNull,
    );
  });

  group('a batch to be translated again', () {
    Future<void> store(int index, {required bool translated}) =>
        db.into(db.batches).insert(
              BatchesCompanion.insert(
                bookId: 'book',
                batchIndex: index,
                batchType: 'content',
                originalText: '<p>$index</p>',
                translatedText: '',
                isTranslated: Value(translated),
              ),
            );

    Future<List<mpa.ChatMessage>> again(
      TranslationSessionService sessions,
      QueueBackend backend,
      int index,
    ) async {
      await sessions.translateBatch(
        bookId: 'book',
        batchIndex: index,
        batchText: '<p>刃更、第$index話。</p>',
        glossary: [GlossaryEntry(term: '刃更', preferredEnglish: 'Basara')],
        settings: settings,
      );
      return backend.requests.last;
    }

    String sent(List<mpa.ChatMessage> messages) => [
          for (final m in messages) ...[
            m.content,
            for (final c in m.toolCalls)
              '${c.arguments}',
          ],
        ].join('\n');

    test('leaves the conversation, with later batches that were reset', () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'First text.'}),
        submit('c2', {'p0': 'Old second text.'}),
        submit('c3', {'p0': 'Old third text.'}),
        submit('c4', {'p0': 'New second text.'}),
        submit('c5', {'p0': 'New third text.'}),
      ]);
      final sessions =
          TranslationSessionService(aiService: service(backend), db: db);
      for (var i = 1; i <= 3; i++) {
        await store(i, translated: true);
        await again(sessions, backend, i);
      }
      await db.customStatement(
        'UPDATE batches SET is_translated = 0 WHERE batch_index > 1',
      );

      final second = sent(await again(sessions, backend, 2));
      expect(second, contains('First text.'));
      expect(second, isNot(contains('Old second text.')));
      expect(second, isNot(contains('Old third text.')));
      // Its glossary may have gone with them, so it is given again.
      expect(backend.requests.last.last.content, contains('刃更 → Basara'));

      await db.customStatement(
        'UPDATE batches SET is_translated = 1 WHERE batch_index = 2',
      );
      final third = sent(await again(sessions, backend, 3));
      expect(third, contains('New second text.'));
      expect(third, isNot(contains('Old')));
    });

    test('other translated batches stay when one is translated again', () async {
      final backend = QueueBackend([
        submit('c1', {'p0': 'Old first text.'}),
        submit('c2', {'p0': 'Second text.'}),
        submit('c3', {'p0': 'New first text.'}),
      ]);
      final sessions =
          TranslationSessionService(aiService: service(backend), db: db);
      for (var i = 1; i <= 2; i++) {
        await store(i, translated: true);
        await again(sessions, backend, i);
      }
      final request = sent(await again(sessions, backend, 1));
      expect(request, contains('Second text.'));
      expect(request, isNot(contains('Old first text.')));
    });
  });
}
