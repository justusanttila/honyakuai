import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/summaries/domain/summary_maker.dart';

import '../helpers/texts.dart';

void main() {
  late AppDatabase db;
  late List<int> chapters;

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book');
    chapters = [
      await db.seedChapter('book', 0, [('一。', 'Rin wins.')]),
      await db.seedChapter('book', 1, [('二。', 'Kaito leaves.')]),
      await db.seedChapter('book', 2, [('三。', 'Mio waits.'), ('四。', null)]),
      await db.seedChapter('book', 3, [('五。', 'Rin returns.')]),
    ];
  });
  tearDown(() => db.close());

  Future<List<String>> lines() async => [
    for (final l in await db.summariesDao.linesOf('book'))
      '${l.alias} ${l.text}',
  ];

  Future<({int translated, int summarized, int characters})> counts() =>
      db.summariesDao.watchCounts('book').first;

  test('translated chapters without a summary get one', () async {
    final row = (await db.paragraphsDao.rowsOf(chapters[0])).single.id;
    await db.summariesDao.setLine(row, 'Already here.');
    var now = await counts();
    expect((now.translated, now.summarized), (3, 1));
    expect(now.characters, 'Kaito leaves.Rin returns.'.length);

    final asked = <String>[];
    final failed = await SummaryMaker(
      db: db,
      languages: LanguagePair.japaneseToEnglish,
      model: (_, prompt, {required maxTokens, cancelToken}) async {
        asked.add(prompt);
        return {'2': '- 1 Kaito goes away.', '4': '- 1 Rin comes back.'};
      },
    ).run('book');
    expect(failed, 0);
    // One request for both, with the English and not the original.
    expect(asked.single, contains('1 Kaito leaves.'));
    expect(asked.single, contains('1 Rin returns.'));
    expect(asked.single, isNot(contains('Rin wins.')));
    expect(asked.single, isNot(contains('Mio waits.')));
    expect(await lines(), [
      'c1.1 Already here.',
      'c2.1 Kaito goes away.',
      'c4.1 Rin comes back.',
    ]);
    now = await counts();
    expect((now.translated, now.summarized, now.characters), (3, 3, 0));
  });

  test(
    'stopped halfway it keeps what is made and goes on from there',
    () async {
      var requests = 0;
      final cancel = CancelToken();
      SummaryMaker maker({required bool stop}) => SummaryMaker(
        db: db,
        languages: LanguagePair.japaneseToEnglish,
        maxTokensPerRequest: 1,
        model: (_, prompt, {required maxTokens, cancelToken}) async {
          requests++;
          if (stop) cancel.cancel();
          final chapter = RegExp(
            r'Chapter (\d+)',
          ).firstMatch(prompt)!.group(1)!;
          return {chapter: '- 1 Event $chapter.'};
        },
      );
      await maker(stop: true).run('book', cancelToken: cancel);
      expect(requests, 1);
      expect(await lines(), ['c1.1 Event 1.']);

      final progress = <(int, int)>[];
      await maker(
        stop: false,
      ).run('book', onProgress: (done, total) => progress.add((done, total)));
      expect(requests, 3);
      expect(progress, [(0, 2), (1, 2), (2, 2)]);
      expect(await lines(), [
        'c1.1 Event 1.',
        'c2.1 Event 2.',
        'c4.1 Event 4.',
      ]);
    },
  );

  test(
    'a chapter reset meanwhile gets no lines, and no answer counts',
    () async {
      final failed = await SummaryMaker(
        db: db,
        languages: LanguagePair.japaneseToEnglish,
        model: (_, _, {required maxTokens, cancelToken}) async {
          await db.paragraphsDao.clearTranslations([chapters[0]]);
          return {'1': '- 1 Rin wins.', '2': '- 1 Kaito leaves.'};
        },
      ).run('book');
      expect(failed, 1);
      expect(await lines(), ['c2.1 Kaito leaves.']);
    },
  );

  test('a chapter with no usable line is asked for once more', () async {
    final asked = <String>[];
    final failed = await SummaryMaker(
      db: db,
      languages: LanguagePair.japaneseToEnglish,
      model: (_, prompt, {required maxTokens, cancelToken}) async {
        asked.add(prompt);
        return [
          {'chapter': 1, 'paragraph': 1, 'line': 'Rin wins.'},
          {'chapter': 2, 'paragraph': 99, 'line': 'Nowhere.'},
          if (asked.length > 1)
            {'chapter': 4, 'paragraph': 1, 'line': 'Rin returns.'},
        ];
      },
    ).run('book');
    expect(asked, hasLength(2));
    expect(asked.last, isNot(contains('Chapter 1:')));
    expect(failed, 1);
    expect(await lines(), ['c1.1 Rin wins.', 'c4.1 Rin returns.']);
  });

  test('a list saved on one paragraph is made again', () async {
    final first = (await db.paragraphsDao.rowsOf(chapters[0])).single.id;
    final second = (await db.paragraphsDao.rowsOf(chapters[1])).single.id;
    await db.summariesDao.setLine(first, "'- 6 Rin wins.\n- 19 As Guardian");
    await db.summariesDao.setLine(second, 'Kaito leaves.\nMio follows.');
    final now = await counts();
    expect((now.translated, now.summarized), (3, 1));
    await SummaryMaker(
      db: db,
      languages: LanguagePair.japaneseToEnglish,
      model: (_, _, {required maxTokens, cancelToken}) async => [
        {'chapter': 1, 'paragraph': 1, 'line': 'Rin wins.'},
        {'chapter': 4, 'paragraph': 1, 'line': 'Rin returns.'},
      ],
    ).run('book');
    expect(await lines(), [
      'c1.1 Rin wins.',
      'c2.1 Kaito leaves.\nMio follows.',
      'c4.1 Rin returns.',
    ]);
    expect((await counts()).summarized, 3);
  });

  test('an answer is read with or without words around the JSON', () {
    expect(summariesIn(jsonObjectIn('Here: {"summaries": {"3": "- 1 A."}}')), {
      '3': '- 1 A.',
    });
    expect(summariesIn(jsonObjectIn('{"3": "- 1 A."}')), {'3': '- 1 A.'});
    expect(
      summariesIn(jsonObjectIn('{"3": "- 1 The "Stick", they say, is gone."}')),
      {'3': '- 1 The "Stick", they say, is gone.'},
    );
    expect(summariesIn(jsonObjectIn('I cannot.')), isNull);
  });
}
