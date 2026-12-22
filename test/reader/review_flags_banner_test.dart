import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reader_view_test.dart' show readerDatabase;

void main() {
  testWidgets('Review & edit lists passages flagged while reading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = (await tester.runAsync(readerDatabase))!;
    addTearDown(db.close);
    await tester.runAsync(
      () => flagPassages(ReviewRepository(database: db), 'book', const [
        SelectedPassage(ParagraphRef(0, 3), 'Paragraph 3'),
      ], note: 'odd wording'),
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ReviewView(bookId: 'book')),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 passage flagged while reading'), findsOneWidget);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('“Paragraph 3”'), findsOneWidget);
    // In the sheet, and on the paragraph's note in the list behind it.
    expect(find.text('odd wording'), findsNWidgets(2));

    // The note can be edited.
    await tester.tap(find.byTooltip('Edit note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'name is wrong');
    await tester.tap(find.text('Save'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.text('name is wrong'), findsNWidgets(2));
    expect(find.text('odd wording'), findsNothing);

    // Opening it selects its chapter.
    await tester.tap(find.text('“Paragraph 3”'));
    await tester.pumpAndSettle();
    expect(find.text('c1.3'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  });
}
