import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:honyakuai/features/summaries/presentation/summaries_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/queue_backend.dart';
import '../helpers/texts.dart';

void main() {
  late AppDatabase db;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget view, {
    QueueBackend? backend,
  }) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.runAsync(() async {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      await db.seedBook('book');
      await db.seedChapter('book', 0, [('一。', 'One.'), ('二。', 'Two.')]);
      await db.seedChapter('book', 1, [('三。', 'Three.')]);
      final row = (await db.chapterTextAt('book', 0))!.paragraph(2)!.id;
      await db.summariesDao.setLine(row, 'Rin wins.', outdated: true);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          aiServiceProvider.overrideWith(
            (ref) => AIService(
              apiKey: 'k',
              provider: AIProvider.openai,
              model: 'm',
              backend: backend ?? QueueBackend([]),
            ),
          ),
        ],
        child: MaterialApp(home: Scaffold(body: view)),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await db.close();
    });
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openSummary(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Chapter actions'));
    await settle(tester);
    await tester.tap(find.text('Summary'));
    await settle(tester);
  }

  testWidgets("a chapter's summary is seen, corrected and deleted in Review", (
    tester,
  ) async {
    await pump(tester, const ReviewView(bookId: 'book'));
    await openSummary(tester);
    expect(find.text('Rin wins.'), findsOneWidget);
    expect(find.textContaining('May be outdated'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit').last);
    await settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey('summary-field')),
      'Kaito wins.',
    );
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Kaito wins.'), findsOneWidget);
    expect(find.textContaining('May be outdated'), findsNothing);

    // A tap on the line goes to its paragraph.
    await tester.tap(find.text('Kaito wins.'));
    await settle(tester);
    expect(find.text('Summary of chapter 1'), findsNothing);
    expect(tester.takeException(), isNull);

    await openSummary(tester);
    await tester.tap(find.byTooltip('Edit').last);
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.textContaining('has no summary'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('Book settings makes the missing summaries', (tester) async {
    await pump(
      tester,
      const SummariesTile(bookId: 'book'),
      backend: QueueBackend([
        mpa.ToolTurn(
          toolCalls: [
            mpa.ToolCall(
              id: 'c1',
              name: 'submit_summaries',
              arguments: const {
                'summaries': [
                  {'chapter': 2, 'paragraph': 1, 'line': 'Mio waits.'},
                ],
              },
            ),
          ],
        ),
      ]),
    );
    expect(find.textContaining('1 of 2 translated chapters'), findsOneWidget);
    await tester.tap(find.byKey(const Key('book-summaries')));
    await settle(tester);
    expect(find.text('Make 1 summary?'), findsOneWidget);
    await tester.tap(find.text('Make them'));
    await settle(tester);
    expect(find.text('2 of 2 translated chapters'), findsOneWidget);
    await unmount(tester);
  });
}
