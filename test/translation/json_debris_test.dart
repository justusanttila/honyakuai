import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/translation/domain/services/json_debris.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

void main() {
  group('JsonDebris.strip', () {
    test('drops a stray closing brace', () {
      expect(JsonDebris.strip('⟦2⟧ The end.}'), '⟦2⟧ The end.');
      expect(JsonDebris.strip('⟦2⟧ The end.\n}'), '⟦2⟧ The end.');
      expect(JsonDebris.strip('⟦2⟧ The end." }\n}'), '⟦2⟧ The end.');
      expect(JsonDebris.strip('⟦2⟧ The end."}],'), '⟦2⟧ The end.');
    });

    test('keeps quotes and brackets that close the text', () {
      expect(JsonDebris.strip('"Hello."}'), '"Hello."');
      expect(JsonDebris.strip('"Hello."\n"}'), '"Hello."');
      expect(JsonDebris.strip('[Skill acquired]}'), '[Skill acquired]');
      expect(JsonDebris.strip('"[Status]"}}'), '"[Status]"');
    });

    test('leaves text without a brace alone', () {
      expect(JsonDebris.strip('"Hello."'), '"Hello."');
      expect(JsonDebris.strip('[Skill acquired]'), '[Skill acquired]');
      expect(
        JsonDebris.strip('Braces {inside} are fine.'),
        'Braces {inside} are fine.',
      );
    });

    test('keeps a brace the Japanese ends with', () {
      expect(JsonDebris.strip('Code: {x}', source: 'コード：｛x｝'), 'Code: {x}');
    });
  });

  test('a finished batch has no brace at the end of its last paragraph', () {
    final prepared = PreparedBatch.fromPages(const [
      '<p>一。</p><p>二。</p>',
      '<p>「三。」</p>',
    ]);
    final output = TranslationEngine.finishBatch(
      prepared,
      batchIndex: 1,
      answer: {
        'pages': {'p0': '⟦1⟧ One.\n⟦2⟧ Two.}', 'p1': '⟦3⟧ "Three."\n}'},
        'glossary_entries': [],
      },
      relevantGlossary: const [],
    );
    expect(output.hasErrors, isFalse);
    expect(BatchDocument.contentLines(output.document.translatedPages[0]!), [
      'One.',
      'Two.',
    ]);
    expect(output.document.paragraphs.map((p) => p.translation), [
      'One.',
      'Two.',
      '"Three."',
    ]);
  });
}
