import 'dart:convert';
import 'package:http/http.dart' as http;

enum AIProvider { openai, anthropic, venice, openrouter, grok, kobolcpp }

class AIService {
  final String apiKey;
  final AIProvider provider;
  final String model;

  AIService({
    required this.apiKey,
    required this.provider,
    this.model = 'claude-3-5-sonnet-20241022',
  });

  Future<String> generateCompletion({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
  }) async {
    switch (provider) {
      case AIProvider.openai:
      case AIProvider.venice:
      case AIProvider.openrouter:
      case AIProvider.grok:
      case AIProvider.kobolcpp:
        return _generateOpenAICompatible(messages, maxTokens, temperature);
      case AIProvider.anthropic:
        return _generateAnthropic(messages, maxTokens, temperature);
    }
  }

  Stream<String> generateCompletionStream({
    required List<Map<String, String>> messages,
    required int maxTokens,
    double temperature = 0.7,
  }) {
    switch (provider) {
      case AIProvider.openai:
      case AIProvider.venice:
      case AIProvider.openrouter:
      case AIProvider.grok:
      case AIProvider.kobolcpp:
        return _generateOpenAICompatibleStream(messages, maxTokens, temperature);
      case AIProvider.anthropic:
        return _generateAnthropicStream(messages, maxTokens, temperature);
    }
  }

  static Future<List<String>> fetchModels(AIProvider provider, String apiKey) async {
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
          defaultModels: ['grok-4', 'grok-4-1-fast-reasoning', 'grok-4-1-fast-non-reasoning'],
        );
      case AIProvider.kobolcpp:
        return _fetchModelsFromLocalEndpoint(
          'http://localhost:5001/v1/models',
          defaultModels: ['kobolcpp-1.0'],
        );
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
        headers['HTTP-Referer'] = 'https://github.com/ai-story-writer';
        headers['X-Title'] = 'AI Story Writer';
        break;
      case AIProvider.kobolcpp:
        // Local kobolcpp server: no Authorization header or API key required.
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
  ) async {
    final response = await http.post(
      Uri.parse(_getEndpoint()),
      headers: _getHeaders(),
      body: jsonEncode({
        'model': model,
        'messages': messages,
        'max_tokens': maxTokens,
        'temperature': temperature,
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      
      // Check for error in response body (some APIs return 200 with error)
      if (data['error'] != null) {
        throw Exception('${provider.name} API error in response: ${data['error']}');
      }
      
      if (data['choices'] == null) {
        throw Exception('${provider.name} API returned null choices. Full response: ${response.body}');
      }
      if (data['choices'].isEmpty) {
        throw Exception('${provider.name} API returned empty choices array. Full response: ${response.body}');
      }
      if (data['choices'][0] == null) {
        throw Exception('${provider.name} API returned null first choice. Full response: ${response.body}');
      }
      if (data['choices'][0]['message'] == null) {
        throw Exception('${provider.name} API returned null message. Full response: ${response.body}');
      }
      if (data['choices'][0]['message']['content'] == null) {
        throw Exception('${provider.name} API returned null content. Full response: ${response.body}');
      }
      
      return data['choices'][0]['message']['content'];
    } else {
      throw Exception('${provider.name} API error: ${response.statusCode} - ${response.body}');
    }
  }

  Stream<String> _generateOpenAICompatibleStream(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
  ) async* {
    final request = http.Request('POST', Uri.parse(_getEndpoint()));
    request.headers.addAll(_getHeaders());
    request.body = jsonEncode({
      'model': model,
      'messages': messages,
      'max_tokens': maxTokens,
      'temperature': temperature,
      'stream': true,
    });

    final client = http.Client();
    try {
      final response = await client.send(request);

      if (response.statusCode != 200) {
        throw Exception('${provider.name} API error: ${response.statusCode}');
      }

      await for (var chunk in response.stream.transform(utf8.decoder)) {
        for (var text in _parseOpenAIStreamChunk(chunk)) {
          yield text;
        }
      }
    } finally {
      client.close();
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
  ) async {
    final response = await http.post(
      Uri.parse(_getEndpoint()),
      headers: _getHeaders(),
      body: jsonEncode(_prepareAnthropicBody(messages, maxTokens, temperature)),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['content'][0]['text'];
    } else {
      throw Exception('Anthropic API error: ${response.statusCode} - ${response.body}');
    }
  }

  Stream<String> _generateAnthropicStream(
    List<Map<String, String>> messages,
    int maxTokens,
    double temperature,
  ) async* {
    final request = http.Request('POST', Uri.parse(_getEndpoint()));
    request.headers.addAll(_getHeaders());
    request.body = jsonEncode(_prepareAnthropicBody(messages, maxTokens, temperature, stream: true));

    final client = http.Client();
    try {
      final response = await client.send(request);

      if (response.statusCode != 200) {
        throw Exception('Anthropic API error: ${response.statusCode}');
      }

      await for (var chunk in response.stream.transform(utf8.decoder)) {
        for (var text in _parseAnthropicStreamChunk(chunk)) {
          yield text;
        }
      }
    } finally {
      client.close();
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

  static Future<List<String>> _fetchModelsFromEndpoint(
    String endpoint,
    String apiKey, {
    required List<String> defaultModels,
    bool Function(String)? filter,
  }) async {
    try {
      final response = await http.get(
        Uri.parse(endpoint),
        headers: {'Authorization': 'Bearer $apiKey'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        var models = <String>[];

        if (data is Map && data['data'] is List) {
          models = (data['data'] as List).map((m) {
            if (m is Map && m['id'] != null) return m['id'].toString();
            return m.toString();
          }).toList();
        } else if (data is List) {
          models = data.map((m) => m.toString()).toList();
        }

        if (filter != null) {
          models = models.where(filter).toList();
        }

        models.sort();
        return models;
      }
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
    try {
      final response = await http.get(Uri.parse(endpoint));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        var models = <String>[];

        if (data is Map && data['data'] is List) {
          models = (data['data'] as List).map((m) {
            if (m is Map && m['id'] != null) return m['id'].toString();
            return m.toString();
          }).toList();
        } else if (data is List) {
          models = data.map((m) => m.toString()).toList();
        }

        if (filter != null) {
          models = models.where(filter).toList();
        }

        models.sort();
        return models;
      }
    } catch (_) {
      // Fallback to default models
    }
    return defaultModels;
  }
}
