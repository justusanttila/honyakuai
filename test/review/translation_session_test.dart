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

  test('a new session starts when the budget would be passed', () async {
    final backend = QueueBackend([
      submit('c1', {'p0': 'Hello.'}, input: 200000),
      submit('c2', {'p0': 'Goodbye.'}),
    ]);
    final sessions = TranslationSessionService(aiService: service(backend), db: db);
    for (final i in [1, 2]) {
      await sessions.translateBatch(
        bookId: 'book',
        batchIndex: i,
        batchText: '<p>こんにちは$i。</p>',
        glossary: const [],
        settings: settings,
      );
    }
    // system + user: the second batch did not carry the first along.
    expect(backend.requests[1], hasLength(2));
  });
}
