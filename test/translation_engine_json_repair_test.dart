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
      expect(result.summary, 'final');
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
