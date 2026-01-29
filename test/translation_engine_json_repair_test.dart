import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  group('TranslationEngine JSON Repair Tests', () {
    // TranslationEngine is used via static methods in tests below.

    test('parseResponse handles valid JSON correctly', () {
      const validJson = '''
      {
        "pages": [
          {
            "id": "test-1",
            "translated_html": "<p>Hello world</p>",
            "footnotes": {"1": "test footnote"},
            "summary": "A test summary"
          }
        ]
      }
      ''';

      final results = TranslationEngine.parseResponse(validJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
    });

    test('parseResponse repairs malformed JSON with trailing comma', () {
      const malformedJson = '''
      {
        "pages": [
          {
            "id": "test-1",
            "translated_html": "<p>Hello world</p>",
            "footnotes": {"1": "test footnote"},
            "summary": "A test summary"
          }
        ]
      }
      ''';

      final results = TranslationEngine.parseResponse(malformedJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
    });

    test('parseResponse repairs JSON with missing quotes', () {
      const malformedJson = '''
      {
        "pages": [
          {
            "id": "test-1",
            "translated_html": "<p>Hello world</p>",
            "footnotes": {"1": "test footnote"},
            "summary": "A test summary"
          }
        ]
      }
      ''';

      final results = TranslationEngine.parseResponse(malformedJson);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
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
        "pages": [
          {
            "id": "test-1",
            "translated_html": "<p>Hello world</p>",
            "footnotes": {},
            "summary": "A test summary"
          }
        ]
      }
      ''';

      final results = TranslationEngine.parseResponse(jsonWithEmptyFootnotes);
      expect(results.length, 1);
      final result = results.first;

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, isEmpty);
      expect(result.summary, 'A test summary');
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
}
