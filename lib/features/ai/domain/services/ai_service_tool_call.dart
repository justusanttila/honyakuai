part of 'ai_service.dart';

extension AIServiceToolCall on AIService {
  /// Whether [generateWithToolCall] and [runToolTurn] can be used with this
  /// provider.
  bool get supportsToolCalls {
    final backend = _backend;
    return backend != null && backend.toolCapabilities.nonStreamingToolCalls;
  }

  /// The package service behind this provider, for callers that drive a
  /// tool loop themselves (the editor chat). Null for `fakeai`.
  mpa.AiService? get toolBackend => _backend;

  /// Runs one model turn over a whole conversation, which may already hold
  /// earlier tool calls and results, and returns the turn with its stop
  /// reason and token use.
  ///
  /// [requiredTool] names the tool the model must call: it is forced where
  /// the backend allows forced choice and the model accepts it, and asked
  /// for otherwise. The turn is streamed when the backend can stream tool
  /// calls, which keeps long batches from hitting idle timeouts.
  Future<mpa.ToolTurn> runToolTurn({
    required List<mpa.ChatMessage> messages,
    required List<mpa.ToolDefinition> tools,
    String? requiredTool,
    required int maxTokens,
    double temperature = 0.3,
    CancelToken? cancelToken,
    GenerationProgress? onProgress,
  }) async {
    _checkApiKey();
    final progress = onProgress ?? _zoneProgress();
    final backend = _backend;
    if (backend == null || !supportsToolCalls) {
      throw UnsupportedError(
        'Tool calling is not supported for the ${provider.name} provider.',
      );
    }

    final capabilities = backend.toolCapabilities;
    final toolChoice = requiredTool != null && capabilities.forcedToolChoice
        ? mpa.ToolChoice.named(requiredTool)
        : const mpa.ToolChoice.auto();
    final context = mpa.MessagesContext(messages);

    AppLogger().d(
      'TOOL TURN: ${provider.name} $model ${requiredTool ?? tools.map((t) => t.name).join(',')} '
      '(${messages.length} messages)',
    );

    progress?.call(GenerationPhase.waiting, 0, const {});
    var textCharacters = 0;
    var argumentCharacters = 0;
    // One counter per tool call, so pieces of two calls never mix.
    final translated = <int, TranslatedParagraphCounter>{};
    Set<int> paragraphs() => {
      for (final counter in translated.values) ...counter.finished,
    };
    void writing() => progress?.call(
      GenerationPhase.writing,
      textCharacters + argumentCharacters,
      paragraphs(),
    );
    try {
      final mpa.ToolTurn turn;
      if (capabilities.streamingToolCalls &&
          backend is mpa.StreamingToolTurns) {
        turn = await (backend as mpa.StreamingToolTurns)
            .generateToolTurnStreamWithOptions(
              context,
              model: model,
              tools: tools,
              onText: (text) {
                textCharacters += text.length;
                writing();
              },
              onThinking: (_) =>
                  progress?.call(GenerationPhase.thinking, 0, paragraphs()),
              onToolCallStarted: writing,
              onToolArguments: (characters) {
                argumentCharacters = characters;
                writing();
              },
              onToolArgumentsDelta: (delta) {
                translated
                    .putIfAbsent(
                      delta.callIndex,
                      TranslatedParagraphCounter.new,
                    )
                    .add(delta.text);
              },
              cancelToken: cancelToken,
              toolChoice: toolChoice,
              temperature: temperature,
              maxTokens: maxTokens,
            );
      } else if (backend is mpa.StreamingToolTurns) {
        turn = await (backend as mpa.StreamingToolTurns)
            .generateToolTurnWithOptions(
              context,
              model: model,
              tools: tools,
              cancelToken: cancelToken,
              toolChoice: toolChoice,
              temperature: temperature,
              maxTokens: maxTokens,
            );
      } else {
        turn = await backend.generateToolTurn(
          context,
          model: model,
          tools: tools,
          cancelToken: cancelToken,
        );
      }
      _zoneCost()?.call(turn.cost);
      _zoneWritten()?.call(countWrittenTokens(turn));
      return turn;
    } on mpa.ToolFailure catch (e) {
      // The answer is of no use, but it is charged all the same.
      _zoneCost()?.call(double.tryParse(e.context['cost'] ?? ''));
      if (e is! mpa.ProviderInterruptedFailure) rethrow;
      // Overloaded mid-answer, a stream closed early or a dropped
      // connection: nothing was wrong with the request, so wait and retry.
      throw ProviderTemporaryError(
        '${provider.name} broke off its answer: ${e.message}',
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        _zoneCost()?.call(null);
        rethrow;
      }
      throw await handleApiError(e, provider);
    }
  }

  /// Asks the model to call the tool [toolName] and returns its arguments.
  ///
  /// Throws [ToolNotCalledException] when the model answers with text
  /// instead, so callers can fall back to text parsing.
  Future<Map<String, dynamic>> generateWithToolCall({
    required List<Map<String, dynamic>> messages,
    required String toolName,
    required String toolDescription,
    required Map<String, dynamic> inputSchema,
    required int maxTokens,
    double temperature = 0.3,
    CancelToken? cancelToken,
  }) async {
    final turn = await runToolTurn(
      messages: AIService._context(messages).messages,
      tools: [
        mpa.ToolDefinition(
          name: toolName,
          description: toolDescription,
          inputSchema: inputSchema,
        ),
      ],
      requiredTool: toolName,
      maxTokens: maxTokens,
      temperature: temperature,
      cancelToken: cancelToken,
    );
    for (final call in turn.toolCalls) {
      if (call.name == toolName) return call.arguments;
    }
    throw ToolNotCalledException(toolName, turn.text);
  }
}

/// The model answered without calling the requested tool.
class ToolNotCalledException implements Exception {
  final String toolName;
  final String text;

  const ToolNotCalledException(this.toolName, this.text);

  @override
  String toString() {
    final preview = text.length > 200 ? '${text.substring(0, 200)}…' : text;
    return 'Model did not call tool "$toolName". Text: $preview';
  }
}
