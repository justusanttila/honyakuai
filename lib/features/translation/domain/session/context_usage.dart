import 'dart:convert';

import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:tiktoken/tiktoken.dart';

import 'context_pruning.dart';

/// Tokens a finished model turn wrote: the provider's count, or the
/// answer (text, visible thinking and tool calls) counted with tiktoken
/// when the provider reported none. Tiktoken is OpenAI's tokenizer, so for
/// other models this is an approximation, but a close one for one reply.
int turnOutputTokens(mpa.ToolTurn turn) =>
    turn.outputTokens ?? countReplyTokens(turn);

/// A finished model turn's prompt plus answer, for the context meter and
/// pruning. Null when the provider did not report the prompt; when it
/// reported the prompt but not the answer, the answer is counted
/// ([turnOutputTokens]) rather than left out.
int? turnContextTokens(mpa.ToolTurn turn) {
  final prompt = turn.promptTokens;
  if (prompt == null) return null;
  return prompt + turnOutputTokens(turn);
}

/// [turn]'s answer counted with tiktoken (cl100k_base).
int countReplyTokens(mpa.ToolTurn turn) {
  var tokens = _count(turn.text) + _count(turn.thinking);
  for (final call in turn.toolCalls) {
    tokens += _count(call.name) + _count(jsonEncode(call.arguments));
  }
  return tokens;
}

/// What [turn] wrote as its answer, without its thinking: the text and
/// tool calls counted with tiktoken, and never more than the provider
/// says the turn wrote in all. What the provider counted beyond this was
/// thinking, shown or hidden.
int countWrittenTokens(mpa.ToolTurn turn) {
  var tokens = _count(turn.text);
  for (final call in turn.toolCalls) {
    tokens += _count(call.name) + _count(jsonEncode(call.arguments));
  }
  final reported = turn.outputTokens;
  return reported != null && reported < tokens ? reported : tokens;
}

/// [text] counted with tiktoken (cl100k_base).
int countTextTokens(String text) => _count(text);

Tiktoken? _encoder;

Tiktoken _cl100k() {
  try {
    return getEncoding('cl100k_base');
  } catch (_) {
    return getEncoding('cl100kBase');
  }
}

int _count(String text) {
  if (text.isEmpty) return 0;
  final encoder = _encoder ??= _cl100k();
  return encoder.encodeOrdinary(text).length;
}

/// How full one model conversation is, for the context meter.
class ContextUsage {
  const ContextUsage({
    required this.used,
    required this.limit,
    this.reported = false,
    this.cacheRead = 0,
    this.remembered = 0,
    this.dropped = 0,
    this.firstRemembered,
    this.lastRemembered,
  });

  /// Tokens the conversation takes: the last request's prompt and answer.
  final int used;

  /// The context length set in Settings.
  final int limit;

  /// Whether [used] is the provider's own count; false when it is an
  /// estimate from the characters.
  final bool reported;

  /// Tokens the last request read from the provider's prompt cache.
  final int cacheRead;

  /// Batches (translation) or turns (chats) the model still sees.
  final int remembered;

  /// Batches or turns already dropped to stay inside [limit].
  final int dropped;

  /// The first and last batch the translation conversation still holds.
  final int? firstRemembered;
  final int? lastRemembered;

  /// [used] as a share of [limit], 0 to 1.
  double get share => limit <= 0 ? 0 : (used / limit).clamp(0.0, 1.0);

  /// Where the conversation is cut back to when it next runs out of room.
  int get keptAfterPruning => (limit * ContextPruner.keepRatio).round();

  /// The share of the last prompt served from the cache, 0 to 1.
  double get cachedShare {
    final prompt = used;
    return prompt <= 0 ? 0 : (cacheRead / prompt).clamp(0.0, 1.0);
  }

  /// Reads a translation session's stored state. Null when there is no
  /// conversation yet, or it belongs to another model (the next batch
  /// starts a new one).
  static ContextUsage? fromTranslationState(
    String? stateJson, {
    required int limit,
    String? model,
    String? provider,
  }) {
    final state = _decode(stateJson);
    if (state == null) return null;
    if (model != null && state['model'] != model) return null;
    if (provider != null && state['provider'] != provider) return null;
    final used = (state['contextTokens'] as num?)?.toInt() ?? 0;
    if (used <= 0) return null;
    final batches = [
      for (final b in state['batches'] as List? ?? const [])
        if (b is num) b.toInt(),
    ];
    return ContextUsage(
      used: used,
      limit: limit,
      reported: state['contextReported'] == true,
      cacheRead: (state['lastCacheRead'] as num?)?.toInt() ?? 0,
      remembered: batches.length,
      dropped: (state['droppedBatches'] as num?)?.toInt() ?? 0,
      firstRemembered: batches.isEmpty ? null : batches.first,
      lastRemembered: batches.isEmpty ? null : batches.last,
    );
  }

