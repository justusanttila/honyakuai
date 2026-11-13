import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SettingsService {
  static const String _providerKey = 'ai_provider';
  static const String _modelKey = 'selected_model';
  static const String _apiKeyKey = 'api_key';
  static const String _sourceLanguageKey = 'source_language';
  static const String _targetLanguageKey = 'target_language';
  static const String _epubPathKey = 'epub_path';
  static const String _yamlPathKey = 'yaml_path';
  static const String _temperatureKey = 'ai_temperature';
  static const String _inputStyleIdKey = 'input_style_id';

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

  // Clear all settings
  Future<void> clearAll() async {
    await prefs.clear();
    await secureStorage.deleteAll();
  }
}
