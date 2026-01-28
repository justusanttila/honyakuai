import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/providers/settings_provider.dart';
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

class TranslatorApp extends ConsumerWidget {
  const TranslatorApp({super.key});
  
  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
