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
    final room = limit - headTokens - incoming;
    final target = (limit * keepRatio).floor() - headTokens - incoming;
    // In a small context the new text and its answer take most of the
    // target, or all of it: the newest groups still get half of what is
    // left, or every request would start from nothing.
    final budget = target > room ~/ 2 ? target : room ~/ 2;

    // Walk back from the newest group, keeping groups while they fit.
    var kept = starts.length;
    var keptTokens = 0;
    for (var g = starts.length - 1; g >= 0; g--) {
      final end = g + 1 < starts.length ? starts[g + 1] : messages.length;
      final size = tokensOf(messages.getRange(starts[g], end));
      if (keptTokens + size > budget) break;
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

  /// What stands in for a tool result left out by [shedResults].
  static const shedNote =
      '[Left out to make room in the conversation. Read it again if you '
      'need it.]';

  /// Leaves the long tool results out of [messages], oldest first, until
  /// what is left and [incoming] fit [keepRatio] of [limit]; [messages]
  /// itself when they fit the limit as they are. In a chat about a book
  /// nearly all of the context is text the model read, which it can read
  /// again; what was said takes little and can't be had back, so this goes
  /// before dropping any turn. Results from the index [keepFrom] on stay.
  static List<mpa.ChatMessage> shedResults({
    required List<mpa.ChatMessage> messages,
    required int limit,
    required int incoming,
    int? keepFrom,
  }) {
    var tokens = estimate(messages) + incoming;
    if (tokens <= limit) return messages;
    final target = (limit * keepRatio).floor();
    final note = estimateText(shedNote);
    return [
      for (final (i, m) in messages.indexed)
        if (tokens > target &&
            i < (keepFrom ?? messages.length) &&
            _isLongResult(m))
          () {
            tokens -= estimateText(m.content) - note;
            return _resultWith(m, shedNote);
          }()
        else
          m,
    ];
  }

  /// How the result of a change the user turned down starts. Their reason
  /// follows, which the model can't read again anywhere, so it always stays.
  static const rejected = 'The user rejected this change';

  static bool _isLongResult(mpa.ChatMessage m) =>
      m.toolCallId != null &&
      !m.content.startsWith(rejected) &&
      estimateText(m.content) > 4 * estimateText(shedNote);

  static mpa.ChatMessage _resultWith(mpa.ChatMessage m, String content) =>
      mpa.ChatMessage.toolResult(
        toolCallId: m.toolCallId!,
        content: content,
        isError: m.toolResultIsError,
      );

  /// What stands in for a result that did not fit beside the others the
  /// model asked for at the same time.
  static const crowdedNote =
      '[Left out: this did not fit together with the other results you asked '
      'for at the same time. Ask for it again on its own.]';

  /// [shedResults] for the next step of an answer that is under way. The
  /// results of the step just taken stay, as the model has not seen them
  /// yet. Only when they don't fit even alone does it get the first ones
  /// and is told to ask for the rest again; one always stays, or it could
  /// never read anything.
  static List<mpa.ChatMessage> shedBetweenSteps({
    required List<mpa.ChatMessage> messages,
    required int limit,
    required int incoming,
  }) {
    final newest = messages.lastIndexWhere((m) => m.role == 'assistant') + 1;
    final shed = shedResults(
      messages: messages,
      limit: limit,
      incoming: incoming,
      keepFrom: newest,
    );
    if (identical(shed, messages)) return messages;
    var tokens = estimate(shed) + incoming;
    final first = shed.indexWhere(_isLongResult, newest);
    for (var i = shed.length - 1; i > first && tokens > limit; i--) {
      if (!_isLongResult(shed[i])) continue;
      tokens -= estimateText(shed[i].content) - estimateText(crowdedNote);
      shed[i] = _resultWith(shed[i], crowdedNote);
    }
    return shed;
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
