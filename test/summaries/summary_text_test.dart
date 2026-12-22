import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/summaries/domain/summary_text.dart';
import 'package:honyakuai/features/translation/domain/request/translation_request.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  const ja = LanguagePair.japaneseToEnglish;

  test('lines are read however the model marks them', () {
    final rows = {for (var n = 1; n <= 20; n++) n: 100 + n};
    expect(
      SummaryText.parse(
        '- 3 Rin lends Kaito the sword.\n'
        '* ⟦7⟧ Kaito swears to return it.\n'
        '- [12]: Mio overhears them.\n'
        '- It is unclear who took it.\n'
        '- 99 Nothing is there.\n\n',
        rows: rows,
        wanted: 5,
      ),
      {
        103: 'Rin lends Kaito the sword.',
        107: 'Kaito swears to return it.',
        112:
            'Mio overhears them.\nIt is unclear who took it.\n'
            '99 Nothing is there.',
      },
    );
    expect(
      SummaryText.parse(['- 2 One.', 5, '- 4 Two.'], rows: rows, wanted: 2),
      {102: 'One.', 104: 'Two.'},
    );
    expect(SummaryText.parse({'a': 1}, rows: rows, wanted: 1), isEmpty);
    expect(SummaryText.parse(null, rows: rows, wanted: 1), isEmpty);
  });

  test('a model that writes the text again is cut off', () {
    final rows = {for (var n = 1; n <= 20; n++) n: n};
    final lines = [for (var n = 1; n <= 20; n++) '- $n Line.'].join('\n');
    expect(SummaryText.parse(lines, rows: rows, wanted: 2), hasLength(4));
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
