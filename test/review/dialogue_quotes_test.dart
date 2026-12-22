import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/dialogue_quotes.dart';

void main() {
  String restore(String before, String after, {String source = '「早く来い」'}) =>
      DialogueQuotes.restore(source: source, before: before, after: after);

  test('a rewritten line of dialogue gets its quotes back', () {
    expect(restore('"Come here."', 'Come quickly.'), '"Come quickly."');
    expect(restore('“Come here.”', 'Come quickly.'), '“Come quickly.”');
    expect(restore('"Come here."', '"Come quickly.'), '"Come quickly."');
    expect(restore('"Come here."', 'Come quickly."'), '"Come quickly."');
  });

  test('a line left in Japanese gets English quotes when translated', () {
    expect(restore('「早く来い」', 'Come quickly.'), '"Come quickly."');
  });

  test('nothing is added where it does not belong', () {
    expect(restore('"Come here."', '"Come quickly."'), '"Come quickly."');
    expect(restore('"Come here."', '“Come quickly.”'), '“Come quickly.”');
    // Speech with narration after it.
    expect(
      restore('"Come here."', '"Come quickly," he said.'),
      '"Come quickly," he said.',
    );
    expect(restore('"Yes," she said. "No."', 'She agreed.'), 'She agreed.');
    // Taking the quotes off was the whole edit.
    expect(restore('"Come here."', 'Come here.'), 'Come here.');
    // Narration that had quotes by mistake.
    expect(
      restore('"He came."', 'He came home.', source: '彼は来た。'),
      'He came home.',
    );
    expect(restore('He came.', 'He came home.'), 'He came home.');
  });
}
