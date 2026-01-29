import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/ai/domain/services/ai_service.dart';
import 'settings_provider.dart';
import 'service_providers.dart';
import '../../services/app_logger.dart';

/// Provides the AIService configured with current settings
final aiServiceProvider = Provider.autoDispose<AIService>((ref) {
  final apiKey = ref.watch(apiKeyProvider) ?? '';
  final provider = ref.watch(aiProviderProvider);
  final model = ref.watch(selectedModelProvider);
  final httpClient = ref.watch(httpClientServiceProvider);

  return AIService(
    apiKey: apiKey,
    provider: _convertProviderType(provider),
    model: model,
    httpClient: httpClient,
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
    case AIProviderType.fakeai:
      return AIProvider.fakeai;
  }
}

/// Notifier for managing available models
class ModelsNotifier extends StateNotifier<AsyncValue<List<String>>> {
  ModelsNotifier(this.ref) : super(const AsyncValue.data([])) {
    // Listen to provider changes and reset models
    ref.listen(aiProviderProvider, (previous, next) {
      state = const AsyncValue.data([]);
    });
  }

  final Ref ref;

  Future<void> fetchModels() async {
    final apiKey = ref.read(apiKeyProvider) ?? '';
    final provider = ref.read(aiProviderProvider);

    if (apiKey.isEmpty && provider != AIProviderType.kobolcpp && provider != AIProviderType.fakeai) {
      state = const AsyncValue.data([]);
      return;
    }

    state = const AsyncValue.loading();

    try {
      final models = await AIService.fetchModels(
        _convertProviderType(provider),
        apiKey,
      );
      state = AsyncValue.data(models);
    } catch (e) {
      state = AsyncValue.error(e, StackTrace.current);
    }
  }

  Future<void> fetchAndValidateModels() async {
    AppLogger().d('Starting automatic model fetch and validation');

    await fetchModels();

    if (state.hasError) {
      AppLogger().w('Model fetch failed, keeping saved model', error: state.error);
      return;
    }

    final models = state.value ?? [];
    final savedModel = ref.read(selectedModelProvider);

    AppLogger().d('Saved model: $savedModel, Available models: ${models.length}');

    if (models.isEmpty) {
      AppLogger().w('No models available, keeping saved model');
      return;
    }

    if (!models.contains(savedModel)) {
      final firstModel = models.first;
      AppLogger().i('Saved model "$savedModel" not found in available models, auto-selecting "$firstModel"');
      ref.read(selectedModelProvider.notifier).state = firstModel;
    } else {
      AppLogger().d('Saved model "$savedModel" is valid');
    }
  }
}

/// Provider for available models with manual fetching
final availableModelsProvider = StateNotifierProvider<ModelsNotifier, AsyncValue<List<String>>>((ref) {
  return ModelsNotifier(ref);
});

/// Provider for automatic model fetching and validation on startup
final modelsAutoFetchProvider = FutureProvider<void>((ref) async {
  try {
    // Wait for settings initialization to complete
    await ref.watch(apiKeyInitializerProvider.future);
    await ref.watch(aiProviderInitializerProvider.future);
    await ref.watch(selectedModelInitializerProvider.future);

    // Get the notifier and trigger fetch and validation
    final notifier = ref.read(availableModelsProvider.notifier);
    await notifier.fetchAndValidateModels();
  } catch (e) {
    AppLogger().e('Failed to auto-fetch models', error: e);
    // Don't rethrow - app should continue to function
  }
});
