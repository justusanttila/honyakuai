import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';

void main() {
  test('Syosetu illustrations become placeholders with their address', () {
    final refs = <String>[];
    final html = SyosetuHtmlParser.extractImages(
      '<p>前</p><p><a href="//123.mitemin.net/i456/" target="_blank">'
      '<img src="//123.mitemin.net/userpageimage/viewimagebig/icode/i456/" alt="挿絵(By みてみん)" border="0"></a></p>',
      refs,
    );
    expect(html, '<p>前</p><p>{{IMG:0}}</p>');
    expect(refs, [
      'https://123.mitemin.net/userpageimage/viewimagebig/icode/i456/',
    ]);
  });

  test('a parsed chapter keeps its illustrations', () {
    final result = SyosetuHtmlParser().parseContent('''
<html><head><title>T</title></head><body>
<h1 class="p-novel__title p-novel__title--rensai">第一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">
<p id="L1">文章です。</p>
<p id="L2"><a href="//1.mitemin.net/i2/"><img src="//1.mitemin.net/img/i2/"></a></p>
</div></div></body></html>''');
    final chapter = result.chapters.single;
    expect(chapter.imageRefs, ['https://1.mitemin.net/img/i2/']);
    expect(chapter.htmlContent, contains('{{IMG:0}}'));
    expect(chapter.htmlContent, isNot(contains('<img')));
  });
}
