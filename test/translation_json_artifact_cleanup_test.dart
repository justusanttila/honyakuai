import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  group('TranslationEngine.parseResponse - JSON artifact cleanup', () {
    test('removes },{ artifacts between paragraphs', () {
      final response = '''{
  "content": "<p>First paragraph</p>},{<p>Second paragraph</p>",
  "batch_summary": "Test summary",
  "glossary_entries": []
}''';
      
      final result = TranslationEngine.parseResponse(response);
      expect(result, isNotEmpty);
      expect(result[0].translatedHtml, contains('<p>First paragraph</p>'));
      expect(result[0].translatedHtml, contains('<p>Second paragraph</p>'));
      expect(result[0].translatedHtml, isNot(contains('},')));
      expect(result[0].translatedHtml, isNot(contains(',{')));
    });

    test('removes }{ artifacts between paragraphs', () {
      final response = '''{
  "content": "<p>First paragraph</p>}{<p>Second paragraph</p>",
  "batch_summary": "Test summary",
  "glossary_entries": []
}''';
      
      final result = TranslationEngine.parseResponse(response);
      expect(result, isNotEmpty);
      expect(result[0].translatedHtml, contains('<p>First paragraph</p>'));
      expect(result[0].translatedHtml, contains('<p>Second paragraph</p>'));
      expect(result[0].translatedHtml, isNot(contains('}{')));
    });

    test('removes },{ with whitespace and newlines', () {
      final response = '''{
  "content": "<p>First paragraph</p>}\n  ,\n  {<p>Second paragraph</p>",
  "batch_summary": "Test summary",
  "glossary_entries": []
}''';
      
      final result = TranslationEngine.parseResponse(response);
      expect(result, isNotEmpty);
      expect(result[0].translatedHtml, contains('First paragraph'));
      expect(result[0].translatedHtml, contains('Second paragraph'));
      expect(result[0].translatedHtml, isNot(contains('}')));
      expect(result[0].translatedHtml, isNot(contains('{')));
    });

    test('handles multiple JSON artifacts in content', () {
      final response = '''{
  "content": "<p>Para 1</p>},{<p>Para 2</p>}{<p>Para 3</p>},{<p>Para 4</p>",
  "batch_summary": "Test",
  "glossary_entries": []
}''';
      
      final result = TranslationEngine.parseResponse(response);
      expect(result, isNotEmpty);
      expect(result[0].translatedHtml, contains('Para 1'));
      expect(result[0].translatedHtml, contains('Para 2'));
      expect(result[0].translatedHtml, contains('Para 3'));
      expect(result[0].translatedHtml, contains('Para 4'));
      // Should not contain any JSON artifact patterns
      expect(result[0].translatedHtml, isNot(matches(RegExp(r'}\s*,\s*\{'))));
      expect(result[0].translatedHtml, isNot(matches(RegExp(r'}\s*\{'))));
    });

    test('preserves valid HTML content with braces in attributes', () {
      // This ensures we don't break legitimate uses of braces
      // (though HTML attributes shouldn't use braces, just being safe)
      final response = '''{
  "content": "<p>Text with valid content</p><p>More content</p>",
  "batch_summary": "Test",
  "glossary_entries": []
}''';
      
      final result = TranslationEngine.parseResponse(response);
      expect(result, isNotEmpty);
      expect(result[0].translatedHtml, contains('<p>'));
      expect(result[0].translatedHtml, contains('</p>'));
    });
  });
}
