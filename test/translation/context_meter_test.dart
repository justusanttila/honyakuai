import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/domain/session/context_usage.dart';
import 'package:honyakuai/features/translation/presentation/widgets/context_meter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester, {ContextUsage? assistant}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          assistantContextUsageProvider(
            'book',
          ).overrideWith((ref) => Stream.value(assistant)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Row(children: [AssistantContextMeterButton(bookId: 'book')]),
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

  testWidgets('the ring shows the Assistant chat and opens the details', (
    tester,
  ) async {
    await pumpBar(
      tester,
      assistant: const ContextUsage(
        used: 6000,
        limit: 128000,
        reported: true,
        cacheRead: 5000,
        remembered: 3,
        dropped: 2,
      ),
    );
    IconButton button() =>
        tester.widget<IconButton>(find.byKey(const Key('context-meter')));
    expect(button().tooltip, 'Context: 6.0k of 128k (5%)');

    await tester.tap(find.byKey(const Key('context-meter')));
    await tester.pumpAndSettle();
    expect(find.text('Context'), findsOneWidget);
    expect(find.text('6.0k of 128k (5%)'), findsOneWidget);
    expect(find.textContaining('the oldest messages (2 so far).'), findsOneWidget);
    expect(find.textContaining('read from the prompt cache'), findsOneWidget);
    expect(find.text('Translation'), findsNothing);
  });
}
