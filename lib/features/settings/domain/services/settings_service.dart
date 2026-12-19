import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../ai/domain/services/ai_service.dart' show kobolcppBaseUrl;

class SettingsService {
  static const String _providerKey = 'ai_provider';
  static const String _modelKey = 'selected_model';
  static const String _apiKeyKey = 'api_key';
  static const String _sourceLanguageKey = 'source_language';
  static const String _targetLanguageKey = 'target_language';
  static const String _epubPathKey = 'epub_path';
  static const String _yamlPathKey = 'yaml_path';
  static const String _temperatureKey = 'ai_temperature';
  static const String _samplingKey = 'ai_sampling';
  static const String _inputStyleIdKey = 'input_style_id';
  static const String _customProvidersKey = 'custom_ai_providers';

  final SharedPreferences prefs;
  final FlutterSecureStorage secureStorage;

  SettingsService({
    required this.prefs,
    required this.secureStorage,
  });

  // API Key management (stored securely)
  Future<void> setApiKey(String apiKey) async {
    if (apiKey.isEmpty) {
      await secureStorage.delete(key: _apiKeyKey);
      return;
    }
    await secureStorage.write(key: _apiKeyKey, value: apiKey);
  }

  Future<String?> getApiKey() async {
    return await secureStorage.read(key: _apiKeyKey);
  }

  Future<void> clearApiKey() => secureStorage.delete(key: _apiKeyKey);

  /// The API key of the provider [id]: each provider keeps its own.
  Future<String?> getApiKeyFor(String id) =>
      secureStorage.read(key: '$_apiKeyKey.$id');

  Future<void> setApiKeyFor(String id, String apiKey) async {
    if (apiKey.isEmpty) {
      await secureStorage.delete(key: '$_apiKeyKey.$id');
      return;
    }
    await secureStorage.write(key: '$_apiKeyKey.$id', value: apiKey);
  }

  /// The built-in providers that have a key stored, listed beside the
  /// popular ones.
  Future<Set<mpa.ApiBackend>> backendsWithKeys() async => {
    for (final backend in mpa.ApiBackend.values)
      if (backend != mpa.ApiBackend.openaicompatible &&
          ((await getApiKeyFor(backend.name)) ?? '').isNotEmpty)
        backend,
  };

  /// The user's custom OpenAI-compatible providers, with their addresses.
  List<mpa.CustomProvider> getCustomProviders() =>
      mpa.CustomProvider.decodeList(prefs.getString(_customProvidersKey));

  Future<void> setCustomProviders(List<mpa.CustomProvider> providers) =>
      prefs.setString(
        _customProvidersKey,
        mpa.CustomProvider.encodeList(providers),
      );

  /// Removes the custom provider [id] with its key.
  Future<void> removeCustomProvider(String id) async {
    await setCustomProviders([
      for (final p in getCustomProviders())
        if (p.id != id) p,
    ]);
    await secureStorage.delete(key: '$_apiKeyKey.$id');
  }

  /// Moves settings from before providers kept their own keys, once.
  ///
  /// There was one API key for whichever provider was chosen; it becomes
  /// that provider's. KoboldCpp, which always ran on this machine, becomes
  /// a custom provider called KoboldCpp at the same address, so it can be
  /// renamed, moved or joined by others.
  Future<void> migrateProviders() async {
    if (prefs.containsKey(_customProvidersKey)) return;
    var provider = getProvider();
    final customs = <mpa.CustomProvider>[];
    if (provider == 'kobolcpp') {
      customs.add(
        const mpa.CustomProvider(
          id: mpa.CustomProvider.legacyId,
          name: 'KoboldCpp',
          baseUrl: kobolcppBaseUrl,
        ),
      );
      provider = mpa.CustomProvider.legacyId;
      await setProvider(provider);
    }
    // Anthropic was the provider until another was chosen.
    final oldKey = await secureStorage.read(key: _apiKeyKey);
    if (oldKey != null && oldKey.isNotEmpty) {
      await setApiKeyFor(provider ?? mpa.ApiBackend.anthropic.name, oldKey);
    }
    await secureStorage.delete(key: _apiKeyKey);
    await setCustomProviders(customs);
  }

  // Provider preference (stored in SharedPreferences)
  Future<void> setProvider(String provider) =>
      prefs.setString(_providerKey, provider);

  String? getProvider() => prefs.getString(_providerKey);

  // Model preference (stored in SharedPreferences)
  Future<void> setSelectedModel(String model) =>
      prefs.setString(_modelKey, model);

  /// Returns the last saved selected model.
  /// Note: The model is automatically validated against available models on startup.
  /// If the saved model is not available, it will be automatically replaced with the first available model.
  String? getSelectedModel() => prefs.getString(_modelKey);

  // Language preferences (stored in SharedPreferences)
  Future<void> setSourceLanguage(String language) =>
      prefs.setString(_sourceLanguageKey, language);

  String? getSourceLanguage() => prefs.getString(_sourceLanguageKey);

  Future<void> setTargetLanguage(String language) =>
      prefs.setString(_targetLanguageKey, language);

  String? getTargetLanguage() => prefs.getString(_targetLanguageKey);

  // File path preferences (stored in SharedPreferences)
  Future<void> setEpubPath(String path) => prefs.setString(_epubPathKey, path);

  String? getEpubPath() => prefs.getString(_epubPathKey);

  Future<void> setYamlPath(String path) => prefs.setString(_yamlPathKey, path);

  String? getYamlPath() => prefs.getString(_yamlPathKey);

  Future<void> clearEpubPath() => prefs.remove(_epubPathKey);

  Future<void> clearYamlPath() => prefs.remove(_yamlPathKey);

  /// The project that was open last.
  Future<void> setCurrentProjectId(int id) =>
      prefs.setInt('current_project_id', id);

  int? getCurrentProjectId() => prefs.getInt('current_project_id');

  // Input style preference (stored in SharedPreferences)
  Future<void> setInputStyleId(String id) =>
      prefs.setString(_inputStyleIdKey, id);

  String? getInputStyleId() => prefs.getString(_inputStyleIdKey);

  /// 'system', 'light' or 'dark'.
  Future<void> setThemeMode(String mode) => prefs.setString('theme_mode', mode);

  String? getThemeMode() => prefs.getString('theme_mode');

  // Temperature preference (stored in SharedPreferences)
  Future<void> setTemperature(double temperature) =>
      prefs.setDouble(_temperatureKey, temperature);

  double getTemperature() => prefs.getDouble(_temperatureKey) ?? 0.3;

  /// The sampling settings besides temperature. Each provider is sent
  /// only those it takes; one that can't be read is left to the provider.
  mpa.SamplingSettings getSampling() {
    final stored = prefs.getString(_samplingKey);
    if (stored == null) return mpa.SamplingSettings.none;
    try {
      return mpa.SamplingSettings.fromJson(
        jsonDecode(stored) as Map<String, dynamic>,
      );
    } on Object {
      return mpa.SamplingSettings.none;
    }
  }

  Future<void> setSampling(mpa.SamplingSettings sampling) => sampling.isEmpty
      ? prefs.remove(_samplingKey)
      : prefs.setString(_samplingKey, jsonEncode(sampling.toJson()));

  // Clear all settings
  Future<void> clearAll() async {
    await prefs.clear();
    await secureStorage.deleteAll();
  }
}
