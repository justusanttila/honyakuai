import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';

void main() {
  test(
    'a batch gets the Max batch size, capped where the context is small',
    () {
      expect(BatchSizing.maxAnswerTokens(3000, 128000), 3000);
      expect(BatchSizing.maxAnswerTokens(6000, 1000000), 6000);
      expect(BatchSizing.maxAnswerTokens(6000, 64000), 6000);
      expect(BatchSizing.maxAnswerTokens(6000, 48000), 4500);
      expect(BatchSizing.maxAnswerTokens(6000, 32000), 3000);
      expect(BatchSizing.maxAnswerTokens(3000, 16000), 1500);
      // Never under the smallest stop.
      expect(BatchSizing.maxAnswerTokens(3000, 8000), 1000);
      expect(BatchSizing.maxAnswerTokens(1000, 1000000), 1000);
    },
  );

  test('thinking room grows with the context, answer with the batch', () {
    expect(BatchSizing.thinkingTokens(16000), 4000);
    expect(BatchSizing.thinkingTokens(128000), 16000);
    expect(BatchSizing.answerTokens(1000), 4000);
    expect(BatchSizing.answerTokens(10000), 16000);
    expect(BatchSizing.answerTokens(50000), 32000);
    // A big batch from an earlier setting still gets its answer room.
    expect(
      BatchSizing.outputBudget(sourceChars: 20000, contextLength: 16000),
      32000 + 4000,
    );
  });

  test('the largest batch, its answer and thinking fit the context', () {
    for (final context in [16000, 32000, 64000, 128000, 400000, 1000000]) {
      final answer = BatchSizing.maxAnswerTokens(6000, context);
      // Japanese source takes about twice the tokens of its English.
      final request = answer * 2 + answer + BatchSizing.thinkingTokens(context);
      expect(request, lessThan(context * 0.75), reason: '$context');
    }
  });

  group('BatchMeasure', () {
    const japanese =
        '「お前、本当にそれでいいのか？」\n'
        '彼は静かに尋ねた。窓の外では雨が降り続いていて、街の灯りがぼんやりと滲んでいた。\n'
        '私は答えられなかった。あの日、師匠が残した言葉が、今も胸の奥で燻っている。';

    String html(String text) =>
        [for (final line in text.split('\n')) '<p>$line</p>'].join('\n');

    test('Japanese into English comes to about half its tokens', () {
      final measure = BatchMeasure(maxAnswerTokens: 3000);
      expect(measure.answerPerSourceToken, closeTo(0.48, 0.05));
      // An English translation of these lines is about 70 tokens, with
      // the three paragraph markers.
      expect(measure.answerTokens(html(japanese)), inInclusiveRange(60, 110));
    });

    test('the markup of the stored HTML does not count', () {
      final measure = BatchMeasure(maxAnswerTokens: 3000);
      expect(
        measure.answerTokens(
          '<div class="main"><p class="indent"><span class="c1">'
          '<ruby>彼<rt>かれ</rt></ruby>は静かに尋ねた。</span></p></div>',
        ),
        measure.answerTokens('<p>彼は静かに尋ねた。</p>'),
      );
      expect(measure.answerTokens('<p><br/></p><p></p>'), 0);
      expect(measure.answerTokens('<p>{{IMG:0}}</p>'), greaterThan(0));
    });

    test('a translation into Japanese is longer in tokens than its source', () {
      final measure = BatchMeasure(
        maxAnswerTokens: 3000,
        languages: LanguagePair.of('en', 'ja'),
      );
      expect(measure.answerPerSourceToken, greaterThan(1.5));
    });
  });
}
