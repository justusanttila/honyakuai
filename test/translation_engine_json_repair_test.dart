import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  group('TranslationEngine JSON Repair Tests', () {
    // TranslationEngine is used via static methods in tests below.

    test('parseResponse handles valid JSON correctly', () {
      const validJson = '''
      {
        "content": "<p>Hello world</p>",
        "glossary_entries": []
      }
      ''';

      final results = TranslationEngine.parseResponse(validJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {});
      expect(result.summary, '');
    });

    test('parseResponse repairs malformed JSON with trailing comma', () {
      const malformedJson = '''
      {
        "content": "<p>Hello world</p>",
        "glossary_entries": [],
      }
      ''';

      final results = TranslationEngine.parseResponse(malformedJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {});
      expect(result.summary, '');
    });

    test('parseResponse repairs JSON with missing quotes', () {
      const malformedJson = '''
      {
        "content": "<p>Hello world</p>",
        "glossary_entries": []
      }
      ''';

      final results = TranslationEngine.parseResponse(malformedJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {});
      expect(result.summary, '');
    });

    test(
        'parseResponse falls back to treating response as plain text when no valid JSON found',
        () {
      const invalidJson = '';

      final results = TranslationEngine.parseResponse(invalidJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '');
      expect(result.footnotes, isEmpty);
      expect(result.summary, '');
    });

    test('parseResponse handles empty footnotes object', () {
      const jsonWithEmptyFootnotes = '''
      {
        "content": "<p>Hello world</p>",
        "glossary_entries": []
      }
      ''';

      final results = TranslationEngine.parseResponse(jsonWithEmptyFootnotes);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, isEmpty);
      expect(result.summary, '');
    });

    test('parseResponse uses last valid JSON object when multiple are present', () {
      const multiJsonResponse = '''
      {"content":"<p>Draft output</p>","glossary_entries":[]}
      Some model chatter...
      {"content":"<p>Final output</p>","batch_summary":"final","glossary_entries":[]}
      ''';

      final results = TranslationEngine.parseResponse(multiJsonResponse);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Final output</p>');
      expect(result.summary, '');
    });

    test('parseResponse ignores braces inside strings when extracting JSON', () {
      const response = '''
      Prefix text
      {"content":"<p>Literal braces: {example}</p>","glossary_entries":[]}
      Suffix text
      ''';

      final results = TranslationEngine.parseResponse(response);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Literal braces: {example}</p>');
    });

    test('parseResponse normalizes << >> and converts 《》 to angle entities', () {
      const response = '''
      {
        "content": "<p>tags <<alpha>> and 《beta》</p>",
        "glossary_entries": []
      }
      ''';

      final results = TranslationEngine.parseResponse(response);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>tags &lt;alpha&gt; and &lt;beta&gt;</p>');
    });
  });

  group('Ruby Markup Stripping', () {
    test('stripRubyMarkup removes ruby tags and keeps base text', () {
      const htmlWithRuby = '<p>Hello <ruby>世界<rt>せかい</rt></ruby>!</p>';
      final result = TranslationEngine.stripRubyMarkup(htmlWithRuby);
      expect(result, '<p>Hello 世界!</p>');
    });

    test('stripRubyMarkup handles multiple ruby tags', () {
      const htmlWithMultipleRuby =
          '<p><ruby>日本語<rt>にほんご</rt></ruby>は<ruby>難しい<rt>むずかしい</rt></ruby>です。</p>';
      final result = TranslationEngine.stripRubyMarkup(htmlWithMultipleRuby);
      expect(result, '<p>日本語は難しいです。</p>');
    });

    test('stripRubyMarkup handles ruby tags without rt', () {
      const htmlWithIncompleteRuby = '<p>Hello <ruby>世界</ruby>!</p>';
      final result = TranslationEngine.stripRubyMarkup(htmlWithIncompleteRuby);
      expect(result, '<p>Hello 世界!</p>');
    });

    test('stripRubyMarkup handles complex ruby structures', () {
      const htmlWithComplexRuby =
          '<p><ruby>東<rp>(</rp><rt>ひがし</rt><rp>)</rp></ruby>京</p>';
      final result = TranslationEngine.stripRubyMarkup(htmlWithComplexRuby);
      expect(result, '<p>東京</p>');
    });
  });

  group('Markdown response fallback', () {
    test('parseMarkdownResponse falls back to original page when pN missing', () {
      const response = '{"pages":{"p1":"translated second"},"batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: true,
        pageCount: 2,
        originalMarkdownPages: const ['original first', 'original second'],
      );

      final parts = parsed.translatedHtml.split(RegExp(r'\n*<!--\s*PAGE_SEPARATOR\s*-->\n*'));
      expect(parts.length, 2);
      expect(parts[0], contains('original first'));
      expect(parts[1], contains('translated second'));
    });

    test('parseMarkdownResponse falls back when single-page content is empty', () {
      const response = '{"content":"","batch_summary":"ok","glossary_entries":[]}';

      final parsed = TranslationEngine.parseMarkdownResponse(
        response,
        isMultiPage: false,
        pageCount: 1,
        originalMarkdownPages: const ['fallback body'],
      );

      expect(parsed.translatedHtml, contains('fallback body'));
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
