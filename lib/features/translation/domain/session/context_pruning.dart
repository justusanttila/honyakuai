import 'dart:convert';

import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

/// The context lengths the Settings slider offers, in tokens.
const List<int> contextLengthStops = [
  16000,
  24000,
  32000,
  48000,
  64000,
  96000,
  128000,
  160000,
  200000,
  256000,
  400000,
  600000,
  1000000,
];

const int defaultContextLength = 128000;

/// The offered context length nearest to [value].
int nearestContextLength(int value) => contextLengthStops.reduce(
  (a, b) => (a - value).abs() <= (b - value).abs() ? a : b,
);

/// The result of fitting a conversation into the context length.
class PrunedContext {
  const PrunedContext({
    required this.messages,
    required this.droppedGroups,
    required this.tokens,
  });

  final List<mpa.ChatMessage> messages;

  /// How many of the oldest groups were left out.
  final int droppedGroups;

  /// Estimated tokens of [messages].
  final int tokens;

  bool get pruned => droppedGroups > 0;
}

/// Keeps a growing conversation inside the model's context length.
///
/// A conversation is its head (the system message, always kept) followed by
/// groups: one batch with its answer, or one chat turn with its tool calls.
/// Groups are only ever dropped whole and oldest first, so a tool call never
/// loses its result.
///
/// Dropping one group per request would change the start of the prompt
/// every time and the provider's prompt cache would never hit. So nothing is
/// dropped until the conversation would pass the limit, and then enough is
/// dropped to bring it down to [keepRatio] of the limit. The requests that
/// follow each repeat the one before plus one more group, and are served
/// from the cache again until the limit comes round the next time.
class ContextPruner {
  /// Rough characters per token for text other than Japanese/Chinese.
  /// English runs nearer four; erring low keeps the estimate on the safe
  /// side.
  static const charsPerToken = 2.5;

  /// Japanese takes about one token per character (kana and kanji alike)
  /// on the common tokenizers, so it is counted on its own: at the
  /// [charsPerToken] rate a Japanese batch would look less than half its
  /// real size.
  static const cjkTokensPerChar = 1.0;

  static const keepRatio = 0.6;

  static int estimateText(String text) => _tokens(text).ceil();

  static int estimate(Iterable<mpa.ChatMessage> messages) {
    var tokens = 0.0;
    for (final m in messages) {
      tokens += _tokens(m.content);
      for (final call in m.toolCalls) {
        tokens += _tokens(call.name) + _tokens(jsonEncode(call.arguments));
      }
    }
    return tokens.ceil();
  }

  static double _tokens(String text) {
    var cjk = 0;
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      // Kana, CJK punctuation, kanji, Hangul syllables and full-width
      // forms.
      if ((c >= 0x3000 && c <= 0x30FF) ||
          (c >= 0x3400 && c <= 0x9FFF) ||
          (c >= 0xAC00 && c <= 0xD7A3) ||
          (c >= 0xF900 && c <= 0xFAFF) ||
          (c >= 0xFF00 && c <= 0xFFEF)) {
        cjk++;
      }
    }
    return cjk * cjkTokensPerChar + (text.length - cjk) / charsPerToken;
  }

  /// Fits [messages] plus [incoming] tokens (the next request's new text
  /// and the room kept for its answer) into [limit].
  ///
  /// [groupStarts] are the indexes in [messages] where each group begins,
  /// ascending; everything before the first one is the head. [knownTokens],
  /// when the provider reported the size of [messages], corrects the
  /// character estimate.
  static PrunedContext fit({
    required List<mpa.ChatMessage> messages,
    required List<int> groupStarts,
    required int limit,
    required int incoming,
    int? knownTokens,
  }) {
    final estimated = estimate(messages);
    final scale = knownTokens != null && knownTokens > 0 && estimated > 0
        ? (knownTokens / estimated).clamp(0.4, 3.0)
        : 1.0;
    int tokensOf(Iterable<mpa.ChatMessage> part) =>
        (estimate(part) * scale).ceil();

    final total = (estimated * scale).ceil();
    final starts = [
      for (final s in groupStarts)
        if (s > 0 && s < messages.length) s,
    ]..sort();
    if (total + incoming <= limit || starts.isEmpty) {
      return PrunedContext(messages: messages, droppedGroups: 0, tokens: total);
    }

    final head = messages.sublist(0, starts.first);
    final headTokens = tokensOf(head);
    final target = (limit * keepRatio).floor();

    // Walk back from the newest group, keeping groups while they fit.
    var kept = starts.length;
    var keptTokens = 0;
    for (var g = starts.length - 1; g >= 0; g--) {
      final end = g + 1 < starts.length ? starts[g + 1] : messages.length;
      final size = tokensOf(messages.getRange(starts[g], end));
      if (headTokens + keptTokens + size + incoming > target) break;
      keptTokens += size;
      kept = g;
    }
    final from = kept < starts.length ? starts[kept] : messages.length;
    return PrunedContext(
      messages: [...head, ...messages.sublist(from)],
      droppedGroups: kept,
      tokens: headTokens + keptTokens,
    );
  }

  /// How many tokens the answer may take: [wanted], or less when the
  /// prompt leaves less room than that in [limit].
  static int outputRoom({
    required int limit,
    required int promptTokens,
    required int wanted,
    int floor = 1024,
  }) {
    final room = limit - promptTokens;
    if (room >= wanted) return wanted;
    return room < floor ? floor : room;
  }

  /// The room to keep for an answer before the prompt is known: [wanted],
  /// but never more than a third of a small context.
  static int outputReserve(int limit, int wanted) {
    final third = limit ~/ 3;
    return third < wanted ? third : wanted;
  }
}
