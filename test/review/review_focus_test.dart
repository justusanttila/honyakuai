import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'review_view_test.dart' show unmount;

/// One batch of [count] paragraphs, each long enough to wrap over
/// several lines, so rows are far taller than any fixed guess.
Future<AppDatabase> longBatchDatabase(int count) async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db
      .into(db.books)
      .insert(
        BooksCompanion.insert(
          id: 'book',
          title: 'Book',
          language: 'ja',
          createdAt: DateTime(2026),
          lastAccessedAt: DateTime(2026),
        ),
      );
  final source = [
    for (var i = 1; i <= count; i++)
      '段落$iです。${'長い文章が続きます。' * (i % 3 == 0 ? 12 : 4)}',
  ].join('\n');
  final translated = [
    for (var i = 1; i <= count; i++)
      'Paragraph $i. ${'The sentence goes on for quite a while. ' * (i % 3 == 0 ? 10 : 3)}',
  ].join('\n');
  final id = await db.batchesDao.insertBatch(
    BatchesCompanion.insert(
      bookId: 'book',
      batchIndex: 1,
      batchType: 'content',
      originalText: '<p>x</p>',
      translatedText: '',
    ),
  );
  await db.batchesDao.saveReviewedTranslation(
    id,
    translatedText: '<p>x</p>',
    sourceMarkdown: BatchDocument.encodePages([source]),
    translatedMarkdown: BatchDocument.encodePages([translated]),
    reviewStatus: ReviewStatus.fromIssues(const []),
    issues: TranslationIssue.encodeList(const []),
    isTranslated: true,
    chapterTitles: '["Chapter"]',
  );
  return db;
}

void main() {
  for (final (size, label) in [
    (const Size(400, 800), 'phone'),
    (const Size(1400, 900), 'wide'),
  ]) {
    for (final target in [5, 47, 90, 118]) {
      testWidgets('opening b1.$target from the reader shows it ($label)', (
        tester,
      ) async {
        final db = (await tester.runAsync(() => longBatchDatabase(120)))!;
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
        container.read(selectedReviewBatchProvider('book').notifier).state = 1;
        container.read(reviewFocusProvider('book').notifier).state = [
          'b1.$target',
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
        final top = tester.getTopLeft(find.text('b1.$target')).dy;
        expect(top, greaterThan(0));
        // Near the top, unless the list ends before it can go that far.
        expect(top, lessThan(target > 110 ? size.height : size.height * 0.35));
        expect(tester.getBottomLeft(row).dy, lessThanOrEqualTo(size.height));

        // The assistant is told what is open and on screen.
        final where = container.read(reviewPositionProvider('book'))!;
        expect(where.batchIndex, 1);
        expect(where.label, 'Batch 1 · Chapter');
        expect(where.paragraphCount, 120);
        expect(where.selected, 'b1.$target');
        final first = BatchDocument.parseAlias(where.firstVisible!)!.$2;
        final last = BatchDocument.parseAlias(where.lastVisible!)!.$2;
        expect(first, lessThanOrEqualTo(target));
        expect(last, greaterThanOrEqualTo(target));
        await unmount(tester, db);
      });
    }
  }
}
