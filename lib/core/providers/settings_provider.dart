import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:async';
import 'dart:io';
import '../language/honorifics.dart';
import '../../features/settings/domain/services/settings_service.dart';
import '../../services/app_logger.dart';
import '../utils/book_id.dart';
import 'database_provider.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import '../../features/ai/domain/services/ai_service.dart';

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

/// The chosen provider's API key (reactive). Each provider keeps its own;
/// choosing another loads its key here.
final apiKeyProvider = StateProvider<String?>((ref) {
  return null;
});

/// Provider to initialize API key from secure storage
final apiKeyInitializerProvider = FutureProvider<void>((ref) async {
  try {
    await ref.watch(aiProviderInitializerProvider.future);
    final settings = ref.read(settingsServiceProvider);
    final apiKey = await settings.getApiKeyFor(
      settings.getProvider() ?? defaultAiProviderId,
    );
    if (apiKey != null) {
      scheduleMicrotask(() {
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

/// The provider chosen when none has been.
final defaultAiProviderId = mpa.ApiBackend.anthropic.name;

/// The chosen provider: a backend's name, a custom provider's id, or
/// `fakeai`.
final aiProviderProvider = StateProvider<String>((ref) {
  return defaultAiProviderId;
});

/// The user's custom OpenAI-compatible providers.
final customProvidersProvider = StateProvider<List<mpa.CustomProvider>>(
  (ref) => const [],
);

/// The chosen provider, resolved to what model calls need.
final currentAiProviderProvider = Provider<AIProvider>((ref) {
  return resolveAiProvider(
    ref.watch(aiProviderProvider),
    ref.watch(customProvidersProvider),
  );
});

/// The provider [id] stands for. A custom id missing from [customs] still
/// resolves, without an address, so a half-loaded list can't fail a call.
AIProvider resolveAiProvider(String id, List<mpa.CustomProvider> customs) {
  if (id == AIProvider.fakeaiId) return AIProvider.fakeai;
  if (mpa.CustomProvider.isCustomId(id)) {
    return AIProvider.custom(
      customs.where((p) => p.id == id).firstOrNull ??
          mpa.CustomProvider(id: id, name: mpa.CustomProvider.legacyName),
    );
  }
  final backend =
      mpa.ApiBackend.values.where((b) => b.name == id).firstOrNull ??
          mpa.ApiBackend.anthropic;
  return AIProvider.builtIn(backend);
}

/// The built-in providers that have a key stored.
final backendsWithKeysProvider = FutureProvider<Set<mpa.ApiBackend>>((ref) {
  return ref.watch(settingsServiceProvider).backendsWithKeys();
});

/// The user's key for the service with this id, empty without one. It is the
/// same key that translates with that provider.
final serviceKeyProvider = FutureProvider.autoDispose.family<String, String>((
  ref,
  id,
) async {
  // Told when a key is saved, here or with the provider that translates.
  ref.watch(backendsWithKeysProvider);
  return await ref.watch(settingsServiceProvider).getApiKeyFor(id) ?? '';
});

/// Stores [key] for the service with this [id], for translating too.
Future<void> saveServiceKey(WidgetRef ref, String id, String key) async {
  final translates = ref.read(aiProviderProvider) == id;
  final current = ref.read(apiKeyProvider.notifier);
  await ref.read(settingsServiceProvider).setApiKeyFor(id, key);
  if (translates) current.state = key;
  if (ref.context.mounted) ref.invalidate(backendsWithKeysProvider);
}

/// Provider to initialize AI provider from settings
final aiProviderInitializerProvider = FutureProvider<void>((ref) async {
  try {
    final settings = ref.read(settingsServiceProvider);
    await settings.migrateProviders();
    final customs = settings.getCustomProviders();
    final savedProvider = settings.getProvider();
    scheduleMicrotask(() {
      try {
        ref.read(customProvidersProvider.notifier).state = customs;
        if (savedProvider != null) {
          ref.read(aiProviderProvider.notifier).state = savedProvider;
        }
      } catch (e, st) {
        AppLogger().e('Failed to set AI provider in microtask',
            error: e, stackTrace: st);
      }
    });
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
      scheduleMicrotask(() {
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
      scheduleMicrotask(() {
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
      scheduleMicrotask(() {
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

/// What translations do with honorifics in every series that has no choice
/// of its own, kept in the preferences.
final honorificsDefaultProvider =
    StateNotifierProvider<HonorificsDefaultNotifier, Honorifics>(
      (ref) => HonorificsDefaultNotifier(ref.watch(sharedPreferencesProvider)),
    );

class HonorificsDefaultNotifier extends StateNotifier<Honorifics> {
  HonorificsDefaultNotifier(this._prefs)
    : super(Honorifics.stored(_prefs.getString(_key)) ?? Honorifics.keep) {
    Honorifics.byDefault = state;
  }

  final SharedPreferences _prefs;
  static const _key = 'honorifics';

  void set(Honorifics value) {
    state = Honorifics.byDefault = value;
    _prefs.setString(_key, value.name);
  }
}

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
            id != null && await db.paragraphsDao.bookHasChapters(id);
      }
      scheduleMicrotask(() {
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
      scheduleMicrotask(() {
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

  // Watch API key changes: the key belongs to the provider chosen.
  ref.listen<String?>(apiKeyProvider, (previous, next) async {
    if (next != null && next != previous) {
      await settings.setApiKeyFor(ref.read(aiProviderProvider), next);
      ref.invalidate(backendsWithKeysProvider);
    }
  });

  // Watch provider changes, and bring in the new provider's own key.
  ref.listen<String>(aiProviderProvider, (previous, next) async {
    if (previous != next) {
      await settings.setProvider(next);
      final key = await settings.getApiKeyFor(next) ?? '';
      if (ref.read(aiProviderProvider) == next) {
        ref.read(apiKeyProvider.notifier).state = key;
      }
    }
  });

  ref.listen<List<mpa.CustomProvider>>(customProvidersProvider, (
    previous,
    next,
  ) async {
    if (previous != null && previous != next) {
      await settings.setCustomProviders(next);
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

  ref.listen<mpa.SamplingSettings>(aiSamplingProvider, (previous, next) async {
    if (previous != next) {
      await settings.setSampling(next);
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
    scheduleMicrotask(() {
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

/// Top P, Top K, Min P and the penalties, each off (the provider's own
/// default) until set. Read straight from saved settings.
final aiSamplingProvider = StateProvider<mpa.SamplingSettings>(
  (ref) => ref.read(settingsServiceProvider).getSampling(),
);

/// Light, dark, or following the system. Read straight from saved
/// settings so the app opens in the right mode without a flash.
final themeModeProvider = StateProvider<ThemeMode>((ref) {
  final saved = ref.read(settingsServiceProvider).getThemeMode();
  return ThemeMode.values.firstWhere(
    (mode) => mode.name == saved,
    orElse: () => ThemeMode.system,
  );
});
