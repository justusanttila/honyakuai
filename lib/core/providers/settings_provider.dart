import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../features/settings/domain/services/settings_service.dart';

/// Provides SharedPreferences instance
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden at app startup');
});

/// Provides FlutterSecureStorage instance
final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

/// Provides the SettingsService
final settingsServiceProvider = Provider<SettingsService>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  return SettingsService(
    prefs: prefs,
    secureStorage: secureStorage,
  );
});

/// API Key provider (reactive)
final apiKeyProvider = StateProvider<String?>((ref) {
  final settings = ref.watch(settingsServiceProvider);
  // Load initial value asynchronously
  ref.read(apiKeyInitializerProvider);
  return null;
});

/// Provider to initialize API key from secure storage
final apiKeyInitializerProvider = FutureProvider<void>((ref) async {
  final settings = ref.watch(settingsServiceProvider);
  final apiKey = await settings.getApiKey();
  if (apiKey != null) {
    ref.read(apiKeyProvider.notifier).state = apiKey;
  }
});

/// AI Provider type selection
enum AIProviderType { openai, anthropic, venice, openrouter, grok, kobolcpp }

/// AI Provider selection provider
final aiProviderProvider = StateProvider<AIProviderType>((ref) {
  final settings = ref.watch(settingsServiceProvider);
  final savedProvider = settings.getProvider();
  
  if (savedProvider != null) {
    try {
      return AIProviderType.values.firstWhere(
        (e) => e.name == savedProvider,
        orElse: () => AIProviderType.anthropic,
      );
    } catch (_) {
      return AIProviderType.anthropic;
    }
  }
  
  return AIProviderType.anthropic;
});

/// Selected model provider
final selectedModelProvider = StateProvider<String>((ref) {
  final settings = ref.watch(settingsServiceProvider);
  return settings.getSelectedModel() ?? 'claude-3-5-sonnet-20241022';
});

/// Watch for changes and auto-save settings
final settingsAutoSaveProvider = Provider<void>((ref) {
  final settings = ref.watch(settingsServiceProvider);
  
  // Watch API key changes
  ref.listen<String?>(apiKeyProvider, (previous, next) async {
    if (next != null && next != previous) {
      await settings.setApiKey(next);
    }
  });
  
  // Watch provider changes
  ref.listen<AIProviderType>(aiProviderProvider, (previous, next) async {
    if (previous != next) {
      await settings.setProvider(next.name);
    }
  });
  
  // Watch model changes
  ref.listen<String>(selectedModelProvider, (previous, next) async {
    if (previous != next) {
      await settings.setSelectedModel(next);
    }
  });
});
