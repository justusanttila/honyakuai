part of 'ai_service.dart';

extension AIServiceCompletion on AIService {
  Future<String> generateCompletion({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
    CancelToken? cancelToken,
  }) async {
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
          return await _generateOpenAICompatible(
            messages,
            maxTokens,
            temperature,
            cancelToken,
          );
        case AIProvider.fakeai:
          return _generateFakeAI(messages, maxTokens, temperature, cancelToken);
        case AIProvider.anthropic:
          return await _generateAnthropic(
            messages,
            maxTokens,
            temperature,
            cancelToken,
          );
      }
    } catch (e) {
      if (e is DioException) {
        throw handleApiError(e, provider);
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
            messages,
            maxTokens,
            temperature,
            cancelToken,
          );
        case AIProvider.fakeai:
          return _generateFakeAIStream(messages, maxTokens, temperature, cancelToken);
        case AIProvider.anthropic:
          return _generateAnthropicStream(
            messages,
            maxTokens,
            temperature,
            cancelToken,
          );
      }
    } catch (e) {
      if (e is DioException) {
        throw handleApiError(e, provider);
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
      case AIProvider.fakeai:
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

    AppLogger().d(
      'API CALL: ${jsonEncode(requestData).substring(0, min(500, jsonEncode(requestData).length))}',
    );

    final response = await _httpClient.post(
      endpoint,
      data: requestData,
      options: Options(headers: _getHeaders()),
      cancelToken: cancelToken,
    );

    final data = response.data;
    AppLogger().d('API RESPONSE: ${jsonEncode(data)}');

    if (data['error'] != null) {
      throw Exception('${provider.name} API error in response: ${data['error']}');
    }

    if (data['choices'] == null) {
      throw Exception(
        '${provider.name} API returned null choices. Full response: ${response.data}',
      );
    }
    if (data['choices'].isEmpty) {
      throw Exception(
        '${provider.name} API returned empty choices array. Full response: ${response.data}',
      );
    }
    if (data['choices'][0] == null) {
      throw Exception(
        '${provider.name} API returned null first choice. Full response: ${response.data}',
      );
    }
    if (data['choices'][0]['message'] == null) {
      throw Exception(
        '${provider.name} API returned null message. Full response: ${response.data}',
      );
    }
    if (data['choices'][0]['message']['content'] == null) {
      throw Exception(
        '${provider.name} API returned null content. Full response: ${response.data}',
      );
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
    await for (final bytes in stream) {
      final chunk = utf8.decode(bytes);
      for (final text in _parseOpenAIStreamChunk(chunk)) {
        yield text;
      }
    }
  }

  Iterable<String> _parseOpenAIStreamChunk(String chunk) sync* {
    final lines = chunk.split('\n');
    for (final line in lines) {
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

    for (final msg in messages) {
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

    AppLogger().d(
      'API CALL: ${jsonEncode(body).substring(0, min(500, jsonEncode(body).length))}',
    );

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
    final body = _prepareAnthropicBody(
      messages,
      maxTokens,
      temperature,
      stream: true,
    );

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
    await for (final bytes in stream) {
      final chunk = utf8.decode(bytes);
      for (final text in _parseAnthropicStreamChunk(chunk)) {
        yield text;
      }
    }
  }

  Iterable<String> _parseAnthropicStreamChunk(String chunk) sync* {
    final lines = chunk.split('\n');
    for (final line in lines) {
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
    return FakeAIGenerator.generateFakeTranslation(prompt);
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

    final random = Random();
    final chunks = <String>[];
    for (int i = 0; i < fullResponse.length; i += 10 + random.nextInt(31)) {
      final chunkSize = 10 + random.nextInt(31);
      final end = (i + chunkSize).clamp(0, fullResponse.length);
      chunks.add(fullResponse.substring(i, end));
      i = end - 1;
    }

    for (final chunk in chunks) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException(
          requestOptions: RequestOptions(path: ''),
          type: DioExceptionType.cancel,
        );
      }
      yield chunk;
      await Future.delayed(Duration(milliseconds: 50 + random.nextInt(51)));
    }
  }
}
