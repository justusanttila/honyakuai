import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';
import 'package:honyakuai/features/translation/presentation/widgets/context_meter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpBar(
    WidgetTester tester, {
    ContextUsage? translation,
    ContextUsage? assistant,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          translationContextUsageProvider(
            'book',
          ).overrideWith((ref) => Stream.value(translation)),
          assistantContextUsageProvider(
            'book',
          ).overrideWith((ref) => Stream.value(assistant)),
        ],
        child: MaterialApp(
          home: DefaultTabController(
            length: 3,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Book'),
                actions: const [BookContextMeterButton(bookId: 'book')],
                bottom: const TabBar(
                  tabs: [
                    Tab(text: 'Translate'),
                    Tab(text: 'Review'),
                    Tab(text: 'Assistant'),
                  ],
                ),
              ),
              body: const TabBarView(
                children: [SizedBox(), SizedBox(), SizedBox()],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('nothing shows before any conversation', (tester) async {
    await pumpBar(tester);
    expect(find.byKey(const Key('context-meter')), findsNothing);
  });

  testWidgets('the ring follows the tab and opens the details', (tester) async {
    await pumpBar(
      tester,
      translation: const ContextUsage(
        used: 45000,
        limit: 128000,
        reported: true,
        cacheRead: 40000,
        remembered: 9,
        dropped: 14,
        firstRemembered: 12,
        lastRemembered: 20,
      ),
      assistant: const ContextUsage(used: 6000, limit: 128000, remembered: 3),
    );
    IconButton button() =>
        tester.widget<IconButton>(find.byKey(const Key('context-meter')));
    expect(button().tooltip, 'Translation context: 45k of 128k (35%)');

    await tester.tap(find.text('Assistant'));
    await tester.pumpAndSettle();
    expect(button().tooltip, 'Assistant context: 6.0k of 128k (5%)');

    await tester.tap(find.byKey(const Key('context-meter')));
    await tester.pumpAndSettle();
    expect(find.text('Context'), findsOneWidget);
    expect(find.textContaining('still sees 9 batches (12–20)'), findsOneWidget);
    expect(find.textContaining('down to about 77k'), findsOneWidget);
    expect(find.textContaining('14 batches dropped'), findsOneWidget);
    expect(find.textContaining('read from the prompt cache'), findsOneWidget);
    expect(find.text('6.0k of 128k (5%)'), findsOneWidget);
  });
}
