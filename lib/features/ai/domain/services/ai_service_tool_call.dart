part of 'ai_service.dart';

extension AIServiceToolCall on AIService {
  /// Whether [generateWithToolCall] can be used with this provider.
  bool get supportsToolCalls {
    final backend = _backend;
    return backend != null && backend.toolCapabilities.nonStreamingToolCalls;
  }

  /// Asks the model to call the tool [toolName] and returns its arguments.
  ///
  /// The tool is forced when the backend supports forced tool choice, and
  /// offered as the only tool otherwise. The turn is streamed when the
  /// backend can stream tool calls, which keeps long chapter batches from
  /// hitting idle timeouts. Throws [ToolNotCalledException] when the model
  /// answers with text instead, so callers can fall back to text parsing.
  Future<Map<String, dynamic>> generateWithToolCall({
    required List<Map<String, dynamic>> messages,
    required String toolName,
    required String toolDescription,
    required Map<String, dynamic> inputSchema,
    required int maxTokens,
    double temperature = 0.3,
    CancelToken? cancelToken,
  }) async {
    _checkApiKey();
    final backend = _backend;
    if (backend == null || !supportsToolCalls) {
      throw UnsupportedError(
        'Tool calling is not supported for the ${provider.name} provider.',
      );
    }

    final capabilities = backend.toolCapabilities;
    final tools = [
      mpa.ToolDefinition(
        name: toolName,
        description: toolDescription,
        inputSchema: inputSchema,
      ),
    ];
    final toolChoice = capabilities.forcedToolChoice
        ? mpa.ToolChoice.named(toolName)
        : const mpa.ToolChoice.auto();
    final context = AIService._context(messages);

    AppLogger().d('TOOL CALL: ${provider.name} $model $toolName');

    final mpa.ToolTurn turn;
    try {
      if (capabilities.streamingToolCalls &&
          backend is mpa.StreamingToolTurns) {
        turn = await (backend as mpa.StreamingToolTurns)
            .generateToolTurnStreamWithOptions(
          context,
          model: model,
          tools: tools,
          onText: (_) {},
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
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw handleApiError(e, provider);
    }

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
