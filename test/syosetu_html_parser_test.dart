import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';

void main() {
  late SyosetuHtmlParser parser;

  setUp(() {
    parser = SyosetuHtmlParser();
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Parser metadata
  // ─────────────────────────────────────────────────────────────────────────

  group('metadata', () {
    test('id is syosetu_html', () {
      expect(parser.id, 'syosetu_html');
    });

    test('supportedExtensions contains .html and .txt', () {
      expect(parser.supportedExtensions, containsAll(['.html', '.txt']));
    });

    test('canParse returns true for .html files', () {
      expect(parser.canParse('novel.html'), isTrue);
    });

    test('canParse returns true for .txt files', () {
      expect(parser.canParse('novel.txt'), isTrue);
    });

    test('canParse returns false for .epub files', () {
      expect(parser.canParse('novel.epub'), isFalse);
    });

    test('canParse is case-insensitive', () {
      expect(parser.canParse('novel.HTML'), isTrue);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Simple single-chapter document
  // ─────────────────────────────────────────────────────────────────────────

  group('parseContent – single chapter', () {
    const singleChapter = '''
<!DOCTYPE html>
<html>
<head><title>My Novel</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">001　Chapter One</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text">
    <p id="L1">First paragraph.</p>
    <p id="L2">Second paragraph.</p>
  </div>
</div>
</body>
</html>
''';

    late BookParseResult result;
    setUp(() {
      result = parser.parseContent(singleChapter);
    });

    test('extracts book title from <title>', () {
      expect(result.title, 'My Novel');
    });

    test('author defaults to Unknown Author', () {
      expect(result.author, 'Unknown Author');
    });

    test('extracts one chapter', () {
      expect(result.chapters, hasLength(1));
    });

    test('chapter title matches h1 text', () {
      expect(result.chapters.first.title, '001　Chapter One');
    });

    test('chapter id is chapter_0', () {
      expect(result.chapters.first.id, 'chapter_0');
    });

    test('chapter pageType is chapter', () {
      expect(result.chapters.first.pageType, 'chapter');
    });

    test('chapter htmlContent includes paragraph text', () {
      expect(result.chapters.first.htmlContent, contains('First paragraph.'));
    });

    test('chapter htmlContent includes second paragraph', () {
      expect(result.chapters.first.htmlContent, contains('Second paragraph.'));
    });

    test('lines in the same div are joined by br in one paragraph', () {
      expect(
        result.chapters.first.htmlContent,
        contains('First paragraph.</span><br><span id="L2">Second paragraph.'),
      );
    });

    test('chapter sourceHref matches id', () {
      expect(result.chapters.first.sourceHref, 'chapter_0.xhtml');
    });

    test('chapter has no image refs', () {
      expect(result.chapters.first.imageRefs, isEmpty);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Multi-chapter document (resembles the real Syosetu format)
  // ─────────────────────────────────────────────────────────────────────────

  group('parseContent – multiple chapters', () {
    const multiChapter = '''
<!DOCTYPE html>
<html>
<head><title>Great Novel</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">101　来栖美亜４２</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text p-novel__text--preface">
    <p id="Lp1">Preface line.</p>
  </div>
  <div class="js-novel-text p-novel__text">
    <p id="L1">Body paragraph one.</p>
  </div>
  <div class="js-novel-text p-novel__text p-novel__text--afterword">
    <p id="La1">Afterword line.</p>
  </div>
</div>

<h1 class="p-novel__title p-novel__title--rensai">102　来栖美亜４３</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text">
    <p id="L1">Chapter two body.</p>
  </div>
</div>
</body>
</html>
''';

    late BookParseResult result;
    setUp(() {
      result = parser.parseContent(multiChapter);
    });

    test('extracts two chapters', () {
      expect(result.chapters, hasLength(2));
    });

    test('first chapter title', () {
      expect(result.chapters[0].title, '101　来栖美亜４２');
    });

    test('second chapter title', () {
      expect(result.chapters[1].title, '102　来栖美亜４３');
    });

    test('first chapter id is chapter_0', () {
      expect(result.chapters[0].id, 'chapter_0');
    });

    test('second chapter id is chapter_1', () {
      expect(result.chapters[1].id, 'chapter_1');
    });

    test('first chapter includes preface content', () {
      expect(result.chapters[0].htmlContent, contains('Preface line.'));
    });

    test('first chapter includes body content', () {
      expect(result.chapters[0].htmlContent, contains('Body paragraph one.'));
    });

    test('first chapter includes afterword content', () {
      expect(result.chapters[0].htmlContent, contains('Afterword line.'));
    });

    test('different div containers are separated by br', () {
      expect(
        result.chapters[0].htmlContent,
        contains('Preface line.</span></p><br><p><span id="L1">Body paragraph one.'),
      );
    });

    test('second chapter content is correct', () {
      expect(result.chapters[1].htmlContent, contains('Chapter two body.'));
    });

    test('chapters have empty htmlPrefix and htmlSuffix', () {
      for (final ch in result.chapters) {
        expect(ch.htmlPrefix, isEmpty);
        expect(ch.htmlSuffix, isEmpty);
      }
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Edge cases
  // ─────────────────────────────────────────────────────────────────────────

  group('parseContent – edge cases', () {
    test('missing <title> falls back to "Unknown Title"', () {
      const html = '''
<html><body>
<h1 class="p-novel__title p-novel__title--rensai">Chapter</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text"><p>Text.</p></div>
</div>
</body></html>
''';
      final result = parser.parseContent(html);
      expect(result.title, 'Unknown Title');
    });

    test('chapter with no following p-novel__body is skipped', () {
      const html = '''
<html>
<head><title>Book</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">Chapter One</h1>
<!-- no p-novel__body follows -->
<h1 class="p-novel__title p-novel__title--rensai">Chapter Two</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text"><p>Body.</p></div>
</div>
</body></html>
''';
      final result = parser.parseContent(html);
      // Only chapter two has a body so only it should appear
      expect(result.chapters, hasLength(1));
      expect(result.chapters.first.title, 'Chapter Two');
    });

    test('empty document returns no chapters', () {
      final result = parser.parseContent('<html><body></body></html>');
      expect(result.chapters, isEmpty);
    });

    test('chapter with empty body is skipped', () {
      const html = '''
<html>
<head><title>Book</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">Empty Chapter</h1>
<div class="p-novel__body">
</div>
</body></html>
''';
      final result = parser.parseContent(html);
      expect(result.chapters, isEmpty);
    });

    test('preserves paragraph id attributes in htmlContent', () {
      const html = '''
<html>
<head><title>Book</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">Ch 1</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text">
    <p id="L42">Important paragraph.</p>
  </div>
</div>
</body></html>
''';
      final result = parser.parseContent(html);
      expect(result.chapters.first.htmlContent, contains('id="L42"'));
    });

    test('break-only p nodes split paragraphs', () {
      const html = '''
<html>
<head><title>Book</title></head>
<body>
<h1 class="p-novel__title p-novel__title--rensai">Ch 1</h1>
<div class="p-novel__body">
  <div class="js-novel-text p-novel__text">
    <p id="L1">Alpha.</p>
    <p id="L2"><br></p>
    <p id="L3">Beta.</p>
  </div>
</div>
</body></html>
''';
      final result = parser.parseContent(html);
      expect(result.chapters.first.htmlContent, contains('<p><span id="L1">Alpha.</span></p><p><span id="L3">Beta.</span></p>'));
    });
  });
}
