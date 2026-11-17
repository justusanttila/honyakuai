import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:io';
import '../../features/settings/domain/services/settings_service.dart';
import '../../services/app_logger.dart';
import '../utils/book_id.dart';
import 'database_provider.dart';

/// Provides SharedPreferences instance
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError(
      'SharedPreferences must be overridden at app startup');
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
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    final secureStorage = ref.watch(secureStorageProvider);
    final settings =
        SettingsService(prefs: prefs, secureStorage: secureStorage);
    final apiKey = await settings.getApiKey();
    if (apiKey != null) {
      Future.microtask(() {
        try {
          ref.read(apiKeyProvider.notifier).state = apiKey;
        } catch (e, st) {
          AppLogger().e('Failed to set API key in microtask',
              error: e, stackTrace: st);
        }
      });
    }
  } catch (e) {
    AppLogger().e('Failed to initialize API key', error: e);
  }
});

/// AI Provider type selection
enum AIProviderType {
  openai,
  anthropic,
  venice,
  openrouter,
  grok,
  kobolcpp,
  fakeai
}

/// AI Provider selection provider
final aiProviderProvider = StateProvider<AIProviderType>((ref) {
  return AIProviderType.anthropic; // Default value
});

/// Provider to initialize AI provider from settings
final aiProviderInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    final secureStorage = ref.watch(secureStorageProvider);
    final settings =
        SettingsService(prefs: prefs, secureStorage: secureStorage);
    final savedProvider = settings.getProvider();

    if (savedProvider != null) {
      try {
        final providerType = AIProviderType.values.firstWhere(
          (e) => e.name == savedProvider,
          orElse: () => AIProviderType.anthropic,
        );
        Future.microtask(() {
          try {
            ref.read(aiProviderProvider.notifier).state = providerType;
          } catch (e, st) {
            AppLogger().e('Failed to set AI provider in microtask',
                error: e, stackTrace: st);
          }
        });
      } catch (_) {
        // Keep default
      }
    }
  } catch (e) {
    AppLogger().e('Failed to initialize AI provider', error: e);
  }
});

/// Selected model provider
final selectedModelProvider = StateProvider<String>((ref) {
  return ''; // No default model
});

/// Provider to initialize selected model from settings
final selectedModelInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    final secureStorage = ref.watch(secureStorageProvider);
    final settings =
        SettingsService(prefs: prefs, secureStorage: secureStorage);
    final savedModel = settings.getSelectedModel();
    if (savedModel != null) {
      Future.microtask(() {
        try {
          ref.read(selectedModelProvider.notifier).state = savedModel;
        } catch (e, st) {
          AppLogger().e('Failed to set selected model in microtask',
              error: e, stackTrace: st);
        }
      });
    }
  } catch (e) {
    AppLogger().e('Failed to initialize selected model', error: e);
  }
});

/// Source language provider
final sourceLanguageProvider = StateProvider<String>((ref) {
  return 'ja'; // Default to Japanese
});

/// Provider to initialize source language from settings
final sourceLanguageInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    final secureStorage = ref.watch(secureStorageProvider);
    final settings =
        SettingsService(prefs: prefs, secureStorage: secureStorage);
    final savedLanguage = settings.getSourceLanguage();
    if (savedLanguage != null) {
      Future.microtask(() {
        try {
          ref.read(sourceLanguageProvider.notifier).state = savedLanguage;
        } catch (e, st) {
          AppLogger().e('Failed to set source language in microtask',
              error: e, stackTrace: st);
        }
      });
    }
  } catch (e) {
    AppLogger().e('Failed to initialize source language', error: e);
  }
});

/// Target language provider
final targetLanguageProvider = StateProvider<String>((ref) {
  return 'en'; // Default to English
});

/// Provider to initialize target language from settings
final targetLanguageInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final prefs = ref.watch(sharedPreferencesProvider);
    final secureStorage = ref.watch(secureStorageProvider);
    final settings =
        SettingsService(prefs: prefs, secureStorage: secureStorage);
    final savedLanguage = settings.getTargetLanguage();
    if (savedLanguage != null) {
      Future.microtask(() {
        try {
          ref.read(targetLanguageProvider.notifier).state = savedLanguage;
        } catch (e, st) {
          AppLogger().e('Failed to set target language in microtask',
              error: e, stackTrace: st);
        }
      });
    }
  } catch (e) {
    AppLogger().e('Failed to initialize target language', error: e);
  }
});

