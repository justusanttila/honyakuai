import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/domain/services/html_debris.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_markers.dart';

import '../helpers/requests.dart';
import '../helpers/texts.dart';

void main() {
  AlignedAnswer align(String answer) =>
      ParagraphMarkers.align(answer: answer, asked: [1, 2, 3], follows: {2, 3});

  test('paragraphs are numbered through the whole request, with breaks '
      'between scenes', () {
    final request = requestFor([
      textOf([('一。', null), ('二。', null)], gaps: {2}),
      textOf([('三。', null)], chapterIndex: 1, firstId: 10),
    ]);
    expect(request.pages(), {'p0': '⟦1⟧ 一。\n\n\n⟦2⟧ 二。', 'p1': '⟦3⟧ 三。'});
    expect(request.pages({3}), {'p1': '⟦3⟧ 三。'});
  });

  test('a paragraph split over two lines stays with its source', () {
    // The case from the review screen: dialogue and narration of one
    // source paragraph came back as two lines.
    final page = align(
      '⟦1⟧ "Everyone~!"\n\nThe program began with Ayaka\'s call.\n\n'
      '⟦2⟧ There was no promotion this time.\n\n'
      '⟦3⟧ Ratings were in the 90s.',
    );
    expect(page.refused, isNull);
    expect(page.texts, {
      1: '"Everyone~!" The program began with Ayaka\'s call.',
      2: 'There was no promotion this time.',
      3: 'Ratings were in the 90s.',
    });
  });

  test('a missing paragraph is an error, and the others are used', () {
    final output = answered(
      requestOf([
        ['皆さん！', '今回も番宣はなかった。', '視聴率は高かった。'],
      ]),
      [
        {
          'pages': {'p0': '⟦1⟧ Everyone!\n\n⟦3⟧ Ratings were high.'},
        },
      ],
    );
    expect(output.issues.map((i) => i.code), ['paragraph_missing']);
    expect(output.issues.single.alias, 'c1.2');
    expect(output.untranslated.single.source, '今回も番宣はなかった。');
    expect(output.translated.map((p) => p.alias), ['c1.1', 'c1.3']);
  });

  test('only what is missing is asked for again', () {
    final output = answered(
      requestOf([
        ['一つ目。', '二つ目。', '三つ目。'],
      ]),
      [
        {
          'pages': {'p0': '⟦1⟧ The first.\n⟦3⟧ The third.'},
        },
        // The model sends the others along, worded anew: they are kept as
        // they came first.
        {
          'pages': {'p0': '⟦1⟧ Number one.\n⟦2⟧ The second.\n⟦3⟧ Number 3.'},
        },
      ],
    );
    expect(output.isComplete, isTrue);
    expect(output.issues, isEmpty);
    expect(output.translated.map((p) => p.translation), [
      'The first.',
      'The second.',
      'The third.',
    ]);
  });

  test('a paragraph lost where the answer was cut off is asked for again', () {
    final output = answered(
      requestOf([
        ['一つ目。', '二つ目。'],
      ]),
      [
        {
          'pages': {'p0': '⟦1⟧ The first.\n⟦2⟧ The sec'},
        },
      ],
      stopReason: 'length',
    );
    expect(output.translated.single.translation, 'The first.');
    expect(output.issues.single.code, 'paragraph_missing');
    expect(output.issues.single.message, contains('cut off'));
  });

  test('markers that were not asked for refuse the page', () {
    expect(align('⟦1⟧ A\n⟦2⟧ B\n⟦3⟧ C\n⟦4⟧ D').refused, contains('⟦4⟧'));
  });

  test('answers without markers are used only when the count matches', () {
    expect(align('A\n\nB\n\nC').texts, {1: 'A', 2: 'B', 3: 'C'});
    final shifted = align('A\n\nA2\n\nB\n\nC');
    expect(shifted.texts, isEmpty);
    expect(shifted.refused, isNotNull);
  });

  group('text from before the request', () {
    test('copied with its markers before the page is left out', () {
      final page = align(
        '⟦1⟧ Old one.\n\n⟦2⟧ Old two.\n\n⟦3⟧ Old three.\n\n⟦4⟧ Old four.\n\n'
        '⟦1⟧ One.\n\n⟦2⟧ Two.\n\n⟦3⟧ Three.',
      );
      expect(page.texts, {1: 'One.', 2: 'Two.', 3: 'Three.'});
      expect(page.extra, isNull);
    });

    test('before the first marker is not glued to the first paragraph', () {
      const answer =
          'He closed the door.\n\n⟦1⟧ One.\n\n⟦2⟧ Two.\n\n⟦3⟧ Three.';
      final page = align(answer);
      expect(page.texts, {1: 'One.', 2: 'Two.', 3: 'Three.'});
      expect(page.extra, 'He closed the door.');
      final output = answered(
        requestOf([
          ['一。', '二。', '三。'],
        ]),
        [
          {
            'pages': {'p0': answer},
          },
        ],
      );
      expect(output.issues.single.code, 'extra_text');
      expect(output.issues.single.severity, IssueSeverity.warning);
    });

    test('a first paragraph whose marker was left out keeps its text', () {
      final page = align('One.\n\n⟦2⟧ Two.\n\n⟦3⟧ Three.');
      expect(page.texts, {1: 'One.', 2: 'Two.', 3: 'Three.'});
      expect(page.extra, isNull);
    });

    test('a paragraph given again later with other text refuses the page', () {
      final page = align('⟦1⟧ One.\n\n⟦2⟧ Two.\n\n⟦3⟧ Three.\n\n⟦2⟧ Other.');
      expect(page.texts, isEmpty);
      expect(page.refused, contains('⟦2⟧'));
    });

    test('is found when it stands in this request\'s paragraphs', () {
      const old =
          'The rain kept falling outside the window as he waited for her.';
      const waited = 'He waited there until the morning light came in.';
      final previous = paired('雨が降っていた。\n彼は待った。', '$old\n$waited');
      List<ChapterParagraph> now(String text) =>
          paired('朝になった。\n彼女が来た。', text, chapterIndex: 1).paragraphs;
      final one = TranslationChecks.repeatedFrom(
        previous.paragraphs,
        now('$old Morning came.\nShe came.'),
      );
      expect(one.single.alias, 'c2.1');
      expect(one.single.severity, IssueSeverity.warning);
      final both = TranslationChecks.repeatedFrom(
        previous.paragraphs,
        now('$old\n$waited'),
      );
      expect(both.map((i) => i.severity), everyElement(IssueSeverity.error));
      expect(both, hasLength(2));
      expect(
        TranslationChecks.repeatedFrom(
          previous.paragraphs,
          now('Morning.\nShe came.'),
        ),
        isEmpty,
      );
    });
  });

  group('HTML the model wrote', () {
    test('is taken out, and emphasis kept as Markdown', () {
      expect(
        HtmlDebris.strip(
          '<p>One.</p>\n<p>Two.<br/></p>',
        ).split('\n').where((line) => line.trim().isNotEmpty),
        ['One.', 'Two.'],
      );
      expect(HtmlDebris.stripLine('<p>One.</p>'), 'One.');
      expect(HtmlDebris.stripLine('&lt;p&gt;One.&lt;/p&gt;'), 'One.');
      expect(
        HtmlDebris.stripLine('A <em>very</em> <b>big</b> dog.'),
        'A *very* **big** dog.',
      );
    });

    test('the novel\'s own angle brackets stay', () {
      for (final line in ['<Fire Ball>!', '<Status>', 'a < b > c', '<P>']) {
        expect(HtmlDebris.stripLine(line), line);
      }
      expect(HtmlDebris.strip('<p>', source: 'タグは<p>だ。'), '<p>');
    });
  });
}
