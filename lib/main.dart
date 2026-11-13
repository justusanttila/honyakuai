import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/ai_service_provider.dart';
import 'features/projects/presentation/project_controller.dart';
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
  }

  @override
  Widget build(BuildContext context) {
    // Initialize settings
    ref.watch(apiKeyInitializerProvider);
    ref.watch(aiProviderInitializerProvider);
    ref.watch(selectedModelInitializerProvider);
    ref.watch(sourceLanguageInitializerProvider);
    ref.watch(targetLanguageInitializerProvider);
    ref.watch(filePathInitializerProvider);
    ref.watch(projectInitializerProvider);
    ref.watch(aiTemperatureInitializerProvider);

    // Auto-fetch and validate models on startup
    ref.watch(modelsAutoFetchProvider);

    // Initialize settings auto-save
    ref.watch(settingsAutoSaveProvider);

    return MaterialApp(
      title: 'HonyakuAI',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const TranslationScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
