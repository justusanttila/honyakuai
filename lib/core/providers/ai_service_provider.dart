import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/ai/domain/services/ai_service.dart';
import 'settings_provider.dart';
import 'service_providers.dart';

/// Provides the AIService configured with current settings
final aiServiceProvider = Provider<AIService>((ref) {
  final apiKey = ref.watch(apiKeyProvider) ?? '';
  final provider = ref.watch(aiProviderProvider);
  final model = ref.watch(selectedModelProvider);
  final httpClient = ref.watch(httpClientServiceProvider);
  final logger = ref.watch(appLoggerProvider);

  return AIService(
    apiKey: apiKey,
    provider: _convertProviderType(provider),
    model: model,
    httpClient: httpClient,
    logger: logger,
  );
});

/// Helper to convert provider type enum
AIProvider _convertProviderType(AIProviderType type) {
  switch (type) {
    case AIProviderType.openai:
      return AIProvider.openai;
    case AIProviderType.anthropic:
      return AIProvider.anthropic;
    case AIProviderType.venice:
      return AIProvider.venice;
    case AIProviderType.openrouter:
      return AIProvider.openrouter;
    case AIProviderType.grok:
      return AIProvider.grok;
    case AIProviderType.kobolcpp:
      return AIProvider.kobolcpp;
  }
}

/// Provider for fetching available models for the current AI provider
final availableModelsProvider = FutureProvider<List<String>>((ref) async {
  final apiKey = ref.watch(apiKeyProvider) ?? '';
  final provider = ref.watch(aiProviderProvider);
  
  if (apiKey.isEmpty && provider != AIProviderType.kobolcpp) {
    return [];
  }
  
  try {
    return await AIService.fetchModels(
      _convertProviderType(provider),
      apiKey,
    );
  } catch (e) {
    // Return empty list if fetch fails
    return [];
  }
});
