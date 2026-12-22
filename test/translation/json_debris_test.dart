import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/services/json_debris.dart';

import '../helpers/requests.dart';

void main() {
  leakTests();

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

  test('an answer drops a leaked glossary and keeps its entries', () {
    final output = answered(
      requestOf([
        ['綾香。'],
      ]),
      [
        {
          'pages': {
            'p0':
                '⟦1⟧ Ayaka.", "glossary_entries": [{"term": "綾香", '
                '"preferred_en": "Ayaka", "notes": "girl"}]}',
          },
        },
      ],
    );
    expect(output.translated.single.translation, 'Ayaka.');
    expect(output.glossaryEntries.single.preferredEnglish, 'Ayaka');
  });

  test('a paragraph the model wrote twice is kept once', () {
    final output = answered(
      requestOf([
        ['一。', '二。'],
      ]),
      [
        {
          'pages': {'p0': '⟦1⟧ One.\n⟦2⟧ Two.\n⟦1⟧ One.\n⟦2⟧ Two.'},
        },
      ],
    );
    expect(output.translated.map((p) => p.translation), ['One.', 'Two.']);
  });

  test('no page ends in the brace of the JSON around it', () {
    final output = answered(
      requestOf([
        ['一。', '二。'],
        ['「三。」'],
      ]),
      [
        {
          'pages': {'p0': '⟦1⟧ One.\n⟦2⟧ Two.}', 'p1': '⟦3⟧ "Three."\n}'},
          'glossary_entries': [],
        },
      ],
    );
    expect(output.issues, isEmpty);
    expect(output.translated.map((p) => p.translation), [
      'One.',
      'Two.',
      '"Three."',
    ]);
  });
}

void leakTests() {
  group('JsonDebris.repairAnswer', () {
    Map<String, dynamic> pagesOf(Map<String, dynamic> a) =>
        Map<String, dynamic>.from(a['pages'] as Map);

    test('cuts an empty glossary that leaked into the last page', () {
      final fixed = JsonDebris.repairAnswer({
        'pages': {'p0': '⟦1⟧ One.\n⟦2⟧ Two.", "glossary_entries": []}'},
      });
      expect(pagesOf(fixed)['p0'], '⟦1⟧ One.\n⟦2⟧ Two.');
      expect(fixed['glossary_entries'], isEmpty);
    });

    test('cuts a glossary after a brace in any order', () {
      for (final page in [
        '⟦1⟧ One.}, "glossary_entries": []}',
        '⟦1⟧ One.}\n"glossary_entries": []',
        '⟦1⟧ One.\n}\n\nglossary_entries: []',
        '⟦1⟧ One."}\n, "glossary_entries":[]}',
      ]) {
        expect(
          pagesOf(
            JsonDebris.repairAnswer({
              'pages': {'p0': page},
            }),
          )['p0'],
          '⟦1⟧ One.',
          reason: page,
        );
      }
    });

    test('keeps glossary entries that leaked', () {
      final fixed = JsonDebris.repairAnswer({
        'pages': {
          'p0':
              '⟦1⟧ "Hi."\n"}, "glossary_entries": [{"term": "綾香", '
              '"preferred_en": "Ayaka", "notes": null}]}',
        },
        'glossary_entries': [],
      });
      expect(pagesOf(fixed)['p0'], '⟦1⟧ "Hi."');
      expect(
        (fixed['glossary_entries'] as List).single['preferred_en'],
        'Ayaka',
      );
    });

    test('takes back a page that leaked into the one before', () {
      final fixed = JsonDebris.repairAnswer({
        'pages': {'p0': '⟦1⟧ One.", "p1": "⟦2⟧ Two.", "glossary_entries": []}'},
      });
      expect(pagesOf(fixed), {'p0': '⟦1⟧ One.', 'p1': '⟦2⟧ Two.'});
    });

    test('reads Gemma string tokens and escaped quotes', () {
      expect(
        pagesOf(
          JsonDebris.repairAnswer({
            'pages': {'p0': '⟦1⟧ One.<|"|>},glossary_entries:[]}<tool_call|>'},
          }),
        )['p0'],
        '⟦1⟧ One.',
      );
      expect(
        pagesOf(
          JsonDebris.repairAnswer({
            'pages': {'p0': r'⟦1⟧ One.\", \"glossary_entries\": []}'},
          }),
        )['p0'],
        '⟦1⟧ One.',
      );
    });

    test('cuts a second tool call that leaked into a page', () {
      final fixed = JsonDebris.repairAnswer({
        'pages': {
          'p0':
              '⟦1⟧ "Hmm."\n⟦2⟧ I decided to look at the crane games." } }'
              '<tool_call|><|tool_call>call:submit_translation'
              '{glossary_entries:[],pages:{p0:<|"|>⟦1⟧ "Hmm."\n⟦2⟧ I decided',
        },
        'glossary_entries': [],
      });
      final page = pagesOf(fixed)['p0'] as String;
      expect(
        JsonDebris.strip(page),
        '⟦1⟧ "Hmm."\n⟦2⟧ I decided to look at the crane games.',
      );
    });

    test('leaves prose alone', () {
      const text = '⟦1⟧ "Wait," she said, "p2: is that a page?"';
      expect(
        pagesOf(
          JsonDebris.repairAnswer({
            'pages': {'p0': text},
          }),
        )['p0'],
        text,
      );
    });
  });
}