  /// Reads a chat's stored state (see [chatState]). Null when the chat is
  /// empty.
  ///
  /// Chats saved before the meter kept a count are estimated from
  /// [messageChars], the length of their stored messages (JSON).
  static ContextUsage? fromChatState(
    String? stateJson, {
    required int limit,
    int messageChars = 0,
  }) {
    final state = _decode(stateJson) ?? const <String, dynamic>{};
    final used = (state['contextTokens'] as num?)?.toInt() ?? 0;
    if (used <= 0) {
      // JSON framing and English take about three characters a token.
      final estimate = (messageChars / 3).round();
      if (estimate < 50) return null;
      return ContextUsage(used: estimate, limit: limit);
    }
    return ContextUsage(
      used: used,
      limit: limit,
      reported: state['contextReported'] == true,
      cacheRead: (state['lastCacheRead'] as num?)?.toInt() ?? 0,
      remembered: (state['turns'] as num?)?.toInt() ?? 0,
      dropped: (state['droppedTurns'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<String, dynamic>? _decode(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      final decoded = jsonDecode(json);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } on FormatException {
      return null;
    }
  }
}

/// Keeps a chat's size as it goes: the provider's count after each model
/// turn, or an estimate when the provider reports none.
class ChatContextMeter {
  int? _reported;
  int _cacheRead = 0;

  /// Turns dropped to stay inside the context length so far.
  int droppedTurns = 0;

  /// Takes a finished model turn's usage: [contextTokens] is its prompt
  /// plus answer, null when the provider did not say.
  void record(int? contextTokens, {int? cacheRead}) {
    if (contextTokens == null || contextTokens <= 0) return;
    _reported = contextTokens;
    _cacheRead = cacheRead ?? 0;
  }

  /// The conversation changed in a way the last count no longer covers
  /// (pruned, cleared, restored without a count).
  void invalidate() {
    _reported = null;
    _cacheRead = 0;
  }

  void reset() {
    invalidate();
    droppedTurns = 0;
  }

  /// The conversation was shortened in place by about [tokens], so the
  /// last count goes down by as much instead of being thrown away.
  void shrink(int tokens) {
    final reported = _reported;
    if (reported == null || tokens <= 0) return;
    _reported = reported - tokens > 0 ? reported - tokens : null;
  }

  /// Tokens the conversation takes now: the provider's last count, or
  /// [estimate] of the messages when there is none.
  int used(int Function() estimate) => _reported ?? estimate();

  bool get reported => _reported != null;

  /// Tokens the last counted turn read from the prompt cache.
  int get cacheRead => _cacheRead;

  /// What a chat stores so [ContextUsage.fromChatState] can show it.
  Map<String, dynamic> chatState({required int used, required int turns}) => {
    'contextTokens': used,
    'contextReported': reported,
    if (_cacheRead > 0) 'lastCacheRead': _cacheRead,
    'turns': turns,
    if (droppedTurns > 0) 'droppedTurns': droppedTurns,
  };

  /// Picks up what [chatState] stored.
  void restore(Map<String, dynamic> state) {
    final used = (state['contextTokens'] as num?)?.toInt();
    if (state['contextReported'] == true && used != null && used > 0) {
      _reported = used;
      _cacheRead = (state['lastCacheRead'] as num?)?.toInt() ?? 0;
    }
    droppedTurns = (state['droppedTurns'] as num?)?.toInt() ?? 0;
  }
}

/// 45200 as "45k", 1200 as "1.2k", 1000000 as "1M".
String formatTokens(int n) {
  if (n >= 1000000) {
    final m = n / 1000000;
    return '${m == m.roundToDouble() ? m.round() : m.toStringAsFixed(1)}M';
  }
  if (n >= 10000) return '${(n / 1000).round()}k';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
  return '$n';
}
