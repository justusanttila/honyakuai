import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/settings/presentation/screens/settings_screen.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

/// A model list that is already fetched.
class _Fetched extends ModelsNotifier {
  _Fetched(super.ref, List<String> models) {
    state = AsyncValue.data(models);
  }
}

const _models = [
  'gpt-4o',
  'gpt-4o-mini',
  'o3-mini',
  'meta-llama/llama-3.3-70b-instruct',
];

final _search = find.byKey(const Key('menu-search'));

/// The open menu's panel, to measure against its field.
Finder _panelOf(Finder entry) => find
    .ancestor(
      of: entry,
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.type == MaterialType.canvas,
      ),
    )
    .first;

/// The colour behind the menu entry [label], or null without one.
Color? _tint(WidgetTester tester, String label) => tester
    .widget<MenuItemButton>(find.widgetWithText(MenuItemButton, label))
    .style
    ?.backgroundColor
    ?.resolve({});

Future<WidgetRef> _open(
  WidgetTester tester, {
  List<String> models = _models,
  Size size = const Size(800, 2400),
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({
    'ai_provider': 'openai',
    'selected_model': 'gpt-4o',
  });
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
        availableModelsProvider.overrideWith((ref) => _Fetched(ref, models)),
      ],
      child: MaterialApp(
        home: Consumer(
          builder: (context, r, _) {
            ref = r;
            return const SettingsScreen();
          },
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  });
  return ref;
}

void main() {
  testWidgets('the provider menu is as wide as its field and searches '
      'every provider', (tester) async {
    final ref = await _open(tester);
    ref.read(aiProviderProvider.notifier).state = 'openai';
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('provider-field'));
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(_panelOf(find.text('Anthropic').last)).width,
      closeTo(tester.getSize(field).width, 1),
    );

    // The one in use is highlighted.
    expect(_tint(tester, 'OpenAI'), isNotNull);
    expect(_tint(tester, 'Anthropic'), isNull);

    // The ones behind Show more are searched too.
    await tester.enterText(_search, 'co');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MenuItemButton, 'Cohere'), findsOneWidget);
    expect(find.widgetWithText(MenuItemButton, 'Anthropic'), findsNothing);
    expect(find.text('Show more providers'), findsNothing);
    expect(find.text('Add custom provider…'), findsOneWidget);

    await tester.enterText(_search, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No provider matches'), findsOneWidget);

    // Enter takes the first match, even before the list has caught up.
    await tester.enterText(_search, 'cohere');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(ref.read(aiProviderProvider), 'cohere');
    expect(_search, findsNothing);

    // Opened again, the search is empty and the list short.
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.text('Show more providers'), findsOneWidget);
  });

  testWidgets('the model menu narrows a long list by every word', (
    tester,
  ) async {
    final ref = await _open(tester);
    final field = find.byKey(const Key('model-field'));
    expect(
      find.descendant(of: field, matching: find.text('gpt-4o')),
      findsOneWidget,
    );
    await tester.tap(field);
    await tester.pumpAndSettle();
    final entries = find.byType(MenuItemButton);
    expect(entries, findsNWidgets(4));
    expect(
      tester.getSize(_panelOf(entries.first)).width,
      closeTo(tester.getSize(field).width, 1),
    );

    await tester.enterText(_search, '70B llama');
    await tester.pumpAndSettle();
    expect(entries, findsOneWidget);

    await tester.enterText(_search, 'mini');
    await tester.pumpAndSettle();
    expect(entries, findsNWidgets(2));
    await tester.tap(find.widgetWithText(MenuItemButton, 'o3-mini'));
    await tester.pumpAndSettle();
    expect(ref.read(selectedModelProvider), 'o3-mini');
    expect(entries, findsNothing);

    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.enterText(_search, 'claude');
    await tester.pumpAndSettle();
    expect(find.text('No model matches'), findsOneWidget);
  });

  testWidgets('the model menu opens around the chosen model, its search box '
      'in view', (tester) async {
    // Short enough for the settings to scroll behind the menu.
    final ref = await _open(
      tester,
      models: [for (var i = 0; i < 100; i++) 'model-${'$i'.padLeft(2, '0')}'],
      size: const Size(800, 900),
    );
    ref.read(selectedModelProvider.notifier).state = 'model-60';
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('model-field'));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    final before = tester.getTopLeft(field);
    await tester.tap(field);
    await tester.pumpAndSettle();
    Finder entry(String model) =>
        find.widgetWithText(MenuItemButton, model).hitTestable();
    expect(_search.hitTestable(), findsOneWidget);
    for (final model in ['model-58', 'model-60', 'model-62']) {
      expect(entry(model), findsOneWidget);
    }
    expect(entry('model-00'), findsNothing);
    expect(_tint(tester, 'model-60'), isNotNull);
    expect(_tint(tester, 'model-61'), isNull);
    expect(tester.getTopLeft(field), before);

    // Results start from the top, wherever the list was.
    await tester.enterText(_search, 'model');
    await tester.pumpAndSettle();
    expect(entry('model-00'), findsOneWidget);
    expect(entry('model-60'), findsNothing);
  });

  testWidgets('models show what they cost, where the provider says', (
    tester,
  ) async {
    final ref = await _open(tester);
    await mpa.ModelPrices.put(mpa.ApiBackend.venice, {
      'gpt-4o': const mpa.ModelPrice(input: 0.12, output: 0.36),
      'gpt-4o-mini': const mpa.ModelPrice(input: 0, output: 0),
    });
    addTearDown(mpa.ModelPrices.clear);
    ref.read(aiProviderProvider.notifier).state = 'venice';
    ref.read(availableModelsProvider.notifier).state = const AsyncValue.data(
      _models,
    );
    await tester.pumpAndSettle();
    expect(
      find.text(r'$0.12 in · $0.36 out per million tokens'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('model-field')));
    await tester.pumpAndSettle();
    Finder row(String model) => find.widgetWithText(MenuItemButton, model);
    Finder inRow(String model, String text) =>
        find.descendant(of: row(model), matching: find.text(text));
    expect(inRow('gpt-4o', r'$0.12 in · $0.36 out'), findsOneWidget);
    expect(inRow('gpt-4o-mini', 'Free'), findsOneWidget);
    expect(
      find.descendant(of: row('o3-mini'), matching: find.byType(Text)),
      findsOneWidget,
    );
  });
}
