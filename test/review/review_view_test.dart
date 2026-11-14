import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';

import '../helpers/queue_backend.dart';

Future<AppDatabase> seededDatabase() async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.into(db.books).insert(BooksCompanion.insert(
        id: 'book',
        title: 'Book',
        language: 'ja',
        createdAt: DateTime(2026),
        lastAccessedAt: DateTime(2026),
      ));
  final pages = [
    ('<p>一。</p><p>二です。</p>', ['一。\n二です。'], ['One.\n二です。'], '["Prologue"]'),
    ('<p>三。</p>', ['三。'], ['Three.'], '["Chapter 1"]'),
  ];
  for (var i = 0; i < pages.length; i++) {
    final (html, source, translated, titles) = pages[i];
    final id = await db.batchesDao.insertBatch(BatchesCompanion.insert(
      bookId: 'book',
      batchIndex: i + 1,
      batchType: 'content',
      originalText: html,
      translatedText: '',
    ));
    final doc = BatchDocument(batchIndex: i + 1, sourcePages: source, translatedPages: translated);
    final issues = TranslationChecks.run(doc);
    await db.batchesDao.saveReviewedTranslation(
      id,
      translatedText: html,
      sourceMarkdown: BatchDocument.encodePages(source),
      translatedMarkdown: BatchDocument.encodePages(translated),
      reviewStatus: ReviewStatus.fromIssues(issues),
      issues: TranslationIssue.encodeList(issues),
      isTranslated: true,
      chapterTitles: titles,
    );
  }
  return db;
}

/// Takes the screen down before closing [db], so no query of the review
/// screen still runs against a closed native database (which crashed
/// flutter_tester when the test was torn down).
Future<void> closeAfterUnmount(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // Drift ends a cancelled stream query on a zero timer.
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(db.close);
}

void main() {
  Future<void> pump(WidgetTester tester, Size size, AppDatabase db) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        aiServiceProvider.overrideWith((ref) => AIService(
              apiKey: 'k',
              provider: AIProvider.openai,
              model: 'm',
              backend: QueueBackend([]),
            )),
      ],
      child: const MaterialApp(home: Scaffold(body: ReviewView(bookId: 'book'))),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('wide layout shows batches, paragraphs, issues and the assistant', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);

    expect(find.text('2 of 2 translated'), findsOneWidget);
    expect(find.text('b1.2'), findsOneWidget);
    expect(find.text('二です。'), findsNWidgets(2));
    expect(find.textContaining('Japanese'), findsWidgets);
    expect(find.text('Assistant'), findsOneWidget);
    expect(find.text('Discuss'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('conversation-composer-field')), 'Hello there');
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.pump();
    expect(find.text('Hello there'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await closeAfterUnmount(tester, db);
  });

  testWidgets('narrow layout uses a dropdown and a button for the assistant', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(420, 800), db!);

    expect(find.byType(DropdownButton<int>), findsOneWidget);
    expect(find.text('Assistant'), findsOneWidget);
    await closeAfterUnmount(tester, db);
  });
}
