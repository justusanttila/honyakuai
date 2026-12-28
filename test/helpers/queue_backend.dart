import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

/// Answers tool turns from a queue and records every request's messages.
class QueueBackend
    implements
        mpa.AiService,
        mpa.ToolCapabilitiesProvider,
        mpa.StreamingToolTurns {
  QueueBackend(
    this.turns, {
    Map<int, Object>? failures,
    this.streamText = false,
    this.texts = const [],
  }) : failures = failures ?? {};

  /// Streams each turn's text in pieces before returning the turn, as a
  /// streaming provider does.
  final bool streamText;

  final List<mpa.ToolTurn> turns;

  /// Answers to plain text requests, in order; without one left the answer
  /// is empty.
  final List<String> texts;

  /// The messages of every plain text request.
  final List<List<mpa.ChatMessage>> textRequests = [];

  /// The tools of the last tool request.
  List<String> offered = const [];

  /// Errors to throw instead of answering, by request number (from 0).
  final Map<int, Object> failures;
  final List<List<mpa.ChatMessage>> requests = [];

  /// When set, each answer waits for it, so a test can look at the screen
  /// while a reply is still coming.
  Completer<void>? hold;

  @override
  mpa.ToolCapabilities get toolCapabilities =>
      mpa.ToolCapabilities.openAiCompatibleStreaming;

  @override
  bool get supportsTools => true;

  List<mpa.ChatMessage> _messages(mpa.AIContextResult c) => switch (c) {
    mpa.MessagesContext(:final messages) => messages,
  };

  Future<mpa.ToolTurn> _next(mpa.AIContextResult c) async {
    requests.add(List.of(_messages(c)));
    final failure = failures[requests.length - 1];
    if (failure != null) throw failure;
    await hold?.future;
    return turns.removeAt(0);
  }

  @override
  Stream<mpa.StreamingChunk> generateTextStream(
    mpa.AIContextResult context, {
    required String model,
    double temperature = 0.6,
    int maxTokens = 4096,
    int maxContext = 32768,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async* {
    textRequests.add(List.of(_messages(context)));
    final at = textRequests.length - 1;
    if (at < texts.length) yield mpa.StreamingChunk.text(texts[at]);
  }

  @override
  Future<String> generateText(
    mpa.AIContextResult context, {
    required String model,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) async => '';

  @override
  Future<List<String>> fetchModels() async => const [];

  @override
  Future<mpa.ToolTurn> generateToolTurn(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    String type = 'unknown',
  }) => _next(context);

  @override
  Future<mpa.ToolTurn> generateToolTurnWithOptions(
    mpa.AIContextResult context, {
    required String model,
    required List<mpa.ToolDefinition> tools,
    CancelToken? cancelToken,
    mpa.ToolChoice toolChoice = const mpa.ToolChoice.auto(),
    double temperature = 0.6,
    int maxTokens = 4096,
  }) => _next(context);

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
  }) async {
    offered = [for (final tool in tools) tool.name];
    // Like a thinking model: reasoning first, then the call's arguments.
    await onThinking?.call('');
    await onToolCallStarted?.call();
    await onToolArguments?.call(42);
    final turn = await _next(context);
    if (streamText && turn.text.isNotEmpty) {
      final half = turn.text.length ~/ 2;
      await onText(turn.text.substring(0, half));
      await onText(turn.text.substring(half));
    }
    // The first call's arguments, in two pieces, as a stream hands them out.
    if (turn.toolCalls.isNotEmpty) {
      final call = turn.toolCalls.first;
      final json = jsonEncode(call.arguments);
      final half = json.length ~/ 2;
      for (final piece in [json.substring(0, half), json.substring(half)]) {
        await onToolArgumentsDelta?.call(
          mpa.ToolArgumentsDelta(
            callIndex: 0,
            toolName: call.name,
            text: piece,
          ),
        );
      }
      await onToolArguments?.call(json.length);
    }
    return turn;
  }
}

mpa.ToolTurn submit(
  String id,
  Map<String, String> pages, {
  Map<String, String> titles = const {},
  int? input,
  List<Map<String, dynamic>> thinkingBlocks = const [],
}) => mpa.ToolTurn(
  thinkingBlocks: thinkingBlocks,
  toolCalls: [
    mpa.ToolCall(
      id: id,
      name: 'submit_translation',
      arguments: {
        'pages': pages,
        'glossary_entries': [],
        if (titles.isNotEmpty) 'titles': titles,
      },
    ),
  ],
  inputTokens: input,
  outputTokens: input == null ? null : 10,
);
