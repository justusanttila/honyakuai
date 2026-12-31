import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/listening/domain/pronunciations.dart';

import 'package:read_aloud/read_aloud.dart' show SpeechModel;

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

void main() {
  test('a selected word is taken without what hangs on it', () {
    expect(wordToSay(' “Omui-sama’s '), 'Omui');
    expect(wordToSay('onee-san,'), 'onee');
    expect(wordToSay('Shirogane Tsurugi'), 'Shirogane Tsurugi');
    expect(wordToSay('San'), 'San');
    expect(wordToSay('T’Pol'), 'T’Pol');
    expect(wordToSay('Then Omui came home'), isNull);
    expect(wordToSay('お姉さん'), isNull);
    expect(wordToSay('…'), isNull);
  });

  group('the words of a series', () {
    late AppDatabase db;
    late int series;
    late Pronunciations words;

    setUp(() async {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      series = await db.projectsDao.createProject('Saga');
      await db.seedBook('book', projectId: series);
      words = await Pronunciations.ofBook(db, 'book');
    });
    tearDown(() => db.close());

    test('are kept for it alone, one spelling for each', () async {
      await words.save('Omui', 'oh-moo-ee', everywhere: false);
      await words.save('OMUI', 'oh-mwee', everywhere: false);
      expect((await words.spellings).values, ['oh-mwee']);
      final other = await db.projectsDao.createProject('Other');
      expect(await Pronunciations(db, other).spellings, isEmpty);

      await words.remove((await words.of('omui'))!);
      expect(await words.spellings, isEmpty);
    });

    test('come before those for every book', () async {
      final other = Pronunciations(db, await db.projectsDao.createProject('B'));
      await db.seedBook('alone');
      final alone = await Pronunciations.ofBook(db, 'alone');
      await alone.save('Lyra', 'lie-ra', everywhere: true);
      await words.save('lyra', 'leer-a', everywhere: false);
      expect((await words.spellings).values, ['leer-a']);
      expect((await words.of('Lyra'))!.everywhere, isFalse);
      for (final book in [other, alone]) {
        expect((await book.spellings).values, ['lie-ra']);
        expect((await book.of('LYRA'))!.everywhere, isTrue);
      }

      // Saved for all, it is what this series has too.
      await words.save('Lyra', 'lee-ra', everywhere: true);
      for (final book in [words, other, alone]) {
        expect((await book.spellings).values, ['lee-ra']);
      }
      expect(await words.watchSeries().first, isEmpty);
      await words.remove((await words.watchEverywhere().first).single);
      expect(await alone.spellings, isEmpty);
    });

    test('of a voice with its own are kept apart from the others', () async {
      final own = await Pronunciations.ofBook(
        db,
        'book',
        voice: SpeechModel.pocket,
      );
      await words.save('Omui', 'oh-moo-ee', everywhere: false);
      await words.save('Lyra', 'lie-ra', everywhere: true);
      expect(await own.spellings, isEmpty);
      await own.save('lyra', 'leer-a', everywhere: true);
      expect((await own.missing()).map((w) => w.word), ['Omui']);

      await own.copyMissing();
      expect(await own.missing(), isEmpty);
      expect(await own.spellings, {'omui': 'oh-moo-ee', 'lyra': 'leer-a'});
      await own.save('Omui', 'oh-mwee', everywhere: true);
      expect((await own.of('omui'))!.everywhere, isTrue);
      expect(await own.watchSeries().first, isEmpty);
      await own.remove((await own.of('Lyra'))!);
      expect(await own.spellings, {'omui': 'oh-mwee'});
      expect(await words.spellings, {'omui': 'oh-moo-ee', 'lyra': 'lie-ra'});

      expect(own.spelledOut('Omui.', 'Omui', 'oh-moo-ee'), 'oh-moo-ee.');
      expect(words.spelledOut('Omui.', 'Omui', 'oh-moo-ee'), 'ohmooee.');
    });

    test('are not what an earlier build learned from the AI', () async {
      await db.wordReadingsDao.learn(series, {'Kael': 'kˈAl'});
      expect(await words.spellings, isEmpty);
      expect(await words.of('Kael'), isNull);
      expect(await words.watchSeries().first, isEmpty);
      await words.save('Kael', 'kale', everywhere: false);
      expect(await words.spellings, {'kael': 'kale'});
    });

    Future<List<String>> suggest(QueueBackend backend) => words.suggest(
      AIService(
        apiKey: 'k',
        provider: AIProvider.openai,
        model: 'm',
        backend: backend,
      ),
      'Shirogane',
      sentence: 'Shirogane left.',
    );

    test('are spelled by the AI, which hears of the original', () async {
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '白銀 剣',
          preferredEn: 'Shirogane Tsurugi',
          reading: const Value('しろがね'),
          aliases: const [],
          updatedAt: DateTime(2026),
          projectId: Value(series),
        ),
      );
      final backend = QueueBackend(
        [],
        texts: [
          '```json\n{"spellings": ["shee-roh-gah-nay", "しろがね", 3, '
              '"shee-roh-gah-nay", " sheero-gahneh "]}\n```',
        ],
      );
      expect(await suggest(backend), ['shee-roh-gah-nay', 'sheero-gahneh']);
      final asked = backend.textRequests.single.last.content;
      expect(asked, contains('"Shirogane Tsurugi" is 白銀 剣 (しろがね)'));
      expect(asked, contains('Shirogane left.'));
      // Only suggested.
      expect(await words.spellings, isEmpty);
    });

    test('an answer without spellings gives none', () async {
      expect(await suggest(QueueBackend([], texts: ['Sorry.'])), isEmpty);
    });
  });
}
