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
  return null;
});

/// Provider to initialize API key from secure storage
final apiKeyInitializerProvider = FutureProvider<void>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
  final apiKey = await settings.getApiKey();
  if (apiKey != null) {
    ref.read(apiKeyProvider.notifier).state = apiKey;
  }
});

/// AI Provider type selection
enum AIProviderType { openai, anthropic, venice, openrouter, grok, kobolcpp, fakeai }

/// AI Provider selection provider
final aiProviderProvider = StateProvider<AIProviderType>((ref) {
  return AIProviderType.anthropic; // Default value
});

/// Provider to initialize AI provider from settings
final aiProviderInitializerProvider = FutureProvider<void>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
  final savedProvider = settings.getProvider();
  
  if (savedProvider != null) {
    try {
      final providerType = AIProviderType.values.firstWhere(
        (e) => e.name == savedProvider,
        orElse: () => AIProviderType.anthropic,
      );
      ref.read(aiProviderProvider.notifier).state = providerType;
    } catch (_) {
      // Keep default
    }
  }
});

/// Selected model provider
final selectedModelProvider = StateProvider<String>((ref) {
  return 'claude-3-5-sonnet-20241022'; // Default value
});

/// Provider to initialize selected model from settings
final selectedModelInitializerProvider = FutureProvider<void>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
  final savedModel = settings.getSelectedModel();
  if (savedModel != null) {
    ref.read(selectedModelProvider.notifier).state = savedModel;
  }
});

/// Source language provider
final sourceLanguageProvider = StateProvider<String>((ref) {
  return 'ja'; // Default to Japanese
});

/// Provider to initialize source language from settings
final sourceLanguageInitializerProvider = FutureProvider<void>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
  final savedLanguage = settings.getSourceLanguage();
  if (savedLanguage != null) {
    ref.read(sourceLanguageProvider.notifier).state = savedLanguage;
  }
});

/// Target language provider
final targetLanguageProvider = StateProvider<String>((ref) {
  return 'en'; // Default to English
});

/// Provider to initialize target language from settings
final targetLanguageInitializerProvider = FutureProvider<void>((ref) async {
  final prefs = ref.watch(sharedPreferencesProvider);
  final secureStorage = ref.watch(secureStorageProvider);
  final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
  final savedLanguage = settings.getTargetLanguage();
  if (savedLanguage != null) {
    ref.read(targetLanguageProvider.notifier).state = savedLanguage;
  }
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

  // Watch language changes
  ref.listen<String>(sourceLanguageProvider, (previous, next) async {
    if (previous != next) {
      await settings.setSourceLanguage(next);
    }
  });

  ref.listen<String>(targetLanguageProvider, (previous, next) async {
    if (previous != next) {
      await settings.setTargetLanguage(next);
    }
  });
});
