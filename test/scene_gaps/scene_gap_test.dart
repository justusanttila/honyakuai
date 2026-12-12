import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/scene_gap_backfill.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/translation/domain/services/markdown_converter.dart';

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
      expect(BatchDocument.sourceGaps(md), {3});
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

  test('BatchDocument paragraphs know the gap before them', () {
    final doc = BatchDocument(
      batchIndex: 1,
      sourcePages: ['一\n二\n\n\n三'],
      translatedPages: ['One\nTwo\n\n\nThree'],
    );
    expect([for (final p in doc.paragraphs) p.gapBefore], [false, false, true]);
  });

  readerAndBackfillTests();
}

void readerAndBackfillTests() {
  test('the reader shows a scene break once, never next to one written', () {
    final c = ReaderSourceChapter(
      id: 1,
      title: '第1話',
      translatedTitle: 'One',
      sourceHref: 'chapter_0.xhtml',
      imageRefs: const [],
    );
    final book = buildReaderBook(
      title: 'Book',
      batches: [
        ReaderSourceBatch(
          batchIndex: 1,
          originalPages: const ['<p>x</p>'],
          document: BatchDocument(
            batchIndex: 1,
            sourcePages: const ['\n\n\n一\n二\n\n\n三\n\n\n◇◇◇\n\n\n四'],
            translatedPages: const ['One\nTwo\n\n\nThree\n\n\n◇◇◇\n\n\nFour'],
          ),
          chapters: [c],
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

  group('SceneGapBackfill', () {
    const oldHtml =
        '<p><span id="L1">朝だった。</span><br><span id="L2">外は晴れ。</span></p>'
        '<p><span id="L4">「行こう」</span></p>'
        '<p><span id="L8">夜になった。</span></p>';

    test('finds lines after gaps in the parser output', () {
      expect(
        SceneGapBackfill.linesAfterGaps(
          '<p><span id="L4">「行こう」</span></p>'
          '${SyosetuHtmlParser.sceneGapHtml}'
          '<p><span id="L8">夜になった。</span></p>',
        ),
        ['<p><span id="L8">夜になった。'],
      );
    });

    test('patches an older page once', () {
      final patched = SceneGapBackfill.patch(oldHtml, [
        '<p><span id="L8">夜になった。',
      ]);
      expect(
        patched,
        contains('${SyosetuHtmlParser.sceneGapHtml}<p><span id="L8">'),
      );
      expect(
        SceneGapBackfill.patch(patched, ['<p><span id="L8">夜になった。']),
        patched,
      );
      expect(
        MarkdownConverter.htmlToMarkdown(patched),
        '朝だった。\n外は晴れ。\n「行こう」\n\n\n夜になった。',
      );
    });

    test('carries gaps into stored source Markdown, joined lines too', () {
      const fresh = '朝だった。\n外は\n晴れ。\n\n\n夜になった。\n眠い。';
      // The model joined 外は + 晴れ。 when it translated.
      const stored = '朝だった。\n外は晴れ。\n夜になった。\n眠い。';
      expect(
        SceneGapBackfill.gapsInto(stored, fresh),
        '朝だった。\n外は晴れ。\n\n\n夜になった。\n眠い。',
      );
      expect(SceneGapBackfill.gapsInto(fresh, fresh), fresh);
    });
  });
}
