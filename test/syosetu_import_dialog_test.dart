import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/translation/presentation/widgets/syosetu_import_dialog.dart';

void main() {
  // The scope's Drift streams close on a zero timer when the tree goes;
  // unmounting inside the test lets that timer run before it ends.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration.zero);
  }

  testWidgets('dialog offers a link field, saved-page option and Import', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyosetuImportDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Web novel'), findsOneWidget);
    // The link, how many chapters to take (the first 10 by default), and
    // the chapter to start at (1 unless chapters were read elsewhere).
    expect(find.byType(TextField), findsNWidgets(3));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('syosetu-start-chapter')))
          .controller!
          .text,
      '1',
    );
    expect(find.text('Only the first'), findsOneWidget);
    final limit = tester.widget<Checkbox>(
      find.byKey(const Key('syosetu-limit')),
    );
    expect(limit.value, isTrue);
    expect(find.widgetWithText(TextField, '10'), findsOneWidget);
    expect(find.text('Or use a saved page (.html)'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Import'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    await unmount(tester);
  });

  testWidgets('a novel picked in the search is filled in, not started', (
    tester,
  ) async {
    const link = 'https://ncode.syosetu.com/n0821go/';
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSyosetuImportDialog(context, link: link),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, link), findsOneWidget);
    // The options can still be set: nothing has started.
    expect(find.widgetWithText(FilledButton, 'Import'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(
      tester.widget<Checkbox>(find.byKey(const Key('syosetu-limit'))).onChanged,
      isNotNull,
    );
    await unmount(tester);
  });
}
