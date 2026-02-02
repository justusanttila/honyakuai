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
    this.model = 'claude-3-5-sonnet-20241022',
    HttpClientService? httpClient,
  }) : _httpClient = httpClient ?? HttpClientService();

  Future<String> generateCompletion({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
    switch (provider) {
      case AIProvider.openai:
      case AIProvider.venice:
      case AIProvider.openrouter:
      case AIProvider.grok:
      case AIProvider.kobolcpp:
        return _generateOpenAICompatible(messages, maxTokens, temperature, cancelToken);
      case AIProvider.fakeai:
        return _generateFakeAI(messages, maxTokens, temperature, cancelToken);
      case AIProvider.anthropic:
        return _generateAnthropic(messages, maxTokens, temperature, cancelToken);
    }
  }

  Stream<String> generateCompletionStream({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) {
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
  }

  static Future<List<String>> fetchModels(
      AIProvider provider, String apiKey) async {
    switch (provider) {
      case AIProvider.openai:
        return _fetchModelsFromEndpoint(
          'https://api.openai.com/v1/models',
          apiKey,
          defaultModels: ['gpt-4', 'gpt-4o', 'gpt-4.1'],
          filter: (id) => id.contains('gpt'),
        );
      case AIProvider.venice:
        return _fetchModelsFromEndpoint(
          'https://api.venice.ai/api/v1/models',
          apiKey,
          defaultModels: ['llama-3.3-70b'],
        );
      case AIProvider.openrouter:
        return _fetchModelsFromEndpoint(
          'https://openrouter.ai/api/v1/models',
          apiKey,
          defaultModels: ['openai/gpt-4o', 'anthropic/claude-3.5-sonnet'],
        );
      case AIProvider.grok:
        return _fetchModelsFromEndpoint(
          'https://api.x.ai/v1/models',
          apiKey,
          defaultModels: [
            'grok-4',
            'grok-4-1-fast-reasoning',
            'grok-4-1-fast-non-reasoning'
          ],
        );
      case AIProvider.kobolcpp:
        return _fetchModelsFromLocalEndpoint(
          'http://localhost:5001/v1/models',
          defaultModels: ['kobolcpp-1.0'],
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
    AppLogger().d('API RESPONSE: ${jsonEncode(data).substring(0, min(500, jsonEncode(data).length))}');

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

    AppLogger().d('API STREAM CALL: ${jsonEncode(requestData).substring(0, min(500, jsonEncode(requestData).length))}');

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
    AppLogger().d('API RESPONSE: ${jsonEncode(data).substring(0, min(500, jsonEncode(data).length))}');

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

    AppLogger().d('API STREAM CALL: ${jsonEncode(body).substring(0, min(500, jsonEncode(body).length))}');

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
    AppLogger().d('FAKE AI CALL: ${prompt.substring(0, min(500, prompt.length))}');
    final result = await FakeAIGenerator.generateFakeTranslation(prompt);
    AppLogger().d('FAKE AI RESPONSE: ${result.substring(0, min(500, result.length))}');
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
    AppLogger().d('FAKE AI STREAM CALL: Starting stream processing');
    await FakeAIGenerator.simulateDelay();

    final prompt = messages.isNotEmpty ? messages.last['content'] ?? '' : '';
    final fullResponse = await FakeAIGenerator.generateFakeTranslation(prompt);
    AppLogger().d('FAKE AI STREAM RESPONSE: ${fullResponse.substring(0, min(500, fullResponse.length))}');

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
    required List<String> defaultModels,
    bool Function(String)? filter,
  }) async {
    final httpClient = HttpClientService();

    AppLogger().d('API MODELS CALL: GET $endpoint');

    try {
      final response = await httpClient.get(
        endpoint,
        options: Options(headers: {'Authorization': 'Bearer $apiKey'}),
      );

      final data = response.data;
      AppLogger().d('API MODELS RESPONSE: ${jsonEncode(data).substring(0, min(500, jsonEncode(data).length))}');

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
    } catch (_) {
      // Fallback to default models
    }
    return defaultModels;
  }

  static Future<List<String>> _fetchModelsFromLocalEndpoint(
    String endpoint, {
    required List<String> defaultModels,
    bool Function(String)? filter,
  }) async {
    final httpClient = HttpClientService();

    try {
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
    } catch (_) {
      // Fallback to default models
    }
    return defaultModels;
  }
}
