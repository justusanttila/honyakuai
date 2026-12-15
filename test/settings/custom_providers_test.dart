import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/settings/domain/services/settings_service.dart';
import 'package:honyakuai/features/settings/presentation/screens/settings_screen.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsService> _service(
  Map<String, Object> prefs, [
  Map<String, String> secure = const {},
]) async {
  SharedPreferences.setMockInitialValues(prefs);
  FlutterSecureStorage.setMockInitialValues(Map.of(secure));
  return SettingsService(
    prefs: await SharedPreferences.getInstance(),
    secureStorage: const FlutterSecureStorage(),
  );
}

void main() {
  group('settings', () {
    test('the one API key becomes the chosen provider\'s', () async {
      final settings = await _service(
        {'ai_provider': 'venice'},
        {'api_key': 'v-key'},
      );
      await settings.migrateProviders();
      expect(await settings.getApiKeyFor('venice'), 'v-key');
      expect(await settings.getApiKeyFor('openai'), isNull);
      expect(settings.getCustomProviders(), isEmpty);
    });

    test('KoboldCpp becomes a custom provider at its address', () async {
      final settings = await _service({'ai_provider': 'kobolcpp'});
      await settings.migrateProviders();
      final custom = settings.getCustomProviders().single;
      expect(custom.name, 'KoboldCpp');
      expect(custom.baseUrl, kobolcppBaseUrl);
      expect(settings.getProvider(), custom.id);
    });

    test('the move happens once', () async {
      final settings = await _service({}, {'api_key': 'a-key'});
      await settings.migrateProviders();
      await settings.setApiKeyFor('anthropic', 'changed');
      await settings.migrateProviders();
      expect(await settings.getApiKeyFor('anthropic'), 'changed');
    });

    test('providers given a key are found, custom ones aside', () async {
      final settings = await _service({});
      await settings.setApiKeyFor('groq', 'g');
      await settings.setApiKeyFor('custom-1', 'c');
      expect(await settings.backendsWithKeys(), {mpa.ApiBackend.groq});
    });
  });

  test('a provider id resolves to what model calls need', () {
    const custom = mpa.CustomProvider(
      id: 'custom-1',
      name: 'Home',
      baseUrl: 'http://home/v1',
    );
    expect(resolveAiProvider('fakeai', const []), AIProvider.fakeai);
    expect(resolveAiProvider('openai', const []), AIProvider.openai);
    final resolved = resolveAiProvider('custom-1', const [custom]);
    expect(resolved.backend, mpa.ApiBackend.openaicompatible);
    expect(resolved.baseUrl, 'http://home/v1');
    expect(resolved.label, 'Home');
    expect(resolved.requiresApiKey, isFalse);
    expect(resolveAiProvider('mistral', const []).requiresApiKey, isTrue);
  });

  testWidgets('custom providers are added, keep their address, and go', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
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

    Future<void> choose(String label) async {
      await tester.tap(find.byKey(const Key('provider-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    // The less used ones wait behind Show more.
    await tester.tap(find.byKey(const Key('provider-field')));
    await tester.pumpAndSettle();
    expect(find.text('Cohere'), findsNothing);
    // The menu stays open and grows.
    await tester.tap(find.text('Show more providers').last);
    await tester.pumpAndSettle();
    expect(find.text('Cohere'), findsWidgets);
    await tester.tap(find.text('Anthropic').last);
    await tester.pumpAndSettle();
    // Opened again, it starts with the short list.
    await tester.tap(find.byKey(const Key('provider-field')));
    await tester.pumpAndSettle();
    expect(find.text('Cohere'), findsNothing);
    await tester.tap(find.text('Anthropic').last);
    await tester.pumpAndSettle();

    // Each provider keeps its own key.
    final key = find.widgetWithText(TextField, 'API Key');
    String shownKey() => tester.widget<TextField>(key).controller!.text;
    await tester.enterText(key, 'a-key');
    await tester.pumpAndSettle();
    await choose('OpenAI');
    expect(shownKey(), isEmpty);
    await choose('Anthropic');
    expect(shownKey(), 'a-key');

    await choose('Add custom provider…');
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Home',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('custom-provider-address')),
      'http://home:5001/v1',
    );
    await tester.pumpAndSettle();

    final provider = ref.read(currentAiProviderProvider);
    expect(provider.label, 'Home');
    expect(provider.baseUrl, 'http://home:5001/v1');
    expect(prefs.getString('custom_ai_providers'), contains('home:5001'));

    await choose('Anthropic');
    expect(find.byKey(const Key('custom-provider-address')), findsNothing);
    await choose('Home');
    expect(find.text('http://home:5001/v1'), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(ref.read(customProvidersProvider), isEmpty);
    expect(ref.read(aiProviderProvider), 'anthropic');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  });
}