/// Selected input style identifier (e.g. `'epub'`, `'syosetu_html'`).
final inputStyleIdProvider = StateProvider<String>((ref) => 'epub');

/// EPUB path provider (also used as the generic input file path)
final epubPathProvider = StateProvider<String?>((ref) {
  return null;
});

/// YAML path provider
final yamlPathProvider = StateProvider<String?>((ref) {
  return null;
});

/// EPUB path validation provider
final epubPathValidProvider = StateProvider<bool>((ref) {
  return true;
});

/// YAML path validation provider
final yamlPathValidProvider = StateProvider<bool>((ref) {
  return true;
});

/// Provider to initialize file paths from settings and validate existence
final filePathInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final settings = ref.watch(settingsServiceProvider);
    final epubPath = settings.getEpubPath();
    final yamlPath = settings.getYamlPath();
    final savedInputStyleId = settings.getInputStyleId();

    if (savedInputStyleId != null) {
      Future.microtask(() {
        try {
          ref.read(inputStyleIdProvider.notifier).state = savedInputStyleId;
        } catch (e, st) {
          AppLogger().e('Failed to set input style in microtask',
              error: e, stackTrace: st);
        }
      });
    }

    if (epubPath != null) {
      // A stored book reads from the database, with or without its file.
      var epubExists =
          !isMissingFilePath(epubPath) && await File(epubPath).exists();
      if (!epubExists) {
        final db = ref.read(databaseProvider);
        final id = isMissingFilePath(epubPath)
            ? epubPath.substring('missing-file:'.length)
            : (await db.booksDao.getBookByPath(epubPath))?.id;
        epubExists =
            id != null && await db.chapterBatchJunctionDao.bookHasChapters(id);
      }
      Future.microtask(() {
        try {
          ref.read(epubPathProvider.notifier).state = epubPath;
          ref.read(epubPathValidProvider.notifier).state = epubExists;
        } catch (e, st) {
          AppLogger().e('Failed to set EPUB path in microtask',
              error: e, stackTrace: st);
        }
      });
    }

    if (yamlPath != null) {
      final yamlExists = await File(yamlPath).exists();
      Future.microtask(() {
        try {
          ref.read(yamlPathProvider.notifier).state = yamlPath;
          ref.read(yamlPathValidProvider.notifier).state = yamlExists;
        } catch (e, st) {
          AppLogger().e('Failed to set YAML path in microtask',
              error: e, stackTrace: st);
        }
      });
    }
  } catch (e) {
    AppLogger().e('Failed to initialize file paths', error: e);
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

  // Watch input style changes
  ref.listen<String>(inputStyleIdProvider, (previous, next) async {
    if (previous != next) {
      await settings.setInputStyleId(next);
    }
  });

  // Watch file path changes
  ref.listen<String?>(epubPathProvider, (previous, next) async {
    if (next != null && next != previous) {
      await settings.setEpubPath(next);
    }
  });

  ref.listen<String?>(yamlPathProvider, (previous, next) async {
    if (next != null && next != previous) {
      await settings.setYamlPath(next);
    }
  });

  ref.listen<ThemeMode>(themeModeProvider, (previous, next) async {
    if (previous != next) {
      await settings.setThemeMode(next.name);
    }
  });

  // Watch temperature changes
  ref.listen<double>(aiTemperatureProvider, (previous, next) async {
    if (previous != next) {
      await settings.setTemperature(next);
    }
  });
});

/// AI temperature provider (0.0–1.0, default 0.3)
final aiTemperatureProvider = StateProvider<double>((ref) => 0.3);

/// Provider to initialize AI temperature from settings
final aiTemperatureInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final settings = ref.watch(settingsServiceProvider);
    final savedTemperature = settings.getTemperature();
    Future.microtask(() {
      try {
        ref.read(aiTemperatureProvider.notifier).state = savedTemperature;
      } catch (e, st) {
        AppLogger().e('Failed to set temperature in microtask',
            error: e, stackTrace: st);
      }
    });
  } catch (e) {
    AppLogger().e('Failed to initialize temperature', error: e);
  }
});

/// Light, dark, or following the system. Read straight from saved
/// settings so the app opens in the right mode without a flash.
final themeModeProvider = StateProvider<ThemeMode>((ref) {
  final saved = ref.read(settingsServiceProvider).getThemeMode();
  return ThemeMode.values.firstWhere(
    (mode) => mode.name == saved,
    orElse: () => ThemeMode.system,
  );
});
