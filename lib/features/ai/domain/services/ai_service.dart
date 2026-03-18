import 'dart:convert';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:honyakuai/services/http_client_service.dart';
import 'package:honyakuai/services/app_logger.dart';
import 'fake_ai_generator.dart';

enum AIProvider {
  openai,
  anthropic,
  venice,
  openrouter,
  grok,
  kobolcpp,
  fakeai
}

class AIService {
  final String apiKey;
  final AIProvider provider;
  final String model;
  final HttpClientService _httpClient;

  AIService({
    required this.apiKey,
    required this.provider,
    required this.model,
    HttpClientService? httpClient,
  }) : _httpClient = httpClient ?? HttpClientService() {
    if (model.isEmpty) {
      throw ArgumentError('Model cannot be empty');
    }
  }

  /// Call the Grok API with function/tool calling and return the tool-call
  /// arguments as a parsed [Map].  Throws if the model does not invoke the
  /// expected tool or if the response cannot be parsed.
  ///
  /// [toolName] must match the name defined in [toolDefinition].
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
          'Tool calling is currently only supported for the Grok provider.');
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
      'tool_choice': {'type': 'function', 'function': {'name': toolName}},
    };

    AppLogger().d(
        'TOOL CALL: ${jsonEncode(requestData).substring(0, min(500, jsonEncode(requestData).length))}');

    final response = await _httpClient.post(
      endpoint,
      data: requestData,
      options: Options(headers: _getHeaders()),
      cancelToken: cancelToken,
    );

    final data = response.data;
    AppLogger().d('TOOL CALL RESPONSE: ${jsonEncode(data)}');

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
      // Model may have returned a text reply instead of a tool call (unlikely
      // when tool_choice is forced, but handle gracefully).
      final content = message['content'] as String?;
      throw Exception(
          'Grok did not invoke tool "$toolName". Got text: $content');
    }

    final toolCall = toolCalls.first as Map<String, dynamic>;
    final functionData = toolCall['function'] as Map<String, dynamic>?;
    if (functionData == null) {
      throw Exception('Grok tool call has no function data');
    }
    if (functionData['name'] != toolName) {
      throw Exception(
          'Grok invoked unexpected tool "${functionData['name']}" (expected "$toolName")');
    }

    final argumentsJson = functionData['arguments'] as String?;
    if (argumentsJson == null || argumentsJson.isEmpty) {
      throw Exception('Grok tool call has empty arguments');
    }

    return jsonDecode(argumentsJson) as Map<String, dynamic>;
  }

  Future<String> generateCompletion({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    // Check for empty API key for providers that require it
    if (apiKey.isEmpty &&
        provider != AIProvider.kobolcpp &&
        provider != AIProvider.fakeai) {
      throw Exception('API key is required for ${provider.name} provider');
    }

    try {
      switch (provider) {
        case AIProvider.openai:
        case AIProvider.venice:
        case AIProvider.openrouter:
        case AIProvider.grok:
        case AIProvider.kobolcpp:
          return await _generateOpenAICompatible(messages, maxTokens, temperature, cancelToken);
        case AIProvider.fakeai:
          return _generateFakeAI(messages, maxTokens, temperature, cancelToken);
        case AIProvider.anthropic:
          return await _generateAnthropic(messages, maxTokens, temperature, cancelToken);
      }
    } catch (e) {
      if (e is DioException) {
        throw _handleApiError(e, provider);
      }
      rethrow;
    }
  }

  Stream<String> generateCompletionStream({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) {
    // Check for empty API key for providers that require it
    if (apiKey.isEmpty &&
        provider != AIProvider.kobolcpp &&
        provider != AIProvider.fakeai) {
      throw Exception('API key is required for ${provider.name} provider');
    }

    try {
      switch (provider) {
        case AIProvider.openai:
        case AIProvider.venice:
        case AIProvider.openrouter:
        case AIProvider.grok:
        case AIProvider.kobolcpp:
          return _generateOpenAICompatibleStream(
              messages, maxTokens, temperature, cancelToken);
        case AIProvider.fakeai:
          return _generateFakeAIStream(messages, maxTokens, temperature, cancelToken);
        case AIProvider.anthropic:
          return _generateAnthropicStream(messages, maxTokens, temperature, cancelToken);
      }
    } catch (e) {
      if (e is DioException) {
        throw _handleApiError(e, provider);
      }
      rethrow;
    }
  }

  static Future<List<String>> fetchModels(
      AIProvider provider, String apiKey) async {
    // Check for empty API key for providers that require it
    if (apiKey.isEmpty &&
        provider != AIProvider.kobolcpp &&
        provider != AIProvider.fakeai) {
      throw Exception('API key is required for ${provider.name} provider');
    }

    try {
      switch (provider) {
        case AIProvider.openai:
          return await _fetchModelsFromEndpoint(
            'https://api.openai.com/v1/models',
            apiKey,
            filter: (id) => id.contains('gpt'),
          );
        case AIProvider.venice:
          return await _fetchModelsFromEndpoint(
            'https://api.venice.ai/api/v1/models',
            apiKey,
          );
        case AIProvider.openrouter:
          return await _fetchModelsFromEndpoint(
            'https://openrouter.ai/api/v1/models',
            apiKey,
          );
        case AIProvider.grok:
          return await _fetchModelsFromEndpoint(
            'https://api.x.ai/v1/models',
            apiKey,
          );
        case AIProvider.kobolcpp:
          return await _fetchModelsFromLocalEndpoint(
            'http://localhost:5001/v1/models',
          );
        case AIProvider.fakeai:
          return ['fakeai-fast', 'fakeai-quality', 'fakeai-creative'];
        case AIProvider.anthropic:
          return [
            'claude-3-5-sonnet-20241022',
            'claude-3-5-haiku-20241022',
            'claude-3-opus-20240229',
            'claude-3-sonnet-20240229',
            'claude-3-haiku-20240307',
          ];
      }
    } catch (e) {
      if (e is DioException) {
        throw _handleApiError(e, provider);
      }
      rethrow;
    }
  }

  String _getEndpoint() {
    switch (provider) {
      case AIProvider.openai:
        return 'https://api.openai.com/v1/chat/completions';
      case AIProvider.venice:
        return 'https://api.venice.ai/api/v1/chat/completions';
      case AIProvider.openrouter:
        return 'https://openrouter.ai/api/v1/chat/completions';
      case AIProvider.grok:
        return 'https://api.x.ai/v1/chat/completions';
      case AIProvider.kobolcpp:
        return 'http://localhost:5001/v1/chat/completions';
      case AIProvider.fakeai:
        return 'http://localhost:9999/fake';
      case AIProvider.anthropic:
        return 'https://api.anthropic.com/v1/messages';
    }
  }

  Map<String, String> _getHeaders() {
    final headers = {
      'Content-Type': 'application/json',
    };

    switch (provider) {
      case AIProvider.anthropic:
        headers['x-api-key'] = apiKey;
        headers['anthropic-version'] = '2023-06-01';
        break;
      case AIProvider.openrouter:
        headers['Authorization'] = 'Bearer $apiKey';
        headers['HTTP-Referer'] = 'https://github.com/honyakuai';
        headers['X-Title'] = 'AI Story Writer';
        break;
      case AIProvider.kobolcpp:
        // Local kobolcpp server: no Authorization header or API key required.
        break;
      case AIProvider.fakeai:
        // Fake AI provider: no Authorization header or API key required.
        break;
      default:
        headers['Authorization'] = 'Bearer $apiKey';
    }

    return headers;
  }

  Future<String> _generateOpenAICompatible(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async {
    final endpoint = _getEndpoint();
    final requestData = {
      'model': model,
      'messages': messages,
      'max_tokens': maxTokens,
      'temperature': temperature,
    };

    AppLogger().d('API CALL: ${jsonEncode(requestData).substring(0, min(500, jsonEncode(requestData).length))}');

    final response = await _httpClient.post(
      endpoint,
      data: requestData,
      options: Options(headers: _getHeaders()),
      cancelToken: cancelToken,
    );

    final data = response.data;
    AppLogger().d('API RESPONSE: ${jsonEncode(data)}');

    // Check for error in response body (some APIs return 200 with error)
    if (data['error'] != null) {
      throw Exception(
          '${provider.name} API error in response: ${data['error']}');
    }

    if (data['choices'] == null) {
      throw Exception(
          '${provider.name} API returned null choices. Full response: ${response.data}');
    }
    if (data['choices'].isEmpty) {
      throw Exception(
          '${provider.name} API returned empty choices array. Full response: ${response.data}');
    }
    if (data['choices'][0] == null) {
      throw Exception(
          '${provider.name} API returned null first choice. Full response: ${response.data}');
    }
    if (data['choices'][0]['message'] == null) {
      throw Exception(
          '${provider.name} API returned null message. Full response: ${response.data}');
    }
    if (data['choices'][0]['message']['content'] == null) {
      throw Exception(
          '${provider.name} API returned null content. Full response: ${response.data}');
    }

    return data['choices'][0]['message']['content'];
  }

  Stream<String> _generateOpenAICompatibleStream(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async* {
    final endpoint = _getEndpoint();
    final requestData = {
      'model': model,
      'messages': messages,
      'max_tokens': maxTokens,
      'temperature': temperature,
      'stream': true,
    };

    final response = await _httpClient.post<ResponseBody>(
      endpoint,
      data: requestData,
      options: Options(
        headers: _getHeaders(),
        responseType: ResponseType.stream,
      ),
      cancelToken: cancelToken,
    );

    AppLogger().d('API STREAM RESPONSE STARTED');

    final stream = response.data!.stream;
    await for (var bytes in stream) {
      var chunk = utf8.decode(bytes);
      for (var text in _parseOpenAIStreamChunk(chunk)) {
        yield text;
      }
    }
  }

  Iterable<String> _parseOpenAIStreamChunk(String chunk) sync* {
    final lines = chunk.split('\n');
    for (var line in lines) {
      if (line.startsWith('data: ')) {
        final data = line.substring(6);
        if (data.trim() == '[DONE]' || data.trim().isEmpty) continue;

        try {
          final json = jsonDecode(data);
          final delta = json['choices'][0]['delta'];
          if (delta['content'] != null) {
            yield delta['content'] as String;
          }
        } catch (_) {
          // Skip malformed JSON
        }
      }
    }
  }

  Map<String, dynamic> _prepareAnthropicBody(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature, {
    bool stream = false,
  }) {
    String? systemMessage;
    final userMessages = <Map<String, String>>[];

    for (var msg in messages) {
      if (msg['role'] == 'system') {
        systemMessage = msg['content'];
      } else {
        userMessages.add(msg);
      }
    }

    final body = {
      'model': model,
      'max_tokens': maxTokens,
      'temperature': temperature,
      'messages': userMessages,
      if (stream) 'stream': true,
    };

    if (systemMessage != null) {
      body['system'] = systemMessage;
    }

    return body;
  }

  Future<String> _generateAnthropic(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async {
    final endpoint = _getEndpoint();
    final body = _prepareAnthropicBody(messages, maxTokens, temperature);

    AppLogger().d('API CALL: ${jsonEncode(body).substring(0, min(500, jsonEncode(body).length))}');

    final response = await _httpClient.post(
      endpoint,
      data: body,
      options: Options(headers: _getHeaders()),
      cancelToken: cancelToken,
    );

    final data = response.data;
    AppLogger().d('API RESPONSE: ${jsonEncode(data)}');

    return data['content'][0]['text'];
  }

  Stream<String> _generateAnthropicStream(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async* {
    final endpoint = _getEndpoint();
    final body =
        _prepareAnthropicBody(messages, maxTokens, temperature, stream: true);

    final response = await _httpClient.post<ResponseBody>(
      endpoint,
      data: body,
      options: Options(
        headers: _getHeaders(),
        responseType: ResponseType.stream,
      ),
      cancelToken: cancelToken,
    );

    AppLogger().d('API STREAM RESPONSE STARTED');

    final stream = response.data!.stream;
    await for (var bytes in stream) {
      var chunk = utf8.decode(bytes);
      for (var text in _parseAnthropicStreamChunk(chunk)) {
        yield text;
      }
    }
  }

  Iterable<String> _parseAnthropicStreamChunk(String chunk) sync* {
    final lines = chunk.split('\n');
    for (var line in lines) {
      if (line.startsWith('data: ')) {
        final data = line.substring(6);
        if (data.trim().isEmpty) continue;

        try {
          final json = jsonDecode(data);
          if (json['type'] == 'content_block_delta') {
            final delta = json['delta'];
            if (delta['type'] == 'text_delta' && delta['text'] != null) {
              yield delta['text'] as String;
            }
          }
        } catch (_) {
          // Skip malformed JSON
        }
      }
    }
  }

  Future<String> _generateFakeAI(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }
    final prompt = messages.isNotEmpty ? messages.last['content'] ?? '' : '';
    final result = await FakeAIGenerator.generateFakeTranslation(prompt);
    return result;
  }

  Stream<String> _generateFakeAIStream(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
    CancelToken? cancelToken,
  ) async* {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }
    await FakeAIGenerator.simulateDelay();

    final prompt = messages.isNotEmpty ? messages.last['content'] ?? '' : '';
    final fullResponse = await FakeAIGenerator.generateFakeTranslation(prompt);

    // Split response into chunks
    final random = Random();
    final chunks = <String>[];
    for (int i = 0; i < fullResponse.length; i += 10 + random.nextInt(31)) {
      // 10-40 chars per chunk
      final chunkSize = 10 + random.nextInt(31);
      final end = (i + chunkSize).clamp(0, fullResponse.length);
      chunks.add(fullResponse.substring(i, end));
      i = end - 1; // Adjust for loop increment
    }

    for (final chunk in chunks) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        );
      }
      yield chunk;
      // Small delay between chunks (50-100ms)
      await Future.delayed(Duration(milliseconds: 50 + random.nextInt(51)));
    }
  }

  static Future<List<String>> _fetchModelsFromEndpoint(
    String endpoint,
    String apiKey, {
    bool Function(String)? filter,
  }) async {
    final httpClient = HttpClientService();

    AppLogger().d('API MODELS CALL: GET $endpoint');

    final response = await httpClient.get(
      endpoint,
      options: Options(headers: {'Authorization': 'Bearer $apiKey'}),
    );

    final data = response.data;
    AppLogger().d('API MODELS RESPONSE: ${jsonEncode(data)}');

    var models = <String>[];

    if (data is Map && data['data'] is List) {
      models = (data['data'] as List<dynamic>).map((m) {
        if (m is Map && m['id'] != null) return m['id'].toString();
        return m.toString();
      }).toList();
    } else if (data is List) {
      models = (data).map((m) => m.toString()).toList();
    }

    if (filter != null) {
      models = models.where(filter).toList();
    }

    models.sort();
    return models;
  }

  static Future<List<String>> _fetchModelsFromLocalEndpoint(
    String endpoint, {
    bool Function(String)? filter,
  }) async {
    final httpClient = HttpClientService();

    final response = await httpClient.get(endpoint);

    final data = response.data;
    var models = <String>[];

    if (data is Map && data['data'] is List) {
      models = (data['data'] as List<dynamic>).map((m) {
        if (m is Map && m['id'] != null) return m['id'].toString();
        return m.toString();
      }).toList();
    } else if (data is List) {
      models = (data).map((m) => m.toString()).toList();
    }

    if (filter != null) {
      models = models.where(filter).toList();
    }

    models.sort();
    return models;
  }

  static Exception _handleApiError(DioException e, AIProvider provider) {
    if (e.response?.statusCode == 400 || e.response?.statusCode == 401) {
      final responseData = e.response?.data;
      if (responseData is Map) {
        final error = responseData['error'];
        if (error is Map && error['message'] != null) {
          final message = error['message'].toString();
          if (message.contains('API key') ||
              message.contains('api key') ||
              message.contains('authentication') ||
              message.contains('unauthorized')) {
            return Exception('Invalid API key for ${provider.name}. Please check your API key in settings.');
          }
        } else if (error is String) {
          if (error.contains('API key') ||
              error.contains('api key') ||
              error.contains('authentication') ||
              error.contains('unauthorized')) {
            return Exception('Invalid API key for ${provider.name}. Please check your API key in settings.');
          }
        }
      }
      return Exception('Authentication failed for ${provider.name}. Please check your API key in settings.');
    } else if (e.response?.statusCode == 403) {
      return Exception('Access forbidden for ${provider.name}. Please check your API key permissions.');
    } else if (e.response?.statusCode == 429) {
      return Exception('Rate limit exceeded for ${provider.name}. Please try again later.');
    } else if (e.type == DioExceptionType.connectionTimeout ||
               e.type == DioExceptionType.receiveTimeout ||
               e.type == DioExceptionType.sendTimeout) {
      return Exception('Connection timeout for ${provider.name}. Please check your internet connection.');
    } else if (e.type == DioExceptionType.connectionError) {
      return Exception('Connection error for ${provider.name}. Please check your internet connection.');
    }

    return Exception('Failed to fetch models from ${provider.name}: ${e.message}');
  }
}
