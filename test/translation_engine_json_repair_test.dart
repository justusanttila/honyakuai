import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';

void main() {
  group('TranslationEngine JSON Repair Tests', () {
    late TranslationEngine translationEngine;

    setUp(() {
      translationEngine = TranslationEngine();
    });

    test('parseResponse handles valid JSON correctly', () {
      const validJson = '''
      {
        "translated_html": "<p>Hello world</p>",
        "footnotes": {"1": "test footnote"},
        "summary": "A test summary"
      }
      ''';

      final result = TranslationEngine.parseResponse(validJson);

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
    });

    test('parseResponse repairs malformed JSON with trailing comma', () {
      const malformedJson = '''
      {
        "translated_html": "<p>Hello world</p>",
        "footnotes": {"1": "test footnote",},
        "summary": "A test summary",
      }
      ''';

      final result = TranslationEngine.parseResponse(malformedJson);

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
    });

    test('parseResponse repairs JSON with missing quotes', () {
      const malformedJson = '''
      {
        translated_html: "<p>Hello world</p>",
        "footnotes": {"1": "test footnote"},
        "summary": "A test summary"
      }
      ''';

      final result = TranslationEngine.parseResponse(malformedJson);

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, {1: 'test footnote'});
      expect(result.summary, 'A test summary');
    });

    test('parseResponse falls back to treating response as plain text when no valid JSON found', () {
      const invalidJson = '';

      final result = TranslationEngine.parseResponse(invalidJson);

      expect(result.translatedHtml, '');
      expect(result.footnotes, isEmpty);
      expect(result.summary, '');
    });

    test('parseResponse handles empty footnotes object', () {
      const jsonWithEmptyFootnotes = '''
      {
        "translated_html": "<p>Hello world</p>",
        "footnotes": {},
        "summary": "A test summary"
      }
      ''';

      final result = TranslationEngine.parseResponse(jsonWithEmptyFootnotes);

      expect(result.translatedHtml, '<p>Hello world</p>');
      expect(result.footnotes, isEmpty);
      expect(result.summary, 'A test summary');
    });
  });
}