import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';

void main() {
  test('batch size follows the context length within bounds', () {
    expect(BatchSizing.batchChars(16000), BatchSizing.minBatchChars);
    expect(BatchSizing.batchChars(128000), 10000);
    expect(BatchSizing.batchChars(200000), 16000);
    expect(BatchSizing.batchChars(1000000), BatchSizing.maxBatchChars);
  });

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

  test('a batch, its answer and thinking fit the context', () {
    for (final context in [16000, 32000, 64000, 128000, 400000, 1000000]) {
      final chars = BatchSizing.batchChars(context);
      // Japanese source is at most about one token per character.
      final request = chars +
          BatchSizing.answerTokens(chars) +
          BatchSizing.thinkingTokens(context);
      expect(request, lessThan(context), reason: '$context');
    }
  });
}
