part of 'ai_service.dart';

/// Lists the models the provider offers, straight from its API.
Future<List<String>> fetchModelsImpl(AIProvider provider, String apiKey) async {
  if (apiKey.isEmpty &&
      provider != AIProvider.kobolcpp &&
      provider != AIProvider.fakeai) {
    throw Exception('API key is required for ${provider.name} provider');
  }

  final backend = AIService.backendFor(provider);
  if (backend == null) {
    return ['fakeai-fast', 'fakeai-quality', 'fakeai-creative'];
  }

  try {
    final models = await mpa.AiServiceFactory.fetchModels(
      backend: backend,
      apiKey: apiKey,
      baseUrl: AIService._baseUrlFor(provider),
    );
    return [...models]..sort();
  } on mpa.ModelFetchException catch (e) {
    final name = provider.name;
    throw Exception(switch (e.failure) {
      mpa.ModelFetchFailure.auth =>
        'Invalid API key for $name. Please check your API key in settings.',
      mpa.ModelFetchFailure.rateLimit =>
        'Rate limit exceeded for $name. Please try again later.',
      mpa.ModelFetchFailure.timeout =>
        'Connection timeout for $name. Please check your internet connection.',
      mpa.ModelFetchFailure.network =>
        'Connection error for $name. Please check your internet connection.',
      _ => 'Failed to fetch models from $name: $e',
    });
  }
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

  return Exception(
      'Failed to fetch models from ${provider.name}: ${e.message}');
}
