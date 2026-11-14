import 'context_pruning.dart';

/// Batch size and output limits, derived from the context length setting.
///
/// A request holds the system prompt, the batch, room for the model to
/// think and the translated answer, and in long-context mode earlier
/// batches too. So a small context gets small batches and less thinking
/// room, and a large one gets fewer, larger batches. The answer limit
/// follows each batch's own size, so books split under another setting
/// still get the room they need.
class BatchSizing {
  const BatchSizing._();

  /// Smallest and largest batch, in characters of source HTML.
  static const int minBatchChars = 3000;
  static const int maxBatchChars = 20000;

  /// The share of the context one batch's source may take. About a dozen
  /// batches' worth of context: the batch, its answer and thinking, and
  /// the earlier batches kept for consistency.
  static const double _batchShare = 0.08;

  /// Characters of source HTML per batch for [contextLength] tokens,
  /// rounded to 500.
  static int batchChars(int contextLength) {
    final raw = (contextLength * _batchShare / 500).round() * 500;
    return raw.clamp(minBatchChars, maxBatchChars);
  }

  /// Answer tokens for a batch of [sourceChars] characters. Japanese HTML
  /// becomes roughly 0.6 English tokens per character; 1.6 leaves plenty of
  /// headroom, and only what the model writes is billed.
  static int answerTokens(int sourceChars) =>
      (sourceChars * 1.6).round().clamp(4000, 32000);

  /// Room to think before answering. Newer models think by default and
  /// their thinking counts against the same output limit as the answer.
  static int thinkingTokens(int contextLength) =>
      (contextLength ~/ 8).clamp(4000, 16000);

  /// The output limit to ask for: answer plus thinking. The request then
  /// gets at most what the context leaves ([ContextPruner.outputRoom]).
  static int outputBudget({
    required int sourceChars,
    required int contextLength,
  }) => answerTokens(sourceChars) + thinkingTokens(contextLength);
}
