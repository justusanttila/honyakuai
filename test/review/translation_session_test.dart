import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/translation/domain/session/translation_context_settings.dart';
import 'package:honyakuai/features/translation/domain/session/translation_session.dart';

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
}
