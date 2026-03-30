part of 'ai_service.dart';

extension AIServiceToolCall on AIService {
  /// Call the Grok API with function/tool calling and return parsed tool args.
  Future<Map<String, dynamic>> generateWithToolCall({
    required List<Map<String, dynamic>> messages,
    required Map<String, dynamic> toolDefinition,
    required String toolName,
    required int maxTokens,
    double temperature = 0.3,
    CancelToken? cancelToken,
  }) async {
    if (provider != AIProvider.grok) {
      throw UnsupportedError(
        'Tool calling is currently only supported for the Grok provider.',
      );
    }
    if (apiKey.isEmpty) {
      throw Exception('API key is required for Grok provider');
    }

    final endpoint = _getEndpoint();
    final requestData = {
      'model': model,
      'messages': messages,
      'max_tokens': maxTokens,
      'temperature': temperature,
      'tools': [toolDefinition],
      'tool_choice': {
        'type': 'function',
        'function': {'name': toolName}
      },
    };

    AppLogger().d(
      'TOOL CALL: ${jsonEncode(requestData).substring(0, min(500, jsonEncode(requestData).length))}',
    );

    final response = await _httpClient.post(
      endpoint,
      data: requestData,
      options: Options(headers: _getHeaders()),
      cancelToken: cancelToken,
    );

    final data = response.data;

    if (data['error'] != null) {
      throw Exception('Grok API error: ${data['error']}');
    }

    final choices = data['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      throw Exception('Grok API returned no choices');
    }

    final message = choices[0]['message'] as Map<String, dynamic>?;
    if (message == null) {
      throw Exception('Grok API returned null message');
    }

    final toolCalls = message['tool_calls'] as List?;
    if (toolCalls == null || toolCalls.isEmpty) {
      final content = message['content'] as String?;
      throw Exception('Grok did not invoke tool "$toolName". Got text: $content');
    }

    final toolCall = toolCalls.first as Map<String, dynamic>;
    final functionData = toolCall['function'] as Map<String, dynamic>?;
    if (functionData == null) {
      throw Exception('Grok tool call has no function data');
    }
    if (functionData['name'] != toolName) {
      throw Exception(
        'Grok invoked unexpected tool "${functionData['name']}" (expected "$toolName")',
      );
    }

    final argumentsJson = functionData['arguments'] as String?;
    if (argumentsJson == null || argumentsJson.isEmpty) {
      throw Exception('Grok tool call has empty arguments');
    }

    return jsonDecode(argumentsJson) as Map<String, dynamic>;
  }
}
