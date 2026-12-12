import 'dart:async';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/core/utils/story_dates.dart';
import 'package:honyakuai/features/books/domain/book_details_service.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/input/domain/syosetu/kakuyomu_pages.dart';
import 'package:honyakuai/services/background_work.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';

/// Streams [answer] once [reply] completes.
class _HeldBackend extends QueueBackend {
  _HeldBackend(this.answer) : super(const []);

  final String answer;
  final reply = Completer<void>();

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    dynamic cancelToken,
    String type = 'unknown',
  }) async* {
    await reply.future;
    yield mpa.StreamingChunk.text(answer);
  }
}

void main() {
  test('a check of the site says what it found', () {
    expect(
      refreshSummary(before: 63, after: 66),
      '3 new chapters on the site (66 now). Load them from Translate.',
    );
    expect(
      refreshSummary(before: 63, after: 63),
      'Checked the site: 63 chapters, nothing new.',
    );
    expect(
      refreshSummary(before: null, after: 10),
      'Checked the site: 10 chapters, nothing new.',
    );
    expect(refreshSummary(), contains('no chapter count'));
  });

  test('reads the model\'s JSON answer around other text', () {
    final parsed = BookDetailsService.parseDetailsAnswer(
      'Here you go:\n{"synopsis": "A hero.", "tags": ["Fantasy", " "]}',
      tagCount: 2,
    );
    expect(parsed!.synopsis, 'A hero.');
    expect(parsed.tags, ['Fantasy']);
    expect(
      BookDetailsService.parseDetailsAnswer('no json', tagCount: 0),
      isNull,
    );
  });

  test('reads a Kakuyomu work page\'s details', () {
    const html = '''
<html><body><script id="__NEXT_DATA__" type="application/json">
{"props":{"pageProps":{"__APOLLO_STATE__":{"Work:123":{
  "introduction":"あらすじです。","catchphrase":"キャッチ","tagLabels":["ファンタジー","異世界転移"],
  "publicEpisodeCount":207,"serialStatus":"RUNNING","adminCoverImageUrl":"https://example.com/c.jpg",
  "publishedAt":"2016-06-04T04:14:52Z","lastEpisodePublishedAt":"2026-08-15T05:58:10Z"
}}}}}
</script></body></html>''';
    final details = parseKakuyomuWorkDetails(html, workId: '123')!;
    expect(details.introduction, 'あらすじです。');
    expect(details.catchphrase, 'キャッチ');
    expect(details.tags, ['ファンタジー', '異世界転移']);
    expect(details.episodeCount, 207);
    expect(details.status, 'ongoing');
    expect(details.coverUrl, 'https://example.com/c.jpg');
    expect(details.publishedAt!.toUtc(), DateTime.utc(2016, 6, 4, 4, 14, 52));
    expect(
      details.lastEpisodeAt!.toUtc(),
      DateTime.utc(2026, 8, 15, 5, 58, 10),
    );
  });

  test('story dates read as a line', () {
    expect(
      storyDatesLabel(
        started: DateTime(2019, 3, 2),
        latest: DateTime(2024, 5, 17),
      ),
      'Started Mar 2019 · Latest chapter 17 May 2024',
    );
    expect(
      storyDatesLabel(latest: DateTime(2024, 5, 17), finished: true),
      'Last chapter 17 May 2024',
    );
    expect(
      storyDatesLabel(
        started: DateTime(2020, 1, 1),
        latest: DateTime(2020, 1, 1),
        shortStory: true,
      ),
      'Posted Jan 2020',
    );
    expect(storyDatesLabel(), isNull);
  });

  group('translating the synopsis', () {
    late AppDatabase db;
    setUp(() async {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: 'book',
              title: '本',
              language: 'ja',
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
              synopsis: const Value('あらすじ'),
            ),
          );
    });
    tearDown(() => db.close());

    AIService ai(_HeldBackend backend) => AIService(
      apiKey: 'k',
      provider: AIProvider.openai,
      model: 'm',
      backend: backend,
    );

    // Holding the work is what keeps the background notification up and
    // the app running while the phone is locked.
    test('holds background work until it is done', () async {
      final backend = _HeldBackend('{"synopsis": "A synopsis.", "tags": []}');
      final key = BookDetailsService.backgroundWorkKey('book');
      final done = BookDetailsService(db).translate('book', ai(backend));
      await pumpEventQueue();
      expect(BackgroundWork.instance.isHeld(key), isTrue);

      backend.reply.complete();
      await done;
      expect(BackgroundWork.instance.isHeld(key), isFalse);
      final book = await db.booksDao.getBook('book');
      expect(book!.translatedSynopsis, 'A synopsis.');
    });

    test('lets go of background work when it fails', () async {
      final backend = _HeldBackend('Not JSON.')..reply.complete();
      final key = BookDetailsService.backgroundWorkKey('book');
      await expectLater(
        BookDetailsService(db).translate('book', ai(backend)),
        throwsFormatException,
      );
      expect(BackgroundWork.instance.isHeld(key), isFalse);
    });
  });
}
