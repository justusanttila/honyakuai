import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/listening/domain/pronunciations.dart';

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
      words = (await Pronunciations.ofBook(db, 'book'))!;
    });
    tearDown(() => db.close());

    test('are kept for it alone, one spelling for each', () async {
      await words.save('Omui', 'oh-moo-ee');
      await words.save('OMUI', 'oh-mwee');
      expect((await words.spellings).values, ['oh-mwee']);
      final other = await db.projectsDao.createProject('Other');
      expect(await Pronunciations(db, other).spellings, isEmpty);

      await words.remove((await words.of('omui'))!);
      expect(await words.spellings, isEmpty);
      await db.seedBook('alone');
      expect(await Pronunciations.ofBook(db, 'alone'), isNull);
    });

    test('are not what an earlier build learned from the AI', () async {
      await db.wordReadingsDao.learn(series, {'Kael': 'kˈAl'});
      expect(await words.spellings, isEmpty);
      expect(await words.of('Kael'), isNull);
      expect(await words.watch().first, isEmpty);
      await words.save('Kael', 'kale');
      expect(await words.spellings, {'Kael': 'kale'});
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
