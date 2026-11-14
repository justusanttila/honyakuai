import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';

void main() {
  group('StyledText.parse', () {
    test('reads bold, italics, emphasis and superscript', () {
      final text = StyledText.parse('A **bold** and *quiet* ==dot== x^2^ end');
      expect(text.plain, 'A bold and quiet dot x2 end');
      expect(text.runs.firstWhere((r) => r.text == 'bold').bold, isTrue);
      expect(text.runs.firstWhere((r) => r.text == 'quiet').italic, isTrue);
      expect(text.runs.firstWhere((r) => r.text == 'dot').emphasis, isTrue);
      expect(text.runs.firstWhere((r) => r.text == '2').superscript, isTrue);
    });

    test('keeps lone markers and scene breaks as written', () {
      expect(StyledText.parse('* * *').plain, '* * *');
      expect(StyledText.parse('5 * 3 = 15').plain, '5 * 3 = 15');
      expect(StyledText.parse('a ** b').plain, 'a ** b');
    });

    test('shows links as their text', () {
      expect(
        StyledText.parse('See [here](http://x.y) now').plain,
        'See here now',
      );
    });
  });

  test('slice keeps the looks of each run', () {
    final text = StyledText.parse('one **two three** four');
    final part = text.slice(2, 12);
    expect(part.plain, 'e two thre');
    expect(part.runs.map((r) => r.bold), [false, true]);
    expect(text.slice(0, text.length), same(text));
  });
}
