import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/features/translation/presentation/widgets/syosetu_import_dialog.dart';

void main() {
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

    expect(find.text('Import from Syosetu'), findsOneWidget);
    // The link, and how many episodes to take (the first 10 by default).
    expect(find.byType(TextField), findsNWidgets(2));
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
  });
}
