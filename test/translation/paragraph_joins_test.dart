import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_joins.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_markers.dart';

import '../helpers/requests.dart';

const _broken = '姫宮梢ちゃんは、あまり友達のいないタイプだと聞いていたけれど、隣の皆女の';
const _rest = '子とは友人みたいだ。';

void main() {
  group('the model joins a broken sentence', () {
    final request = requestOf([
      ['僕は眺めていた。', _broken, _rest, '「またね！」'],
      ['次の章。'],
    ]);

    test('nothing is joined before the model sees the page', () {
      expect(request.asked.values.map((a) => a.paragraph.source).take(4), [
        '僕は眺めていた。',
        _broken,
        _rest,
        '「またね！」',
      ]);
    });

    test('a joined marker makes one paragraph of source and English', () {
      final output = answered(request, [
        {
          'pages': {
            'p0':
                '⟦1⟧ I watched.\n⟦2+3⟧ She seemed to be friends with the '
                'Minazuki girl beside her.\n⟦4⟧ "See you!"',
            'p1': '⟦5⟧ Next chapter.',
          },
        },
      ]);
      final rows = output.translated;
      expect(rows.map((p) => p.source), [
        '僕は眺めていた。',
        '$_broken$_rest',
        '「またね！」',
        '次の章。',
      ]);
      expect(rows[1].alias, 'c1.2');
      expect(
        rows[1].translation,
        'She seemed to be friends with the Minazuki girl beside her.',
      );
      expect(rows[3].alias, 'c2.1');
      expect(
        output.issues.where((i) => i.severity == IssueSeverity.error),
        isEmpty,
      );
    });

    test('the paragraphs after a joined one keep their numbers', () {
      final output = answered(request, [
        {
          'pages': {
            'p0': '⟦1⟧ I watched.\n⟦2+3⟧ Friends with the girl beside her.',
            'p1': '⟦5⟧ Next chapter.',
          },
        },
      ]);
      final missing = output.issues.where((i) => i.code == 'paragraph_missing');
      expect(missing.map((i) => i.alias), ['c1.4']);
    });
  });

  group('joined markers that are not taken', () {
    AlignedAnswer align(String answer) => ParagraphMarkers.align(
      answer: answer,
      asked: [1, 2, 3],
      follows: {2, 3},
    );

    test('paragraphs that do not follow each other', () {
      final page = align('⟦1+3⟧ One three.\n⟦2⟧ Two.');
      expect(page.joined, isEmpty);
      expect(page.texts.keys, unorderedEquals([1, 2]));
    });

    test('a joined paragraph that also has its own text', () {
      final page = align('⟦1+2⟧ One.\n⟦2⟧ Two.\n⟦3⟧ Three.');
      expect(page.joined, isEmpty);
      expect(page.texts, {1: 'One.', 2: 'Two.', 3: 'Three.'});
    });
  });

  test('two halves of a sentence join without a space in Japanese and with '
      'one in English', () {
    expect(ParagraphJoins.joinSource(_broken, _rest), '$_broken$_rest');
    expect(ParagraphJoins.joinTranslation('He ran', 'home.'), 'He ran home.');
  });
}
