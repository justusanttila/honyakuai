import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/word_diff.dart';

String show(List<DiffPart>? parts) => parts == null
    ? 'WHOLE'
    : parts
          .map(
            (p) => switch (p.op) {
              DiffOp.same => p.text,
              DiffOp.removed => '[-${p.text}-]',
              DiffOp.added => '{+${p.text}+}',
            },
          )
          .join();

void main() {
  test('one changed word', () {
    expect(
      show(
        wordDiff('She walked to the old shop.', 'She walked to the new shop.'),
      ),
      'She walked to the [-old-]{+new+} shop.',
    );
  });

  test('changed phrase reads as one run per gap', () {
    expect(
      show(
        wordDiff(
          'He said that he would come back tomorrow morning, then left.',
          'He said he might return tomorrow morning, then left.',
        ),
      ),
      'He said [-that -]he [-would come back-]{+might return+} tomorrow morning, then left.',
    );
  });

  test('added and removed words', () {
    expect(
      show(wordDiff('I like tea.', 'I really like tea.')),
      'I {+really +}like tea.',
    );
    expect(
      show(wordDiff('I really like tea.', 'I like tea.')),
      'I [-really -]like tea.',
    );
  });

  test('punctuation and contractions', () {
    expect(
      show(wordDiff('"Don\'t go," she said.', '"Don\'t go!" she said.')),
      '"Don\'t go[-,-]{+!+}" she said.',
    );
  });

  test('Japanese is compared by character', () {
    expect(
      show(wordDiff('田中さんは学校へ行った。', '田中さんは会社へ行った。')),
      '田中さんは[-学校-]{+会社+}へ行った。',
    );
  });

  test('mostly rewritten text is shown whole', () {
    expect(
      wordDiff(
        'The rain kept falling all night long.',
        'Nobody slept, because of the storm outside.',
      ),
      isNull,
    );
  });

  test('identical text has no changes', () {
    expect(show(wordDiff('Same.', 'Same.')), 'Same.');
  });

  test('keeps every character', () {
    const before = 'A  b, c-d — "e"\nf';
    const after = 'A  x, c-d — "e"\ng h';
    final parts = wordDiff(before, after, minKept: 0)!;
    String side(DiffOp skip) =>
        parts.where((p) => p.op != skip).map((p) => p.text).join();
    expect(side(DiffOp.added), before);
    expect(side(DiffOp.removed), after);
  });
}
