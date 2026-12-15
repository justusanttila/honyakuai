import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/navigation/top_page.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/presentation/library_screen.dart';
import 'package:honyakuai/features/translation/presentation/providers/novel_search.dart';
import 'package:honyakuai/features/translation/presentation/widgets/novel_search_page.dart';
import 'package:honyakuai/features/translation/presentation/widgets/translation_queue_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved searches kept in memory.
class _Store implements NovelSearchStore {
  final searches = <String, Map<String, dynamic>>{
    's1': {
      'title': 'Slow-life farming',
      'updatedAt': '2026-12-01T10:00:00Z',
      'rounds': [
        {'request': 'farming'},
      ],
    },
    's2': {
      'title': 'Villainess revenge',
      'updatedAt': '2026-12-02T10:00:00Z',
      'rounds': [
        {'request': 'villainess'},
      ],
    },
  };

  @override
  Future<List<SavedNovelSearch>> list() async => [
    for (final e in searches.entries) SavedNovelSearch.fromData(e.key, e.value),
  ].nonNulls.toList();

  @override
  Future<Map<String, dynamic>?> load(String id) async => searches[id];

  @override
  Future<void> save(String id, Map<String, dynamic> data) async {
    searches[id] = data;
  }

  @override
  Future<void> delete(String id) async {
    searches.remove(id);
  }
}

void main() {
  Future<void> pump(WidgetTester tester, Size size, Widget home) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          novelSearchStoreProvider.overrideWithValue(_Store()),
        ],
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          navigatorObservers: [appTopPage],
          builder: (context, child) => QueueDockHost(child: child!),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('a wide window keeps the queue open at its side', (tester) async {
    await pump(tester, const Size(1400, 900), const LibraryScreen());
    expect(find.byKey(const Key('queue-dock')), findsNothing);

    await tester.tap(find.byTooltip('Translation queue'));
    await settle(tester);
    expect(find.byKey(const Key('queue-dock')), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    // It stays while moving to another page.
    await tester.tap(find.byTooltip('Settings').first);
    await settle(tester);
    expect(find.byKey(const Key('queue-dock')), findsOneWidget);

    await tester.tap(find.byKey(const Key('queue-dock-close')));
    await settle(tester);
    expect(find.byKey(const Key('queue-dock')), findsNothing);
    await unmount(tester);
  });

  testWidgets('a narrow window shows the queue in a sheet', (tester) async {
    await pump(tester, const Size(800, 900), const LibraryScreen());
    await tester.tap(find.byTooltip('Translation queue'));
    await settle(tester);
    expect(find.byKey(const Key('queue-dock')), findsNothing);
    expect(find.byType(TranslationQueuePanel), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a wide search screen keeps the saved searches beside the chat', (
    tester,
  ) async {
    await pump(tester, const Size(1400, 900), const NovelSearchPage());
    expect(find.text('Saved searches'), findsOneWidget);
    expect(find.text('Villainess revenge'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    // The button hides it, and it stays hidden.
    await tester.tap(find.byKey(const Key('saved-searches')));
    await settle(tester);
    expect(find.text('Villainess revenge'), findsNothing);
    await unmount(tester);
  });

  testWidgets('a narrow search screen lists saved searches in a sheet', (
    tester,
  ) async {
    await pump(tester, const Size(700, 900), const NovelSearchPage());
    expect(find.text('Villainess revenge'), findsNothing);
    await tester.tap(find.byKey(const Key('saved-searches')));
    await settle(tester);
    expect(find.text('Villainess revenge'), findsOneWidget);
    await unmount(tester);
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}
