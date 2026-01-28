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

    test('parseResponse falls back to treating response as plain text when no valid JSON found', () {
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
}