import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  group('TranslationEngine.parseMarkdownResponse', () {
    test('parseMarkdownResponse flags a missing page instead of keeping the Japanese', () {
      const response = '{"pages":{"p1":"translated second"},"batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: true,
        pageCount: 2,
        originalMarkdownPages: const ['original first', 'original second'],
      );

      final parts = parsed.translatedHtml.split(RegExp(r'\n*<!--\s*PAGE_SEPARATOR\s*-->\n*'));
      expect(parts.length, 2);
      expect(parts[0], isNot(contains('original first')));
      expect(parts[1], contains('translated second'));
      expect(parsed.output!.hasErrors, isTrue);
      expect(parsed.output!.issues.map((i) => i.code), contains('missing_page'));
    });

    test('parseMarkdownResponse flags empty single-page content', () {
      const response = '{"content":"","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
        originalMarkdownPages: const ['fallback body'],
      );

      expect(parsed.translatedHtml, isNot(contains('fallback body')));
      expect(parsed.output!.issues.map((i) => i.code), contains('missing_page'));
    });

    test('parseMarkdownResponse accepts missing glossary_entries', () {
      const response = '{"content":"hello"}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('hello'));
      expect(parsed.glossaryEntries, isEmpty);
    });

    test('parseMarkdownResponse accepts empty-string glossary_entries', () {
      const response = '{"content":"hello","glossary_entries":""}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('hello'));
      expect(parsed.glossaryEntries, isEmpty);
    });

    test('parseMarkdownResponse handles malformed key "content:"', () {
      const response = '{"content:":"hello","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('hello'));
    });

    test('parseMarkdownResponse handles common "content:"" corruption', () {
      const response = '{"content:""hello","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
        originalMarkdownPages: const ['fallback'],
      );

      expect(parsed.translatedHtml, isNotEmpty);
    });

    test('parseMarkdownResponse accepts envelope with empty-string key', () {
      const response = '{"":"hello from empty key","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('hello from empty key'));
    });

    test('parseMarkdownResponse accepts unknown single string payload key', () {
      const response = '{"weird_payload":"hello from weird key","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('hello from weird key'));
    });

    test('parseMarkdownResponse normalizes Japanese quote variants', () {
      const response =
          '{"content":"「a」『b』（c）《d》","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('<p>“a”‘b’(c)&lt;d&gt;</p>'));
    });

    test('parseMarkdownResponse normalizes Japanese quote variants in pages', () {
      const response =
          '{"pages":{"p0":"「a」《x》","p1":"『b』（y）"},"batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: true,
        pageCount: 2,
      );

      final parts = parsed.translatedHtml
          .split(RegExp(r'\n*<!--\s*PAGE_SEPARATOR\s*-->\n*'));
      expect(parts.length, 2);
      expect(parts[0], contains('<p>“a”&lt;x&gt;</p>'));
      expect(parts[1], contains('<p>‘b’(y)</p>'));
    });

    test('parseMarkdownResponse removes leaked backslash quote artifacts', () {
      const response =
          r'{"":"He said \"hello\" to me","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('<p>He said "hello" to me</p>'));
      expect(parsed.translatedHtml, isNot(contains(r'\"')));
    });

    test('parseMarkdownResponse accepts pages wrapped under empty key object', () {
      const response =
          '{"":{"p0":"first page","p1":"second page"},"glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: true,
        pageCount: 2,
      );

      final parts = parsed.translatedHtml
          .split(RegExp(r'\n*<!--\s*PAGE_SEPARATOR\s*-->\n*'));
      expect(parts.length, 2);
      expect(parts[0], contains('first page'));
      expect(parts[1], contains('second page'));
    });

    test('parseMarkdownResponse repairs stray backslash to newline', () {
      const response =
          r'{"content":"Line one\Line two","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('Line one'));
      expect(parsed.translatedHtml, contains('Line two'));
      expect(parsed.translatedHtml, isNot(contains(r'\Line two')));
    });

    test('parseMarkdownResponse escapes raw angle-bracket pseudo-tags', () {
      const response =
          '{"content":"look <text> here","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
      );

      expect(parsed.translatedHtml, contains('<p>look &lt;text&gt; here</p>'));
      expect(parsed.translatedHtml, isNot(contains('<text>')));
      expect(parsed.translatedHtml, isNot(contains('</text>')));
    });
  });
}
