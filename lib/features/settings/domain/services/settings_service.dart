import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SettingsService {
  static const String _providerKey = 'ai_provider';
  static const String _modelKey = 'selected_model';
  static const String _apiKeyKey = 'api_key';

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
  Future<void> setProvider(String provider) => prefs.setString(_providerKey, provider);
  
  String? getProvider() => prefs.getString(_providerKey);

  // Model preference (stored in SharedPreferences)
  Future<void> setSelectedModel(String model) => prefs.setString(_modelKey, model);
  
  String? getSelectedModel() => prefs.getString(_modelKey);

  // Clear all settings
  Future<void> clearAll() async {
    await prefs.clear();
    await secureStorage.deleteAll();
  }
}
