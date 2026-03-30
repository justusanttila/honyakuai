part of 'ai_service.dart';

Future<List<String>> fetchModelsImpl(AIProvider provider, String apiKey) async {
  if (apiKey.isEmpty &&
      provider != AIProvider.kobolcpp &&
      provider != AIProvider.fakeai) {
    throw Exception('API key is required for ${provider.name} provider');
  }

  try {
    switch (provider) {
      case AIProvider.openai:
        return await fetchModelsFromEndpoint(
          'https://api.openai.com/v1/models',
          apiKey,
          filter: (id) => id.contains('gpt'),
        );
      case AIProvider.venice:
        return await fetchModelsFromEndpoint(
          'https://api.venice.ai/api/v1/models',
          apiKey,
        );
      case AIProvider.openrouter:
        return await fetchModelsFromEndpoint(
          'https://openrouter.ai/api/v1/models',
          apiKey,
        );
      case AIProvider.grok:
        return await fetchModelsFromEndpoint(
          'https://api.x.ai/v1/models',
          apiKey,
        );
      case AIProvider.kobolcpp:
        return await fetchModelsFromLocalEndpoint(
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
      throw handleApiError(e, provider);
    }
    rethrow;
  }
}

Future<List<String>> fetchModelsFromEndpoint(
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
    models = data.map((m) => m.toString()).toList();
  }

  if (filter != null) {
    models = models.where(filter).toList();
  }

  models.sort();
  return models;
}

Future<List<String>> fetchModelsFromLocalEndpoint(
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
    models = data.map((m) => m.toString()).toList();
  }

  if (filter != null) {
    models = models.where(filter).toList();
  }

  models.sort();
  return models;
}

Exception handleApiError(DioException e, AIProvider provider) {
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
          return Exception(
            'Invalid API key for ${provider.name}. Please check your API key in settings.',
          );
        }
      } else if (error is String) {
        if (error.contains('API key') ||
            error.contains('api key') ||
            error.contains('authentication') ||
            error.contains('unauthorized')) {
          return Exception(
            'Invalid API key for ${provider.name}. Please check your API key in settings.',
          );
        }
      }
    }
    return Exception(
      'Authentication failed for ${provider.name}. Please check your API key in settings.',
    );
  } else if (e.response?.statusCode == 403) {
    return Exception(
      'Access forbidden for ${provider.name}. Please check your API key permissions.',
    );
  } else if (e.response?.statusCode == 429) {
    return Exception(
      'Rate limit exceeded for ${provider.name}. Please try again later.',
    );
  } else if (e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.sendTimeout) {
    return Exception(
      'Connection timeout for ${provider.name}. Please check your internet connection.',
    );
  } else if (e.type == DioExceptionType.connectionError) {
    return Exception(
      'Connection error for ${provider.name}. Please check your internet connection.',
    );
  }

  return Exception('Failed to fetch models from ${provider.name}: ${e.message}');
}
