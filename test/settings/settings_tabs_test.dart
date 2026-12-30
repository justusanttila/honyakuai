import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/beta.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/dictation/dictation_providers.dart';
import 'package:honyakuai/features/dictation/domain/dictation_settings.dart';
import 'package:honyakuai/features/settings/presentation/sampling_page.dart';
import 'package:honyakuai/features/settings/presentation/screens/settings_screen.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_input/speech_input.dart';

import '../dictation/fake_dictation.dart';

void main() {
  late SharedPreferences prefs;
  late WidgetRef ref;

  Future<void> pumpSettings(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
    bool storeBuild = false,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(saved);
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          storeBuildProvider.overrideWithValue(storeBuild),
          ...FakeDictation().overrides(downloaded: false),
          dictationModelsProvider.overrideWith(
            (ref, _) async => const [
              OnlineDictationModel(
                id: 'maker/cheap',
                name: 'Cheap',
                dollarsPerHour: 0.1,
              ),
              OnlineDictationModel(
                id: 'openai/whisper-large-v3',
                name: 'Whisper',
                dollarsPerHour: 0.36,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, r, _) {
              ref = r;
              r.watch(settingsAutoSaveProvider);
              return const SettingsScreen();
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('the speech model is downloaded and deleted in App & Data, in '
      'beta', (tester) async {
    addTearDown(() => betaForTesting = null);
    Future<void> open() async {
      await pumpSettings(tester);
      await tester.tap(find.byKey(const Key('settings-tab-app')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    betaForTesting = {'listening'};
    await open();
    expect(find.textContaining('Speaking'), findsNothing);
    await unmount(tester);

    betaForTesting = {'dictation'};
    await open();
    expect(find.text('Speaking (beta)'), findsOneWidget);
    await tester.tap(find.text('Download the speech model (141 MB)'));
    await tester.pump();
    expect(find.text('Downloading, 25%'), findsOneWidget);
    (ref.read(dictationFilesProvider.notifier) as FakeDictationFiles).arrive();
    await tester.pump();
    await tester.tap(find.text('Delete the speech model'));
    await tester.pump();
    expect(find.text('Download the speech model (141 MB)'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a service writes down speech once it has a key', (tester) async {
    addTearDown(() => betaForTesting = null);
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    betaForTesting = {'dictation'};
    await pumpSettings(tester);
    await tester.tap(find.byKey(const Key('settings-tab-app')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('isn’t sent anywhere'), findsOneWidget);
    await tester.tap(find.text('Venice'));
    await settle();
    expect(find.textContaining('is sent to Venice'), findsOneWidget);
    expect(find.textContaining('Download the speech'), findsNothing);
    expect(ref.read(canDictateProvider), isFalse);

    await tester.enterText(
      find.widgetWithText(TextField, 'Venice API key'),
      ' secret ',
    );
    await tester.tap(find.text('Save'));
    await settle();
    expect(
      await ref.read(settingsServiceProvider).getApiKeyFor('venice'),
      'secret',
    );
    expect(ref.read(canDictateProvider), isTrue);
    // Whisper, though it isn't the cheapest.
    expect(find.text('Whisper'), findsOneWidget);
    expect(find.text(r'$0.36 for an hour of speech'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-speaking-model')));
    await settle();
    await tester.tap(find.text('Cheap').last);
    await settle();
    await tester.tap(find.byKey(const Key('settings-speaking-language')));
    await settle();
    await tester.tap(find.text('German').last);
    await settle();
    final saved = DictationSettings.fromJson(
      jsonDecode(prefs.getString(DictationSettingsNotifier.key)!)
          as Map<String, dynamic>,
    );
    expect(saved.service, OnlineDictationService.venice);
    expect(saved.model!.id, 'maker/cheap');
    expect(saved.language, 'de');

    // The device has no model yet.
    await tester.tap(find.text('This device'));
    await settle();
    expect(ref.read(canDictateProvider), isFalse);
    expect(find.text('Download the speech model (141 MB)'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('the AI tab holds the AI settings and App & Data the rest, '
      'with no log export or update check', (tester) async {
    await pumpSettings(tester);

    expect(find.text('Provider & Model'), findsOneWidget);
    expect(find.text('Translation Options'), findsOneWidget);
    expect(find.text('Context'), findsOneWidget);
    expect(find.text('Appearance'), findsNothing);

    await tester.tap(find.byKey(const Key('settings-tab-app')));
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Backup & Restore'), findsOneWidget);
    expect(find.text('Delete & Reset'), findsOneWidget);
    expect(find.byKey(const Key('settings-reset-database')), findsOneWidget);
    expect(find.byKey(const Key('settings-reset-settings')), findsOneWidget);
    // Signed out (no cloud in tests), there is no account to delete.
    expect(find.byKey(const Key('account-delete')), findsNothing);
    expect(find.text('Copy log'), findsNothing);
    expect(find.text('Check for updates'), findsNothing);

    await unmount(tester);
  });

  const savedR18 = {'novel_search_include_r18': true};

  testWidgets('a build from anttila.dev offers the 18+ switch', (tester) async {
    await pumpSettings(tester, saved: savedR18);
    expect(find.byKey(const Key('settings-novel-search-r18')), findsOneWidget);
    expect(ref.read(novelSearchIncludeR18Provider), isTrue);
    await unmount(tester);
  });

  testWidgets('a store build offers no 18+ switch and searches without '
      'the 18+ sites, whatever was saved', (tester) async {
    await pumpSettings(tester, saved: savedR18, storeBuild: true);
    expect(find.text('Library chat'), findsNothing);
    expect(find.byKey(const Key('settings-novel-search-r18')), findsNothing);
    expect(ref.read(novelSearchIncludeR18Provider), isFalse);
    ref.read(novelSearchIncludeR18Provider.notifier).set(true);
    expect(ref.read(novelSearchIncludeR18Provider), isFalse);
    await unmount(tester);
  });

  testWidgets('sampling shows only what the provider takes, and is saved', (
    tester,
  ) async {
    await pumpSettings(
      tester,
      saved: {'ai_provider': 'openrouter', 'selected_model': 'some/model'},
    );
    ref.read(aiProviderProvider.notifier).state = 'openrouter';
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(const Key('settings-sampling')),
        matching: find.text('Temperature 0.30'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('settings-sampling')));
    await tester.pumpAndSettle();
    expect(find.byType(SamplingPage), findsOneWidget);
    expect(find.byKey(const Key('sampling-temperature')), findsOneWidget);

    await tester.tap(find.byKey(const Key('sampling-topK')));
    await tester.pumpAndSettle();
    expect(ref.read(aiSamplingProvider).topK, 40);
    expect(prefs.getString('ai_sampling'), contains('40'));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Low'));
    await tester.pumpAndSettle();
    expect(ref.read(aiSamplingProvider).thinking, mpa.ThinkingLevel.low);
    expect(ref.read(aiSamplingProvider).topK, 40);
    expect(prefs.getString('ai_sampling'), contains('low'));

    // Anthropic chooses its own sampling, so only the thinking is offered,
    // which its models can't be told to leave out.
    ref.read(aiProviderProvider.notifier).state = 'anthropic';
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sampling-temperature')), findsNothing);
    expect(find.byKey(const Key('sampling-topK')), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Low'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Off'), findsNothing);
    // Cohere takes no thinking level.
    ref.read(aiProviderProvider.notifier).state = 'cohere';
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sampling-thinking')), findsNothing);
    // Kept for when another provider is chosen again.
    expect(ref.read(aiSamplingProvider).topK, 40);

    await unmount(tester);
  });

  test('a provider that takes no sampling has an empty summary', () {
    expect(
      samplingSummary(
        0.3,
        const mpa.SamplingSettings(topK: 40),
        mpa.ApiBackend.anthropic,
      ),
      isEmpty,
    );
    expect(
      samplingSummary(
        0.3,
        const mpa.SamplingSettings(topK: 40),
        mpa.ApiBackend.openrouter,
      ),
      'Temperature 0.30 · Top K 40',
    );
    expect(
      samplingSummary(
        0.3,
        const mpa.SamplingSettings(thinking: mpa.ThinkingLevel.low),
        mpa.ApiBackend.openrouter,
      ),
      'Temperature 0.30 · Thinking low',
    );
  });

  testWidgets('Reset settings puts the options back and keeps the provider', (
    tester,
  ) async {
    await pumpSettings(tester);
    ref.read(aiProviderProvider.notifier).state = 'openrouter';
    ref.read(aiTemperatureProvider.notifier).state = 0.8;
    ref.read(aiSamplingProvider.notifier).state = const mpa.SamplingSettings(
      topP: 0.5,
    );
    ref.read(targetLanguageProvider.notifier).state = 'de';
    ref.read(themeModeProvider.notifier).state = ThemeMode.dark;
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings-tab-app')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-reset-settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings-reset-settings-confirm')));
    await tester.pumpAndSettle();

    expect(ref.read(aiTemperatureProvider), 0.3);
    expect(ref.read(aiSamplingProvider), mpa.SamplingSettings.none);
    expect(prefs.getString('ai_sampling'), isNull);
    expect(ref.read(targetLanguageProvider), 'en');
    expect(ref.read(themeModeProvider), ThemeMode.system);
    expect(ref.read(aiProviderProvider), 'openrouter');

    await tester.pumpAndSettle(const Duration(seconds: 5));
    await unmount(tester);
  });
}
