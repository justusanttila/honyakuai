import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/json_quotes.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

import '../helpers/requests.dart';

void main() {
  test('quotation marks the model did not escape stay in the text', () {
    expect(
      JsonQuotes.decode(
        '{"pages": {"p0": "⟦1⟧ He said "Come here, now", and left.\n'
        '⟦2⟧ "One": two.", "p1": ""Yes.""}, "glossary_entries": '
        '[{"term": "凛", "aliases": ["a "b" c", "d"], "priority": 5}]}',
      ),
      {
        'pages': {
          'p0': '⟦1⟧ He said "Come here, now", and left.\n⟦2⟧ "One": two.',
          'p1': '"Yes."',
        },
        'glossary_entries': [
          {
            'term': '凛',
            'aliases': ['a "b" c', 'd'],
            'priority': 5,
          },
        ],
      },
    );
    const right = r'{"a": "x \"y\" z\n", "b": [1, "c"], "d": {}}';
    expect(JsonQuotes.escape(right), right);
    expect(JsonQuotes.decode('no JSON'), isNull);
  });

  final request = requestOf([
    ['老人は「ここへ来い、今すぐ」と言って部屋を出ていった。', '次。'],
  ]);

  test('a paragraph with such marks is saved whole', () {
    final answer = TranslationEngine.decodeAnswer(
      '{"pages":{"p0":"⟦1⟧ The old man said "Come here, now", and left the '
      r'room.\n⟦2⟧ Next."}}',
    )!;
    expect(answered(request, [answer]).translated.map((p) => p.translation), [
      'The old man said "Come here, now", and left the room.',
      'Next.',
    ]);
  });

  test('a paragraph a decoder cut at such a mark is asked for again', () {
    final cut = {
      'pages': {
        'p0': '⟦1⟧ The old man said to everybody in the room ',
        'Come': 'here',
        'and': 'left.\n⟦2⟧ Next.',
      },
    };
    expect(
      answered(request, [
        cut,
        {
          'pages': {'p0': '⟦1⟧ "Come here," he said, and left.\n⟦2⟧ Next.'},
        },
      ]).translated.map((p) => p.translation),
      ['"Come here," he said, and left.', 'Next.'],
    );
  });
}
