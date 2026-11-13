import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/providers/settings_provider.dart';
import 'core/providers/ai_service_provider.dart';
import 'features/projects/presentation/project_controller.dart';
import 'features/translation/presentation/providers/translation_state.dart';
import 'features/translation/presentation/providers/translation_state_provider.dart';
import 'features/translation/presentation/screens/translation_screen.dart';
import 'services/background_work.dart';
import 'services/work_notices.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize SharedPreferences
  final prefs = await SharedPreferences.getInstance();

  // On phones: keep translating and importing with the app in the
  // background, and say when a run finished there.
  BackgroundWork.instance.init(prefs);
  await WorkNotices.instance.init();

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
  /// Names the translation run to [BackgroundWork].
  static const _translationKey = 'translation';

  /// Keeps a translation run alive in the background, with its progress in
  /// the notification, and says how it ended if nobody is looking.
  void _watchTranslation() {
    final work = BackgroundWork.instance;
    ref.listen(isTranslatingProvider, (_, translating) {
      if (translating) {
        if (!work.isHeld(_translationKey)) {
          work.hold(_translationKey, 'Translating');
        }
      } else {
        work.release(_translationKey);
      }
    });
    ref.listen(translationStateProvider, (_, state) {
      state.maybeWhen(
        translating: (current, total, chapter, _, _) {
          if (work.isHeld(_translationKey)) {
            work.hold(
              _translationKey,
              'Translating ${current + 1} of $total: $chapter',
            );
          }
        },
        completed: (totalBatches, _) {
          final stats = ref.read(lastTranslationRunStatsProvider);
          WorkNotices.instance.show(
            id: WorkNotices.translation,
            title: stats?.wasStopped == true
                ? 'Translation stopped'
                : 'Translation finished',
            message: stats == null
                ? '$totalBatches batches translated.'
                : '${stats.completedBatches} of ${stats.totalBatches} '
                      'batches translated.',
          );
        },
        error: (message, _) {
          WorkNotices.instance.show(
            id: WorkNotices.translation,
            title: 'Translation failed',
            message: message,
          );
        },
        orElse: () {},
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    _watchTranslation();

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
      themeMode: ref.watch(themeModeProvider),
      home: const TranslationScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
