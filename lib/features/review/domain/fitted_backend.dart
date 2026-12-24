import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../translation/domain/session/context_pruning.dart';
import '../../translation/domain/session/context_usage.dart';

/// Sends the steps of one answer to [inner], each cut to the context length
/// first: an answer that reads chapter after chapter lets go of the ones it
/// read first, instead of growing until the provider refuses it.
///
/// The conversation is shortened in place, in the list the tool run goes on
/// with. What was left out so stays left out in the steps that follow, whose
/// prompts then start alike and are served from the provider's cache.
class FittedBackend
    implements
        mpa.AiService,
        mpa.ToolCapabilitiesProvider,
        mpa.StreamingToolTurns {
  FittedBackend(this.inner, {required this.limit, required this.onShed});

  final mpa.AiService inner;

  /// The context length set in Settings, in tokens.
  final int limit;

  /// Hears about how many tokens were just left out.
  final void Function(int tokens) onShed;

  /// Tokens left spare for the framing of messages.
  static const _framing = 500;

  /// How much bigger the last step was than its estimate, by the provider's
  /// count: thinking that is sent back is not in the estimate, and
  /// tokenizers differ. Never below 1, as a conversation that was English
  /// so far says little about the Japanese it reads next.
  double _scale = 1;

  /// Tool definitions are English and JSON, nearer four characters a token
  /// than the safe rate the conversation is counted at.
  static int _toolTokens(List<mpa.ToolDefinition> tools) =>
      jsonEncode([for (final tool in tools) tool.toJson()]).length ~/ 4;

  Future<mpa.ToolTurn> _fitted(
    mpa.AIContextResult context,
    List<mpa.ToolDefinition> tools,
    int maxTokens,
    Future<mpa.ToolTurn> Function() send,
  ) async {
    final messages = (context as mpa.MessagesContext).messages;
    final overhead = _toolTokens(tools) + _framing;
    final before = ContextPruner.estimate(messages);
    final shed = ContextPruner.shedBetweenSteps(
      messages: messages,
      limit: (limit / _scale).floor(),
      incoming: overhead + (maxTokens / _scale).ceil(),
    );
    var sent = before;
    if (!identical(shed, messages)) {
      messages.setAll(0, shed);
      sent = ContextPruner.estimate(messages);
      if (sent < before) onShed(((before - sent) * _scale).round());
    }
    final turn = await send();
    if (turnContextTokens(turn) case final real?) {
      final estimated = sent + overhead + turnOutputTokens(turn);
      _scale = (real / estimated).clamp(1.0, 3.0);
    }
    return turn;
  }

  @override
  mpa.ToolCapabilities get toolCapabilities => inner.toolCapabilities;

  @override
  bool get supportsTools => inner.supportsTools;

  @override
  Future<mpa.ToolTurn> generateToolTurnStreamWithOptions(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    required FutureOr<void> Function(String text) onText,
    FutureOr<void> Function(String text)? onThinking,
    FutureOr<void> Function()? onToolCallStarted,
    FutureOr<void> Function(int characters)? onToolArguments,
    FutureOr<void> Function(mpa.ToolArgumentsDelta delta)? onToolArgumentsDelta,
    CancelToken? cancelToken,
    mpa.ToolChoice toolChoice = const mpa.ToolChoice.auto(),
    double temperature = 0.6,
    int maxTokens = 4096,
  }) {
    final service = inner;
    if (service is! mpa.StreamingToolTurns) {
      return generateToolTurnWithOptions(
        context,
        model: model,
        tools: tools,
        cancelToken: cancelToken,
        toolChoice: toolChoice,
        temperature: temperature,
        maxTokens: maxTokens,
      );
    }
    return _fitted(
      context,
      tools,
      maxTokens,
      () =>
          (service as mpa.StreamingToolTurns).generateToolTurnStreamWithOptions(
            context,
            model: model,
            tools: tools,
            onText: onText,
            onThinking: onThinking,
            onToolCallStarted: onToolCallStarted,
            onToolArguments: onToolArguments,
            onToolArgumentsDelta: onToolArgumentsDelta,
            cancelToken: cancelToken,
            toolChoice: toolChoice,
            temperature: temperature,
            maxTokens: maxTokens,
          ),
    );
  }

  @override
  Future<mpa.ToolTurn> generateToolTurnWithOptions(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    mpa.ToolChoice toolChoice = const mpa.ToolChoice.auto(),
    double temperature = 0.6,
    int maxTokens = 4096,
  }) {
    final service = inner;
    return _fitted(
      context,
      tools,
      maxTokens,
      () => service is mpa.StreamingToolTurns
          ? (service as mpa.StreamingToolTurns).generateToolTurnWithOptions(
              context,
              model: model,
              tools: tools,
              cancelToken: cancelToken,
              toolChoice: toolChoice,
              temperature: temperature,
              maxTokens: maxTokens,
            )
          : service.generateToolTurn(
              context,
              model: model,
              tools: tools,
              cancelToken: cancelToken,
            ),
    );
  }

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => _fitted(
    context,
    tools,
    4096,
    () => inner.generateToolTurn(
      context,
      model: model,
      tools: tools,
      cancelToken: cancelToken,
      type: type,
    ),
  );

  @override
  Future<String> generateText(
    mpa.AIContextResult context, {
    required String model,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => inner.generateText(
    context,
    model: model,
    cancelToken: cancelToken,
    type: type,
  );

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => inner.generateTextStream(
    context,
    model: model,
    temperature: temperature,
    maxTokens: maxTokens,
    maxContext: maxContext,
    cancelToken: cancelToken,
    type: type,
  );

  @override
  Future<List<String>> fetchModels() => inner.fetchModels();
}
