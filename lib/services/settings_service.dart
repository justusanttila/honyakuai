import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:shared_preferences/shared_preferences.dart';

class SettingsService {
  static const String _apiKeyKey = 'api_key_encrypted';
  static const String _providerKey = 'ai_provider';
  static const String _modelKey = 'selected_model';
  static const String _encryptionKey = 'honyakuai_secret_key_v1';

  late SharedPreferences _prefs;
  late encrypt.Key _key;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    // Use a fixed key derived from app name (in production, use secure key storage)
    _key = encrypt.Key.fromUtf8(_encryptionKey.padRight(32).substring(0, 32));
  }

  // API Key management (encrypted)
  Future<void> setApiKey(String apiKey) async {
    if (apiKey.isEmpty) {
      await _prefs.remove(_apiKeyKey);
      return;
    }
    final encrypter = encrypt.Encrypter(encrypt.AES(_key));
    final encrypted = encrypter.encrypt(apiKey, iv: encrypt.IV.fromLength(16));
    await _prefs.setString(_apiKeyKey, encrypted.base64);
  }

  String? getApiKey() {
    final encrypted = _prefs.getString(_apiKeyKey);
    if (encrypted == null || encrypted.isEmpty) return null;
    try {
      final encrypter = encrypt.Encrypter(encrypt.AES(_key));
      final decrypted =
          encrypter.decrypt64(encrypted, iv: encrypt.IV.fromLength(16));
      return decrypted;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearApiKey() => _prefs.remove(_apiKeyKey);

  // Provider preference
  Future<void> setProvider(String provider) =>
      _prefs.setString(_providerKey, provider);
  String? getProvider() => _prefs.getString(_providerKey);

  // Model preference
  Future<void> setSelectedModel(String model) =>
      _prefs.setString(_modelKey, model);
  String? getSelectedModel() => _prefs.getString(_modelKey);

  // Clear all settings
  Future<void> clearAll() => _prefs.clear();
}
