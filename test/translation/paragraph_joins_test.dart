import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_joins.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

const _broken = '姫宮梢ちゃんは、あまり友達のいないタイプだと聞いていたけれど、隣の皆女の';
const _rest = '子とは友人みたいだ。二人の会話の内容は聞き取れない。';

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

String _sourceOf(List<String> lines) {
  final chapter = SyosetuHtmlParser()
      .parseContent(_chapter(lines))
      .chapters
      .single;
  return PreparedBatch.fromPages([chapter.htmlContent]).sourcePages.single;
}

void main() {
  group('ParagraphJoins.continues', () {
    test('a long line ending on a particle goes on in the next', () {
      expect(ParagraphJoins.continues(_broken, _rest), isTrue);
    });

    test('finished sentences, dialogue and short lines stay apart', () {
      expect(ParagraphJoins.continues('僕は二人のやりとりを眺めていた。', _rest), isFalse);
      expect(ParagraphJoins.continues(_broken, '「それじゃあ、またね！」'), isFalse);
      expect(ParagraphJoins.continues('俺の名前は', '山田太郎。'), isFalse);
      expect(
        ParagraphJoins.continues('そう思っていた僕の考えは甘かったのかもしれない', '次の日。'),
        isFalse,
      );
      expect(ParagraphJoins.continues(_broken, '{{IMG:0}}'), isFalse);
      expect(ParagraphJoins.continues(_broken, '◆◆◆'), isFalse);
    });

    test('a quote opened in one line and closed in the next', () {
      expect(
        ParagraphJoins.continues('「それでね、昨日の話なんだけど', '本当にびっくりしたの」'),
        isTrue,
      );
      expect(ParagraphJoins.continues('「それでね', '「うん」'), isFalse);
    });
  });

  group('pages sent to the model', () {
    test('a sentence broken over two Syosetu lines is one paragraph', () {
      final source = _sourceOf([
        '僕はしばらく、二人のやりとりを眺めていた。',
        _broken,
        _rest,
        '「それじゃあ梢ちゃん、またね！」',
      ]);
      expect(BatchDocument.contentLines(source), [
        '僕はしばらく、二人のやりとりを眺めていた。',
        '$_broken$_rest',
        '「それじゃあ梢ちゃん、またね！」',
      ]);
    });

    test('lines with a blank line between are not joined by guess', () {
      expect(ParagraphJoins.apply('$_broken\n\n$_rest'), '$_broken\n\n$_rest');
      expect(
        ParagraphJoins.apply('$_broken\n\n$_rest', manual: {0}),
        '$_broken$_rest',
      );
    });

    test('joins remembered in the page join any two lines', () {
      final chapter = SyosetuHtmlParser()
          .parseContent(_chapter(['朝が来た', 'そして夜が来た。', '終わり。']))
          .chapters
          .single;
      final html = ParagraphJoins.write(chapter.htmlContent, {0});
      expect(ParagraphJoins.read(html), {0});
      final source = PreparedBatch.fromPages([html]).sourcePages.single;
      expect(BatchDocument.contentLines(source), ['朝が来たそして夜が来た。', '終わり。']);
      expect(ParagraphJoins.write(html, {}), chapter.htmlContent);
    });
  });
}
