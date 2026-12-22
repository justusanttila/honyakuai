import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/paragraphs/domain/source_lines.dart';
import 'package:honyakuai/features/translation/domain/services/markdown_converter.dart';

import '../helpers/texts.dart';

String _novel(String body) =>
    '''
<html><head><title>本</title></head><body>
<article class="p-novel">
<h1 class="p-novel__title p-novel__title--rensai">一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">$body</div>
</div>
</article>
</body></html>''';

void main() {
  group('Syosetu import', () {
    test('two or more blank lines become a scene gap, one does not', () {
      final html = _novel('''
<p id="L1">　朝だった。</p>
<p id="L2">　外は晴れ。</p>
<p id="L3"><br /></p>
<p id="L4">「行こう」</p>
<p id="L5"><br /></p>
<p id="L6">　</p>
<p id="L7"><br /></p>
<p id="L8">　夜になった。</p>
<p id="L9"><br /></p>
<p id="L10"><br /></p>
''');
      final chapter = SyosetuHtmlParser().parseContent(html).chapters.single;
      final md = MarkdownConverter.htmlToMarkdown(chapter.htmlContent);
      expect(md, '朝だった。\n外は晴れ。\n「行こう」\n\n\n夜になった。');
      expect(sourceLinesOf(chapter.htmlContent), const [
        SourceLine('朝だった。'),
        SourceLine('外は晴れ。'),
        SourceLine('「行こう」'),
        SourceLine('夜になった。', gapBefore: true),
      ]);
    });

    test('blank lines before the first line are no gap', () {
      final html = _novel('''
<p id="p1" class="blank"><br /></p>
<p id="p2" class="blank"><br /></p>
<p id="p3">　始まり。</p>
''');
      final chapter = SyosetuHtmlParser().parseContent(html).chapters.single;
      final md = MarkdownConverter.htmlToMarkdown(chapter.htmlContent);
      expect(md, '始まり。');
    });
  });

  group('MarkdownConverter', () {
    test('a lone blank paragraph is ordinary spacing', () {
      expect(
        MarkdownConverter.htmlToMarkdown('<p>a</p><p><br/></p><p>b</p>'),
        'a\n\nb',
      );
    });

    test('blank paragraphs in a row are a scene gap', () {
      expect(
        MarkdownConverter.htmlToMarkdown(
          '<p>a</p><p><br/></p><p><br/></p><p><br/></p><p>b</p>',
        ),
        'a\n\n\nb',
      );
    });

    test('a gap at the end is dropped', () {
      expect(
        MarkdownConverter.htmlToMarkdown('<p>a</p><p><br/></p><p><br/></p>'),
        'a',
      );
    });

    test('export widens a scene gap', () {
      expect(
        MarkdownConverter.markdownToXhtml('a\n\n\nb'),
        '<p>a</p>\n<br/>\n<br/>\n<p>b</p>',
      );
    });
  });

  readerTests();
}

void readerTests() {
  test('the reader shows a scene break once, never next to one written', () {
    final book = buildReaderBook(
      title: 'Book',
      chapters: [
        ReaderSourceChapter(
          id: 1,
          title: '第1話',
          translatedTitle: 'One',
          sourceHref: 'chapter_0.xhtml',
          paragraphs: textOf(
            [
              ('一', 'One'),
              ('二', 'Two'),
              ('三', 'Three'),
              ('◇◇◇', '◇◇◇'),
              ('四', 'Four'),
            ],
            gaps: {1, 3, 4, 5},
          ).paragraphs,
        ),
      ],
    );
    expect(
      [
        for (final b in book.chapters.single.blocks)
          switch (b) {
            ReaderTextBlock() => b.text.plain,
            ReaderSceneGap() => '(gap)',
            ReaderImageBlock() => '(picture)',
          },
      ],
      ['One', 'One', 'Two', '(gap)', 'Three', '◇◇◇', 'Four'],
    );
  });
}
