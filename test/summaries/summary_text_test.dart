import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/summaries/domain/summary_text.dart';
import 'package:honyakuai/features/translation/domain/request/translation_request.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  const ja = LanguagePair.japaneseToEnglish;

  Map<int, String> read(Object? answer, {int wanted = 5, int chapter = 1}) =>
      SummaryText.parse(
        SummaryText.linesOf(answer, chapter),
        rows: {for (var n = 1; n <= 400; n++) n: 1000 + n},
        wanted: wanted,
      );

  test('each line is an item with its chapter and paragraph', () {
    final answer = [
      {'chapter': 1, 'paragraph': 3, 'line': 'Rin lends Kaito the sword.'},
      {'chapter': 2, 'paragraph': 3, 'line': 'Mio leaves.'},
      {'chapter': '1', 'paragraph': 'c1.7', 'line': '- 7 Kaito swears.'},
      {'chapter': 1, 'paragraph': 9999, 'line': 'Nowhere.'},
      {'chapter': 1, 'line': 'Without a place.'},
      'nonsense',
    ];
    expect(read(answer), {
      1003: 'Rin lends Kaito the sword.',
      1007: 'Kaito swears.',
    });
    expect(read(answer, chapter: 2), {1003: 'Mio leaves.'});
  });

  test('lines under the chapter number are read too', () {
    expect(
      read({
        '1':
            '- 3 Rin lends Kaito the sword.\n'
            '* ⟦7⟧ Kaito swears to return it.\n'
            '- [12]: Mio overhears them.\n'
            '- A line without a paragraph.\n'
            '- 9999 Nothing is there.\n\n',
      }),
      {
        1003: 'Rin lends Kaito the sword.',
        1007: 'Kaito swears to return it.',
        1012: 'Mio overhears them.',
      },
    );
    expect(
      read({
        '1': ['- 2 One.', 5, '- 4 Two.'],
      }),
      {1002: 'One.', 1004: 'Two.'},
    );
    expect(read({'1': 5}), isEmpty);
    expect(read(null), isEmpty);
  });

  test('text that arrives split at its commas is put together again', () {
    expect(
      read({
        '1': [
          "'- 6 Haruka finds four otaku.\n"
              "- 19 Haruka identifies the otaku's jobs as Guardian",
          'Shinobi',
          'Saint',
          'and Mage.\n- 208 Some sought the "Puppeteer" and "Charm" skills.\'',
        ],
      }),
      {
        1006: 'Haruka finds four otaku.',
        1019:
            "Haruka identifies the otaku's jobs as Guardian, Shinobi, Saint, "
            'and Mage.',
        1208: 'Some sought the "Puppeteer" and "Charm" skills.',
      },
    );
    expect(
      read({
        '1': [
          '- 2 ${'Haruka is summoned with the class. ' * 8}\n'
              '- 120 ${'The god gives everyone a skill. ' * 8}\n'
              '- 210 Haruka takes the "Wooden Stick',
          '" which possesses a "Life-saving" effect.\n'
              '- 325 Haruka learns Fire Magic.',
        ],
      }).entries.skip(2).map((e) => (e.key, e.value)),
      [
        (
          1210,
          'Haruka takes the "Wooden Stick," which possesses a "Life-saving" '
              'effect.',
        ),
        (1325, 'Haruka learns Fire Magic.'),
      ],
    );
    expect(
      read([
        {
          'chapter': 1,
          'paragraph': 4,
          'line': ['Rin', 'Mio and Kaito leave.'],
        },
      ]),
      {1004: 'Rin, Mio and Kaito leave.'},
    );
  });

  test('a line cut at a quotation mark is left out', () {
    expect(
      read({
        '1': '- 2 Rin wins.\n- 4 Haruka takes the ',
        'Wooden Stick': 'which possesses',
        '2': '- 1 Mio leaves.',
      }),
      {1002: 'Rin wins.'},
    );
  });

  test('a model that writes the text again is cut off', () {
    final lines = [for (var n = 1; n <= 20; n++) '- $n Line.'].join('\n');
    expect(read({'1': lines}, wanted: 2), hasLength(4));
  });

  test('a line of its own is one short sentence', () {
    expect(SummaryText.single('- 12 Rin wins.'), 'Rin wins.');
    expect(SummaryText.single('1,000 soldiers fall.'), '1,000 soldiers fall.');
    expect(SummaryText.single(null), '');
    expect(
      () => SummaryText.single('- 1 Rin wins.\n- 3 Kaito leaves.'),
      throwsArgumentError,
    );
    expect(() => SummaryText.single('x' * 401), throwsArgumentError);
  });

  test('about a line is asked for each thousand tokens, and at least one', () {
    final long = 'これは長い文章です。' * 60;
    final request = requestOf([
      ['短い。'],
      [for (var i = 0; i < 10; i++) long],
    ]);
    final question = request.summaryQuestion(ja)!;
    expect(question, contains('chapter 1: 1,'));
    final asked = int.parse(
      RegExp(r'chapter 2: (\d+)').firstMatch(question)!.group(1)!,
    );
    expect(asked, inInclusiveRange(3, 9));
    expect(
      request.summaryQuestion(ja, except: {1}),
      isNot(contains('chapter 1')),
    );
    expect(request.summaryQuestion(ja, except: {1, 2}), isNull);
  });

  test('a few lines left of a chapter with a summary ask for none', () {
    final chapter = textOf([('一。', 'One.'), ('二。', null)]);
    TranslationRequest left({required bool hasSummary}) => TranslationRequest([
      RequestPart(
        chapter: chapter,
        paragraphs: [chapter.paragraphs[1]],
        hasSummary: hasSummary,
      ),
    ]);
    expect(left(hasSummary: true).summaryQuestion(ja), isNull);
    expect(left(hasSummary: false).summaryQuestion(ja), isNotNull);
  });

  test('the lines come with the translation, also after a retry', () {
    final request = requestOf([
      ['一。', '二。'],
      ['三。'],
    ]);
    final output = answered(request, [
      {
        'pages': {'p0': '⟦1⟧ One.', 'p1': '⟦3⟧ Three.'},
        'summaries': {'1': '- 1 Rin wins.'},
      },
      {
        'pages': {'p0': '⟦2⟧ Two.'},
        'summaries': {'1': '- 2 Later.', '2': '- 3 Kaito leaves.'},
      },
    ]);
    expect(output.summaries, {
      1: {1: 'Rin wins.'},
      2: {101: 'Kaito leaves.'},
    });
  });
}
