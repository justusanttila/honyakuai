import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/providers/settings_provider.dart';
import 'features/settings/domain/services/settings_service.dart';
import 'features/translation/presentation/screens/translation_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize SharedPreferences
  final prefs = await SharedPreferences.getInstance();
  
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const TranslatorApp(),
    ),
  );
}

class TranslatorApp extends ConsumerStatefulWidget {
  const TranslatorApp({super.key});

  @override
  ConsumerState<TranslatorApp> createState() => _TranslatorAppState();
}

class _TranslatorAppState extends ConsumerState<TranslatorApp> {
  @override
  void initState() {
    super.initState();
    _initializeSettings();
  }

  Future<void> _initializeSettings() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final secureStorage = ref.read(secureStorageProvider);
    final settings = SettingsService(prefs: prefs, secureStorage: secureStorage);
    
    // Initialize API key
    final apiKey = await settings.getApiKey();
    if (apiKey != null) {
      ref.read(apiKeyProvider.notifier).state = apiKey;
    }
    
    // Initialize AI provider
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
    
    // Initialize selected model
    final savedModel = settings.getSelectedModel();
    if (savedModel != null) {
      ref.read(selectedModelProvider.notifier).state = savedModel;
    }
  }
  
  @override
  Widget build(BuildContext context) {
    // Initialize settings auto-save
    ref.watch(settingsAutoSaveProvider);
    
    return MaterialApp(
      title: 'AI Novel Translator',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      darkTheme: ThemeData.dark(useMaterial3: true),
      themeMode: ThemeMode.system,
      home: const TranslationScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
