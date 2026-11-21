import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_joins.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_markers.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

const _broken = '姫宮梢ちゃんは、あまり友達のいないタイプだと聞いていたけれど、隣の皆女の';
const _rest = '子とは友人みたいだ。';

/// A Syosetu chapter as the import writes it, one `<p>` per line.
String _chapter(List<String> lines) =>
    '''
<html><head><title>Novel</title></head><body>
<article class="p-novel">
<h1 class="p-novel__title p-novel__title--rensai">第一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">
${[for (var i = 0; i < lines.length; i++) '<p id="L${i + 1}">${lines[i]}</p>'].join('\n')}
</div></div></article></body></html>''';

String _html(List<String> lines) => SyosetuHtmlParser()
    .parseContent(_chapter(lines))
    .chapters
    .single
    .htmlContent;

void main() {
  group('the model joins a broken sentence', () {
    final prepared = PreparedBatch.fromPages([
      _html(['僕は眺めていた。', _broken, _rest, '「またね！」']),
      _html(['次の章。']),
    ]);

    test('nothing is joined before the model sees the page', () {
      expect(BatchDocument.contentLines(prepared.sourcePages.first), [
        '僕は眺めていた。',
        _broken,
        _rest,
        '「またね！」',
      ]);
    });

    test('a joined marker makes one paragraph of source and English', () {
      final output = TranslationEngine.finishBatch(
        prepared,
        batchIndex: 3,
        answer: {
          'pages': {
            'p0':
                '⟦1⟧ I watched.\n⟦2+3⟧ She seemed to be friends with the '
                'Minazuki girl beside her.\n⟦4⟧ "See you!"',
            'p1': '⟦5⟧ Next chapter.',
          },
        },
        relevantGlossary: const <GlossaryEntry>[],
      );
      final rows = output.document.paragraphs;
      expect(rows.map((p) => p.source), [
        '僕は眺めていた。',
        '$_broken$_rest',
        '「またね！」',
        '次の章。',
      ]);
      expect(rows[1].alias, 'b3.2');
      expect(
        rows[1].translation,
        'She seemed to be friends with the Minazuki girl beside her.',
      );
      expect(rows[3].translation, 'Next chapter.');
      expect(output.issues.where((i) => i.severity.name == 'error'), isEmpty);
    });

    test('a later missing paragraph is named by its new number', () {
      final output = TranslationEngine.finishBatch(
        prepared,
        batchIndex: 3,
        answer: {
          'pages': {
            'p0': '⟦1⟧ I watched.\n⟦2+3⟧ Friends with the girl.',
            'p1': '⟦5⟧ Next chapter.',
          },
        },
        relevantGlossary: const <GlossaryEntry>[],
      );
      final missing = output.issues.where((i) => i.code == 'paragraph_missing');
      expect(missing.map((i) => i.alias), ['b3.3']);
    });
  });

  group('joined markers that are not taken', () {
    AlignedPage align(String answer) => ParagraphMarkers.align(
      source: '一。\n二\n三。',
      answer: answer,
      page: 0,
      first: 1,
      batchIndex: 1,
    );

    test('paragraphs that do not follow each other', () {
      final page = align('⟦1+3⟧ One three.\n⟦2⟧ Two.');
      expect(page.joined, isEmpty);
      expect(page.issues.map((i) => i.code), ['paragraph_missing']);
    });

    test('a joined paragraph that also has its own text', () {
      final page = align('⟦1+2⟧ One.\n⟦2⟧ Two.\n⟦3⟧ Three.');
      expect(page.joined, isEmpty);
      expect(BatchDocument.contentLines(page.text), ['One.', 'Two.', 'Three.']);
    });
  });

  group('joins made by hand', () {
    test('are remembered in the page and applied before translating', () {
      final html = ParagraphJoins.write(_html(['朝が来た', 'そして夜が来た。', '終わり。']), {
        0,
      });
      expect(ParagraphJoins.read(html), {0});
      final source = PreparedBatch.fromPages([html]).sourcePages.single;
      expect(BatchDocument.contentLines(source), ['朝が来たそして夜が来た。', '終わり。']);
      expect(
        ParagraphJoins.write(html, {}),
        _html(['朝が来た', 'そして夜が来た。', '終わり。']),
      );
    });

    test('join across a blank line', () {
      expect(
        ParagraphJoins.apply('$_broken\n\n$_rest', manual: {0}),
        '$_broken$_rest',
      );
      expect(ParagraphJoins.apply('$_broken\n\n$_rest'), '$_broken\n\n$_rest');
    });
  });
}
