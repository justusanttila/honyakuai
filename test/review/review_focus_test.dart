import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/paragraphs/domain/chapter_text.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';
import 'review_view_test.dart' show unmount;

/// A chapter of [count] paragraphs, each long enough to wrap over several
/// lines, so rows are far taller than any fixed guess.
Future<AppDatabase> longChapterDatabase(int count) async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book');
  await db.seedChapter('book', 0, [
    for (var i = 1; i <= count; i++)
      (
        '段落$iです。${'長い文章が続きます。' * (i % 3 == 0 ? 12 : 4)}',
        'Paragraph $i. '
            '${'The sentence goes on for quite a while. ' * (i % 3 == 0 ? 10 : 3)}',
      ),
  ], title: 'Chapter');
  return db;
}

void main() {
  for (final (size, label) in [
    (const Size(400, 800), 'phone'),
    (const Size(1400, 900), 'wide'),
  ]) {
    for (final target in [5, 47, 90, 118]) {
      testWidgets('opening c1.$target from the reader shows it ($label)', (
        tester,
      ) async {
        final db = (await tester.runAsync(() => longChapterDatabase(120)))!;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(db),
          ],
        );
        addTearDown(container.dispose);
        // What the reader's Review button sets before opening the tab.
        container.read(selectedReviewChapterProvider('book').notifier).state = 0;
        container.read(reviewFocusProvider('book').notifier).state = [
          'c1.$target',
        ];
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(body: ReviewView(bookId: 'book')),
            ),
          ),
        );
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pumpAndSettle();
        }

        final row = find.textContaining('Paragraph $target. ');
        expect(row, findsOneWidget);
        final top = tester.getTopLeft(find.text('c1.$target')).dy;
        expect(top, greaterThan(0));
        // Near the top, unless the list ends before it can go that far.
        expect(top, lessThan(target > 110 ? size.height : size.height * 0.35));
        expect(tester.getBottomLeft(row).dy, lessThanOrEqualTo(size.height));

        // The assistant is told what is open and on screen.
        final where = container.read(reviewPositionProvider('book'))!;
        expect(where.chapterIndex, 0);
        expect(where.label, 'Chapter 1 · Chapter');
        expect(where.paragraphCount, 120);
        expect(where.selected, 'c1.$target');
        final first = ChapterText.parseAlias(where.firstVisible!)!.number;
        final last = ChapterText.parseAlias(where.lastVisible!)!.number;
        expect(first, lessThanOrEqualTo(target));
        expect(last, greaterThanOrEqualTo(target));
        await unmount(tester, db);
      });
    }
  }
}
