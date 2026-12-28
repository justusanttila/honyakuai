import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../features/ai/domain/services/ai_service.dart';
import 'settings_provider.dart';
import '../../services/app_logger.dart';

/// Provides the AIService configured with current settings
final aiServiceProvider = Provider.autoDispose<AIService?>((ref) {
  final apiKey = ref.watch(apiKeyProvider) ?? '';
  final provider = ref.watch(currentAiProviderProvider);
  final model = ref.watch(selectedModelProvider);
  final sampling = ref.watch(aiSamplingProvider);

  if (model.isEmpty) {
    return null;
  }

  return AIService(
    apiKey: apiKey,
    provider: provider,
    model: model,
    sampling: sampling,
  );
});

/// Notifier for managing available models
class ModelsNotifier extends StateNotifier<AsyncValue<List<String>>> {
  ModelsNotifier(
    this.ref, {
    Future<List<String>> Function(AIProvider provider, String apiKey)? fetch,
  }) : _fetch = fetch ?? AIService.fetchModels,
       super(const AsyncValue.data([])) {
    // Listen to provider changes and reset models
    ref.listen(aiProviderProvider, (previous, next) {
      state = const AsyncValue.data([]);
    });
  }

  final Ref ref;

  /// Asks a provider for its models; tests answer themselves.
  final Future<List<String>> Function(AIProvider provider, String apiKey)
  _fetch;

  /// Counts the lists asked for; only the latest is shown.
  int _asked = 0;

  /// Asks the provider in use for its models. Returns false when another one
  /// was chosen, or asked again, before the answer came: that answer is for
  /// the past, and the new provider doesn't have those models.
  Future<bool> fetchModels() async {
    final apiKey = ref.read(apiKeyProvider) ?? '';
    final provider = ref.read(currentAiProviderProvider);

    final asked = ++_asked;
    bool isLate() =>
        !mounted ||
        asked != _asked ||
        ref.read(currentAiProviderProvider) != provider;

    state = const AsyncValue.loading();

    try {
      final models = await _fetch(provider, apiKey);
      if (!isLate()) state = AsyncValue.data(models);
    } catch (e, stack) {
      if (!isLate()) state = AsyncValue.error(e, stack);
    }
    if (!isLate()) return true;
    // Nobody asked the new provider yet.
    if (mounted && asked == _asked) state = const AsyncValue.data([]);
    return false;
  }

  Future<void> fetchAndValidateModels() async {
    // No key yet, as on a new install: there is nothing to fetch.
    final apiKey = ref.read(apiKeyProvider) ?? '';
    if (apiKey.isEmpty && ref.read(currentAiProviderProvider).requiresApiKey) {
      return;
    }

    if (!await fetchModels()) return;

    if (state.hasError) {
      AppLogger().w(
        'Model fetch failed, keeping saved model',
        error: state.error,
      );
      return;
    }

    final models = state.value ?? [];
    final savedModel = ref.read(selectedModelProvider);

    if (models.isEmpty) {
      AppLogger().w('No models available, keeping saved model');
      return;
    }

    if (!models.contains(savedModel)) {
      final firstModel = models.first;
      AppLogger().i(
        'Saved model "$savedModel" not found in available models, auto-selecting "$firstModel"',
      );
      ref.read(selectedModelProvider.notifier).state = firstModel;
    }
  }
}

/// Provider for available models with manual fetching
final availableModelsProvider =
    StateNotifierProvider<ModelsNotifier, AsyncValue<List<String>>>((ref) {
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
