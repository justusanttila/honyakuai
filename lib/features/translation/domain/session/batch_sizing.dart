import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/language/language_profile.dart';
import '../services/markdown_converter.dart';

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
/// The source is measured as the model receives it: the page turned into
/// Markdown, without the tags, classes and ruby readings of the stored
/// HTML, and counted with tiktoken's cl100k encoding. That count times the
/// expected answer tokens per source token for the book's languages gives
/// the answer. Providers count with tokenizers of their own, so the number
/// is an estimate; what matters is that it is steady from book to book.
class BatchMeasure {
  BatchMeasure({
    required this.maxAnswerTokens,
    this.languages = LanguagePair.japaneseToEnglish,
  }) : answerPerSourceToken = _answerPerSourceToken(languages);

  /// The most answer tokens one batch may need.
  final int maxAnswerTokens;

  final LanguagePair languages;

  /// The same measure, made again from plain values in another isolate:
  /// [languages] is rebuilt from its codes there.
  BatchMeasure Function() get remake {
    final tokens = maxAnswerTokens;
    final source = languages.source.code;
    final target = languages.target.code;
    return () => BatchMeasure(
      maxAnswerTokens: tokens,
      languages: LanguagePair.of(source, target),
    );
  }

  /// Answer tokens per cl100k token of source Markdown. Japanese into
  /// English comes out near one half.
  final double answerPerSourceToken;

  /// What the paragraph marker before each line costs in the answer.
  static const markerTokens = 4;

  /// The answer tokens [html] is expected to take.
  int answerTokens(String html) {
    if (html.isEmpty) return 0;
    final markdown = MarkdownConverter.htmlToMarkdown(html);
    if (markdown.trim().isEmpty) return 0;
    final lines = markdown
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .length;
    final tokens = mpa.TokenService.countTokens(markdown).tokens;
    return (tokens * answerPerSourceToken + lines * markerTokens).round();
  }

  static double _answerPerSourceToken(LanguagePair languages) =>
      languages.lengthRatio *
      tokensPerCharacter(languages.target.script) /
      tokensPerCharacter(languages.source.script);

  /// cl100k tokens per character of running text in [script]: about 1.2
  /// for Japanese and Chinese, under a quarter for English.
  static double tokensPerCharacter(WritingScript script) => switch (script) {
    WritingScript.japanese || WritingScript.han || WritingScript.hangul => 1.2,
    WritingScript.latin => 0.23,
    _ => 0.6,
  };
}
