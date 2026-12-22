import '../../../../core/language/language_profile.dart';

/// Batch size and output limits.
///
/// A batch is as large as the Max batch size setting allows, counted in
/// the tokens of translation the model is expected to write for it (see
/// [BatchMeasure]). A small context can't hold a large batch next to the
/// earlier batches, the room to think and the answer, so there the size
/// is capped by the context length. A longer context keeps more earlier
/// batches rather than making batches larger: long answers are where
/// models start to leave paragraphs out.
class BatchSizing {
  const BatchSizing._();

  /// The Max batch size slider's stops, in answer tokens.
  static const List<int> batchTokenStops = [1000, 2000, 3000, 4000, 5000, 6000];

  static const int defaultBatchTokens = 3000;

  /// The share of the context one batch's answer may take. The source
  /// takes about twice as much again for Japanese, and the request also
  /// holds the rules, the room to think and earlier batches.
  static const double _answerShare = 0.10;

  /// Answer tokens per batch for the [setting] and [contextLength]: the
  /// setting, or less where the context is too small for it, in steps of
  /// 500 and never under the smallest stop.
  static int maxAnswerTokens(int setting, int contextLength) {
    final fits = (contextLength * _answerShare / 500).floor() * 500;
    final cap = fits < batchTokenStops.first ? batchTokenStops.first : fits;
    return setting < cap ? setting : cap;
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

/// How long the translation of a piece of a book is expected to be, in
/// tokens, and how much one batch may hold.
///
/// The length comes from the characters of the original and what the
/// book's languages take: Japanese comes out in English at about 0.6
/// tokens a character. Providers count with tokenizers of their own, so
/// the number is an estimate; what matters is that it is steady from book
/// to book, and known at once for a novel of a thousand chapters.
class BatchMeasure {
  const BatchMeasure({
    required this.maxAnswerTokens,
    this.languages = LanguagePair.japaneseToEnglish,
  });

  /// The most answer tokens one batch may need.
  final int maxAnswerTokens;

  final LanguagePair languages;

  /// Answer tokens per character of the original.
  double get tokensPerSourceCharacter =>
      languages.lengthRatio * tokensPerCharacter(languages.target.script);

  /// What the paragraph marker before each paragraph costs in the answer.
  static const markerTokens = 6;

  /// The answer tokens [paragraphs] paragraphs of [characters] characters
  /// in all are expected to take.
  int answerTokens({required int characters, required int paragraphs}) =>
      (characters * tokensPerSourceCharacter + paragraphs * markerTokens)
          .round();

  /// Tokens per character of running text in [script] as common tokenizers
  /// count: about 1.2 for Japanese and Chinese, under a quarter for English.
  static double tokensPerCharacter(WritingScript script) => switch (script) {
    WritingScript.japanese || WritingScript.han || WritingScript.hangul => 1.2,
    WritingScript.latin => 0.23,
    _ => 0.6,
  };
}
