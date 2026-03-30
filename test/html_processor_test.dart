import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/html_processor.dart';
import 'package:honyakuai/features/epub/domain/services/epub_parser.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/translation/domain/services/markdown_converter.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';

void main() {
  group('HtmlProcessor.repairBodyContent', () {
    test('fixes stray attribute text outside a tag', () {
      const malformed =
          'class="main align-center">\n><img src="../image/kuchie-003.jpg" alt="image-0" /></p>\n</div>';
      final result = HtmlProcessor.repairBodyContent(malformed);
      // Should not start with a raw attribute outside a tag
      expect(result, isNot(startsWith('class=')));
      // Should be valid enough that it does not contain bare attribute fragments
      expect(result.contains('class="main align-center">'), isFalse);
    });

    test('repairs unclosed paragraph tags', () {
      const malformed = '<p>Hello world';
      final result = HtmlProcessor.repairBodyContent(malformed);
      expect(result, contains('<p>'));
      expect(result, contains('Hello world'));
    });

    test('returns original HTML on empty input', () {
      expect(HtmlProcessor.repairBodyContent(''), '');
    });

    test('does not break already valid HTML', () {
      const valid = '<p>Hello</p>\n<p>World</p>';
      final result = HtmlProcessor.repairBodyContent(valid);
      expect(result, contains('Hello'));
      expect(result, contains('World'));
    });

    test('self-closes <br> void element for XHTML', () {
      const html = '<p>line one<br>line two</p>';
      final result = HtmlProcessor.repairBodyContent(html);
      expect(result, contains('<br/>'));
      expect(result, isNot(contains('<br>')));
    });

    test('self-closes <img> void element for XHTML', () {
      const html = '<p><img src="image.jpg" alt="test"></p>';
      final result = HtmlProcessor.repairBodyContent(html);
      expect(result, contains('<img'));
      // Must end with /> not just > (XHTML self-close)
      expect(
        result,
        contains('/>'),
        reason: 'img tag should be self-closed as <img ... />',
      );
      // Should not have bare <img...> ending without self-close
      expect(
        RegExp(r'<img\b[^>]*[^/]>').hasMatch(result),
        isFalse,
        reason: 'img should not end with plain > without preceding /',
      );
    });

    test('self-closes <hr> void element for XHTML', () {
      const html = '<p>text</p><hr><p>more</p>';
      final result = HtmlProcessor.repairBodyContent(html);
      expect(result, contains('<hr/>'));
    });

    test('preserves already self-closed img tag', () {
      const html = '<p><img src="image.jpg"/></p>';
      final result = HtmlProcessor.repairBodyContent(html);
      expect(result, contains('<img'));
      // Must not double-close: <img ..../> is wrong
      expect(result, isNot(contains('//>')));
    });
  });

  group('HtmlProcessor.repairImagePlaceholders', () {
    test('converts {{:0}} to {{IMG:0}}', () {
      const input = 'Some text {{:0}} more text';
      expect(
        HtmlProcessor.repairImagePlaceholders(input),
        'Some text {{IMG:0}} more text',
      );
    });

    test('converts multiple garbled placeholders', () {
      const input = '{{:0}} text {{:1}} more {{:42}}';
      final result = HtmlProcessor.repairImagePlaceholders(input);
      expect(result, contains('{{IMG:0}}'));
      expect(result, contains('{{IMG:1}}'));
      expect(result, contains('{{IMG:42}}'));
    });

    test('leaves valid {{IMG:N}} placeholders unchanged', () {
      const input = 'text {{IMG:0}} and {{IMG:5}}';
      expect(HtmlProcessor.repairImagePlaceholders(input), input);
    });

    test('returns input unchanged when no placeholders present', () {
      const input = '<p>No placeholders here</p>';
      expect(HtmlProcessor.repairImagePlaceholders(input), input);
    });

    test('normalizes malformed {{IMG0}} format', () {
      const input = 'text {{IMG0}} and {{img12}}';
      final result = HtmlProcessor.repairImagePlaceholders(input);
      expect(result, contains('{{IMG:0}}'));
      expect(result, contains('{{IMG:12}}'));
    });

    test('normalizes malformed {{IMG:0n format', () {
      const input = 'text {{IMG:0n\nmore';
      final result = HtmlProcessor.repairImagePlaceholders(input);
      expect(result, contains('{{IMG:0}}'));
    });
  });

  group('EpubParser.restoreImages with garbled placeholders', () {
    test('restores {{:0}} as if it were {{IMG:0}}', () {
      const content = 'Before {{:0}} After';
      final result = EpubParser.restoreImages(content, ['../image/cover.jpg']);
      expect(result, contains('<img src="../image/cover.jpg"'));
      expect(result, isNot(contains('{{:0}}')));
      expect(result, isNot(contains('{{IMG:0}}')));
    });

    test('restores mixed garbled and valid placeholders', () {
      const content = '{{:0}} then {{IMG:1}}';
      final result = EpubParser.restoreImages(
        content,
        ['../image/a.jpg', '../image/b.jpg'],
      );
      expect(result, contains('<img src="../image/a.jpg"'));
      expect(result, contains('<img src="../image/b.jpg"'));
    });

    test('restores images with rebaseRelative', () {
      const content = '{{IMG:0}}';
      final result = EpubParser.restoreImages(
        content,
        ['image/cover.jpg'],
        rebaseRelative: true,
      );
      expect(result, contains('src="../image/cover.jpg"'));
    });

    test('restores {{IMG0}} as if it were {{IMG:0}}', () {
      const content = 'Before {{IMG0}} After';
      final result = EpubParser.restoreImages(content, ['../image/cover.jpg']);
      expect(result, contains('<img src="../image/cover.jpg"'));
      expect(result, isNot(contains('{{IMG0}}')));
    });

    test('restores {{IMG:0n}} as if it were {{IMG:0}}', () {
      const content = 'Before {{IMG:0n\nAfter';
      final result = EpubParser.restoreImages(content, ['../image/cover.jpg']);
      expect(result, contains('<img src="../image/cover.jpg"'));
    });
  });

  group('EpubParser.removeTitleFromContent', () {
    test('handles titles containing regex metacharacters', () {
      const title = 'Chapter (1) [Prologue]? + End.';
      const html =
          '<h2>Chapter (1) [Prologue]? + End.</h2><p>Actual body text</p>';

      final result = EpubParser.removeTitleFromContent(html, title);

      expect(result, isNot(contains('<h2>Chapter (1) [Prologue]? + End.</h2>')));
      expect(result, contains('<p>Actual body text</p>'));
    });
  });

  group('MarkdownConverter link roundtrip', () {
    test('preserves href links across HTML -> Markdown -> XHTML', () {
      const input = '<p><a href="p-004.xhtml#toc-003">第２章</a></p>';
      final md = MarkdownConverter.htmlToMarkdown(input);
      final xhtml = MarkdownConverter.markdownToXhtml(md);

      expect(md, contains('[第２章](p-004.xhtml#toc-003)'));
      expect(xhtml, contains('<a href="p-004.xhtml#toc-003">第２章</a>'));
    });

    test('single newline maps to adjacent paragraphs', () {
      const input = 'line1\nline2';
      final xhtml = MarkdownConverter.markdownToXhtml(input);

      expect(xhtml, contains('<p>line1</p>'));
      expect(xhtml, contains('<p>line2</p>'));
      expect(xhtml, isNot(contains('<br/><br/>')));
    });

    test('double newline maps to single br between paragraphs', () {
      const input = 'line1\n\nline2';
      final xhtml = MarkdownConverter.markdownToXhtml(input);

      expect(xhtml, contains('<p>line1</p>'));
      expect(xhtml, contains('<br/>'));
      expect(xhtml, isNot(contains('<br/><br/>')));
      expect(xhtml, contains('<p>line2</p>'));
    });

    test('html paragraphs roundtrip to single newline separation', () {
      const input = '<p>line1</p><p>line2</p>';
      final md = MarkdownConverter.htmlToMarkdown(input);
      final xhtml = MarkdownConverter.markdownToXhtml(md);

      expect(md, equals('line1\nline2'));
      expect(xhtml, contains('<p>line1</p>'));
      expect(xhtml, contains('<p>line2</p>'));
    });

    test('html paragraphs map to single newline in markdown', () {
      const input = '<p>text1</p><p>text2</p>';
      final md = MarkdownConverter.htmlToMarkdown(input);

      expect(md, equals('text1\ntext2'));
    });

    test('pretty-printed html paragraphs still map to single newline', () {
      const input = '<div>\n  <p>text1</p>\n  <p>text2</p>\n</div>';
      final md = MarkdownConverter.htmlToMarkdown(input);

      expect(md, equals('text1\ntext2'));
    });

      test('tilde is treated as literal text', () {
        const input = '~not-subscript~';
        final xhtml = MarkdownConverter.markdownToXhtml(input);

        expect(xhtml, contains('<p>~not-subscript~</p>'));
        expect(xhtml, isNot(contains('<sub>')));
      });

    test('spacer paragraph maps to double newline in markdown', () {
      const input = '<p>text1</p><p><br/></p><p>text2</p>';
      final md = MarkdownConverter.htmlToMarkdown(input);

      expect(md, equals('text1\n\ntext2'));
    });
  });

  group('TranslationEngine.buildMarkdownSystemPrompt with chapter titles', () {
    test('includes chapter titles section when titles provided', () {
      final prompt = TranslationEngine.buildMarkdownSystemPrompt(
        glossary: [],
        overallSummary: 'A novel.',
        priorChapterSummaries: [],
        isMultiPage: false,
        chapterTitles: ['Chapter One: The Beginning', 'Chapter Two: The Rise'],
      );
      expect(prompt, contains('CHAPTER TITLES'));
      expect(prompt, contains('- Chapter One: The Beginning'));
      expect(prompt, contains('- Chapter Two: The Rise'));
    });

    test('omits chapter titles section when list is empty', () {
      final prompt = TranslationEngine.buildMarkdownSystemPrompt(
        glossary: [],
        overallSummary: 'A novel.',
        priorChapterSummaries: [],
        isMultiPage: false,
        chapterTitles: [],
      );
      expect(prompt, isNot(contains('CHAPTER TITLES')));
    });

    test('system prompt emphasizes markdown format', () {
      final prompt = TranslationEngine.buildMarkdownSystemPrompt(
        glossary: [],
        overallSummary: '',
        priorChapterSummaries: [],
        isMultiPage: false,
      );
      expect(prompt, contains('MARKDOWN CONVENTIONS'));
      expect(prompt, contains('{{IMG:'));
    });

    test('glossary entries appear in system prompt', () {
      final entry = GlossaryEntry(
        term: '悪魔',
        preferredEnglish: 'demon',
        priority: 50,
      );
      final prompt = TranslationEngine.buildMarkdownSystemPrompt(
        glossary: [entry],
        overallSummary: '',
        priorChapterSummaries: [],
        isMultiPage: false,
      );
      expect(prompt, contains('悪魔 → demon'));
    });
  });

  group('HtmlProcessor.mergeTranslatedHtml with malformed input', () {
    test('handles body containing stray attribute text', () {
      // Simulates poor HTML output from the AI
      const poorHtml =
          '<body class="p-image">class="main align-center">\n><img src="../image/kuchie-003.jpg" alt="image-0" /></p>\n</div>\n</body>';
      final result = HtmlProcessor.mergeTranslatedHtml(
        htmlPrefix: '<?xml version="1.0"?><html><head><title>T</title></head>',
        htmlSuffix: '</html>',
        translatedBody: poorHtml,
        bookTitle: 'Test Book',
        pageType: 'chapter',
      );
      // Result must be well-formed XHTML (starts with prolog or <html>)
      expect(result, isNotEmpty);
      // Stray attribute fragments must not appear
      expect(result.contains('class="main align-center">'), isFalse);
    });

    test('preserves SVG fixed-layout image markup', () {
      const svgBody = '''
<div class="main">
<svg xmlns="http://www.w3.org/2000/svg" version="1.1"
 xmlns:xlink="http://www.w3.org/1999/xlink"
 width="100%" height="100%" viewBox="0 0 2048 1453">
<image width="2048" height="1453" xlink:href="../image/kuchie-003.jpg"/>
</svg>
</div>
''';

      final result = HtmlProcessor.mergeTranslatedHtml(
        htmlPrefix:
            '<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>',
        htmlSuffix: '</body></html>',
        translatedBody: svgBody,
        bookTitle: 'Test Book',
        pageType: 'frontmatter',
      );

      expect(result, contains('<svg'));
      expect(result, contains('<image'));
      expect(result, contains('xlink:href="../image/kuchie-003.jpg"'));
      expect(result, isNot(contains('<svg version="1.1" <image=""')));
    });
  });
}
