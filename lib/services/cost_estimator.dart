// Approximate token counts for different models
// Based on Claude's token counting (roughly 4 chars per token)
class CostEstimator {
  // Default token prices ($ per 1M tokens)
  static const double defaultInputTokenPrice = 0.2;   // $ per 1M input tokens
  static const double defaultOutputTokenPrice = 0.5;  // $ per 1M output tokens

  static const Map<String, double> pricesPerMTok = {
    // Claude Sonnet (price per 1M tokens)
    'claude-3-5-sonnet-20241022': 3.0 / 1000, // input
    'claude-3-opus-20250219': 15.0 / 1000,
    'claude-3-haiku-20250307': 0.8 / 1000,
    // GPT models
    'gpt-4-turbo': 10.0 / 1000,
    'gpt-4': 30.0 / 1000,
    'gpt-3.5-turbo': 1.5 / 1000,
    // Local models (no cost)
    'koboldcpp': 0.0,
    'openai': 0.0, // assuming local or something, but actually OpenAI has cost
  };

  static const double avgCharsPerToken = 4.0;

  /// Estimate tokens needed for a chapter (rough approximation)
  static int estimateChapterTokens(String htmlContent) {
    // Each chapter typically: system prompt + glossary context + HTML content
    final contentTokens = (htmlContent.length / avgCharsPerToken).ceil();
    const systemPromptTokens = 1500; // system message + glossary instructions
    const responseTokens = 2000; // estimated output tokens
    return systemPromptTokens + contentTokens + responseTokens;
  }

  /// Calculate estimated cost for translating chapters
  static (double cost, int tokens) estimateCost({
    required String model,
    required int totalChars,
    required int chapterCount,
    double? inputTokenPricePerMillion,
    double? outputTokenPricePerMillion,
  }) {
    final inputPrice = inputTokenPricePerMillion ?? defaultInputTokenPrice;
    final outputPrice = outputTokenPricePerMillion ?? defaultOutputTokenPrice;
    
    final avgChapterChars = totalChars ~/ (chapterCount > 0 ? chapterCount : 1);
    final tokensPerChapter = estimateChapterTokens('x' * avgChapterChars);
    
    // Rough split: input ~60% of tokens, output ~40%
    final totalTokens = tokensPerChapter * chapterCount;
    final inputTokens = (totalTokens * 0.6).toInt();
    final outputTokens = (totalTokens * 0.4).toInt();
    
    // Calculate cost: input_cost + output_cost (prices are already per 1M tokens)
    final inputCost = (inputTokens / 1000000.0) * inputPrice;
    final outputCost = (outputTokens / 1000000.0) * outputPrice;
    final cost = inputCost + outputCost;
    
    return (cost, totalTokens);
  }

  /// Format cost for display
  static String formatCost(double cost) {
    if (cost < 0.01) {
      return '\$${(cost * 1000).toStringAsFixed(2)}m'; // millicents
    }
    return '\$${cost.toStringAsFixed(4)}';
  }
}
