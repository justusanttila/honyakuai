import 'package:conversation_ui/conversation_ui.dart' show ChatConversationView;
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:honyakuai/features/review/presentation/widgets/editor_chat_panel.dart';

import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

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

/// Takes the screen down so drift ends the review screen's watched
/// queries, then closes the in-memory database on real time. Closing it
/// from the fake-async tear-down could leave sqlite open when the tester
/// process exits, which crashed flutter_tester on CI.
Future<void> unmount(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await db.close();
  });
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  test('batch names use translated chapter titles', () async {
    final db = await seededDatabase();
    addTearDown(db.close);
    final batches = await db.batchesDao.getBatchesByBook('book');
    for (final (i, title, translated) in [
      (0, 'プロローグ', 'Prologue'),
      (1, '第1話', ''),
    ]) {
      final chapter = await db.chaptersDao.insertChapter(
        ChaptersCompanion.insert(
          bookId: 'book',
          chapterIndex: i,
          title: title,
          translatedTitle: translated,
          htmlPrefix: '',
          htmlSuffix: '',
          sourceHref: 'ep$i',
          imageRefs: '[]',
        ),
      );
      await db.chapterBatchJunctionDao.insertJunction(
        ChapterBatchJunctionCompanion.insert(
          chapterId: chapter,
          batchId: batches[i].id,
          sequenceOrder: 0,
        ),
      );
    }
    final repository = ReviewRepository(database: db);
    // Untranslated titles fall back to the original.
    expect((await repository.batches('book')).map((b) => b.label), [
      'Batch 1 · Prologue',
      'Batch 2 · 第1話',
    ]);
    expect((await repository.batch('book', 2)).label, 'Batch 2 · 第1話');

    final updates = repository.watchBatches('book').map(
      (list) => list.map((b) => b.label).toList(),
    );
    final seen = expectLater(
      updates,
      emitsThrough(['Batch 1 · Prologue', 'Batch 2 · Episode 1']),
    );
    await db.chaptersDao.setTranslatedTitleByHand(
      (await db.chaptersDao.getChaptersByBook('book'))[1].id,
      'Episode 1',
    );
    await seen;
  });

  Future<void> pump(
    WidgetTester tester,
    Size size,
    AppDatabase db, {
    Widget view = const ReviewView(bookId: 'book'),
    QueueBackend? backend,
  }) async {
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
              backend: backend ?? QueueBackend([]),
            )),
      ],
      child: MaterialApp(home: Scaffold(body: view)),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  testWidgets('wide layout shows batches, paragraphs and issues, without the assistant', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);

    expect(find.text('2 of 2 translated'), findsOneWidget);
    expect(find.text('b1.2'), findsOneWidget);
    expect(find.text('二です。'), findsNWidgets(2));
    expect(find.textContaining('Japanese'), findsWidgets);
    // The assistant has a tab of its own on the book screen.
    expect(find.text('Assistant'), findsNothing);
    expect(find.byTooltip('Open the assistant'), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('the assistant panel takes a message', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(
      tester,
      const Size(900, 900),
      db!,
      view: const EditorChatPanel(bookId: 'book'),
    );
    // No title bar: the tab already names the assistant. Its controls
    // share one row.
    expect(find.text('Assistant'), findsNothing);
    expect(find.text('Discuss'), findsOneWidget);
    expect(find.byTooltip('New conversation'), findsOneWidget);
    expect(find.byKey(const Key('editor-auto-approve')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('conversation-composer-field')), 'Hello there');
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.pump();
    expect(find.text('Hello there'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('swiping a paragraph adds it to the assistant message', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([mpa.ToolTurn(text: 'Fine.')]);
    await pump(
      tester,
      const Size(1400, 900),
      db!,
      backend: backend,
      view: const Row(
        children: [
          Expanded(child: ReviewView(bookId: 'book')),
          SizedBox(width: 420, child: EditorChatPanel(bookId: 'book')),
        ],
      ),
    );
    final row = find.byKey(const ValueKey(('add-swipe', 'b1.2')));
    final text = find.text('b1.2');
    final start = tester.getTopLeft(text);
    // Slide slowly so it's the distance, not a flick, that counts.
    final gesture = await tester.startGesture(tester.getCenter(row));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    // However far the finger goes, the row only slides a short way.
    final slid = tester.getTopLeft(text).dx - start.dx;
    expect(slid, inInclusiveRange(48, 72));
    expect(find.byIcon(Icons.add_comment), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    // The row springs back and the paragraph waits as a chip.
    expect(tester.getTopLeft(text), start);
    expect(find.byKey(const ValueKey('added-b1.2')), findsOneWidget);
    expect(find.byTooltip('Goes with the next assistant message'), findsOneWidget);

    // Swiping it again takes it out; once more puts it back.
    await tester.drag(row, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-b1.2')), findsNothing);
    await tester.drag(row, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-b1.2')), findsOneWidget);

    // Let the snack bar go, as it covers the composer here.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('conversation-composer-field')), 'Better?');
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-b1.2')), findsNothing);
    expect(
      backend.requests.first.last.content,
      contains('[Paragraphs the user added: b1.2]\nb1.2\nJapanese: 二です。\n'),
    );
    await unmount(tester, db);
  });

  testWidgets('a right click on a translation opens the row menu', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    await tester.tap(find.text('One.'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Add note…'), findsOneWidget);
    expect(find.text('Join with previous'), findsNothing);
    await tester.tap(find.text('Add to the assistant message'));
    await tester.pumpAndSettle();
    expect(find.text('Added b1.1 to the assistant message.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('the assistant controls fit one row on a phone', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(
      tester,
      const Size(360, 740),
      db!,
      view: const EditorChatPanel(bookId: 'book'),
    );
    final toggle = find.byKey(const Key('editor-auto-approve'));
    final row = tester.getCenter(find.text('Discuss')).dy;
    expect(tester.getCenter(toggle).dy, row);
    expect(tester.getCenter(find.byTooltip('New conversation')).dy, row);

    // Auto-approve only applies in Edit mode.
    await tester.tap(find.text('Discuss'));
    await tester.pump();
    expect(tester.widget<IconButton>(toggle).onPressed, isNull);
    await tester.tap(find.text('Edit'));
    await tester.pump();
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.widget<IconButton>(toggle).isSelected, isTrue);
    await unmount(tester, db);
  });

  testWidgets('a rejected edit can say why, and the model reads it', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(toolCalls: [
        mpa.ToolCall(id: 'c1', name: 'edit_translation', arguments: {
          'from': 'b1.1',
          'lines': ['Number one.'],
        }),
      ]),
      mpa.ToolTurn(text: 'Understood.'),
    ]);
    await pump(
      tester,
      const Size(900, 900),
      db!,
      view: const EditorChatPanel(bookId: 'book'),
      backend: backend,
    );
    await tester.tap(find.text('Edit'));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('conversation-composer-field')), 'Improve b1.1');
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Why? (optional)'), findsOneWidget);
    await tester.tap(find.text('Too literal'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Too literal'), 'Too literal; keep it short');
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Rejected: Too literal; keep it short'), findsOneWidget);
    final result = backend.requests.last.lastWhere((m) => m.toolCallId == 'c1');
    expect(result.content, contains('Too literal; keep it short'));
    await unmount(tester, db);
  });

  testWidgets('narrow layout uses a dropdown and no assistant button', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(420, 800), db!);

    expect(find.byType(DropdownButton<int>), findsOneWidget);
    expect(find.text('Assistant'), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('arrows step to the paragraph with notes', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);

    expect(find.text('1 note'), findsOneWidget);
    await tester.tap(find.byTooltip('Next note'));
    await tester.pumpAndSettle();
    expect(find.text('Note 1 of 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Next note'));
    await tester.pump();
    expect(find.text('No more notes after this one.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    await unmount(tester, db);
  });

  testWidgets('J and K step through the notes from the keyboard', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);

    // A click on the review gives it the keyboard.
    await tester.tap(find.text('1 note'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    expect(find.text('Note 1 of 1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(find.text('No notes before this one.'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    await unmount(tester, db);
  });

  testWidgets('on a phone the batch picker and note arrows share one bar', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    final picker = tester.getCenter(find.byType(DropdownButton<int>)).dy;
    expect(tester.getCenter(find.byTooltip('Next note')).dy, closeTo(picker, 2));
    expect(tester.getCenter(find.byTooltip('Batch actions')).dy, closeTo(picker, 2));
    // No second title or paragraph count under the picker.
    expect(find.textContaining('paragraphs'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });

  testWidgets('a note can be added in Review, and shows as one slim line', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-note')));
    await tester.pumpAndSettle();
    expect(find.text('Add note to b1.1'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('review-note-field')), 'Sounds stiff');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Sounds stiff'), findsOneWidget);
    expect(find.text('1 flagged'), findsOneWidget);
    expect(
      tester.getSize(find.ancestor(of: find.text('1 flagged'), matching: find.byType(SizedBox)).first).height,
      40,
    );
    final batch = await tester.runAsync(() => ReviewRepository(database: db).batch('book', 1));
    expect(
      batch!.issues.where((i) => i.code == readerFlagCode && i.alias == 'b1.1'),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });
  Future<String?> translationOf(WidgetTester tester, AppDatabase db, String alias) async {
    final batch = await tester.runAsync(() => ReviewRepository(database: db).batch('book', 1));
    return batch!.document.paragraphs.where((p) => p.alias == alias).firstOrNull?.translation;
  }

  Future<void> settleSave(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }

  testWidgets('an edit by hand is saved, and Undo takes it back', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'One.'), 'Just one.');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleSave(tester);

    expect(await translationOf(tester, db, 'b1.1'), 'Just one.');
    expect(find.text('Just one.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);

    await tester.tap(find.byTooltip('Undo: Edited b1.1'));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'b1.1'), 'One.');
    expect(find.text('One.'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('joined paragraphs can be split again', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    expect(find.text('Split joined lines'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // The second row's text shows as source and translation.
    await tester.tap(find.text('二です。').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-join-previous')));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'b1.1'), 'One. 二です。');
    expect(find.text('b1.2'), findsNothing);

    // The message over the first row goes by itself.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One. 二です。'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-split')));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'b1.1'), 'One.');
    expect(await translationOf(tester, db, 'b1.2'), '二です。');
    expect(find.text('b1.2'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('every paragraph selected in the reader is marked', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    final context = tester.element(find.byType(ReviewView));
    final color = Theme.of(context).colorScheme.primaryContainer;
    final marked = find.byWidgetPredicate(
      (w) => w is Container && w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color == color &&
          (w.decoration! as BoxDecoration).border != null,
    );
    expect(marked, findsNothing);
    ProviderScope.containerOf(context)
        .read(reviewFocusProvider('book').notifier)
        .state = ['b1.1', 'b1.2'];
    await tester.pumpAndSettle();
    expect(marked, findsNWidgets(2));
    await unmount(tester, db);
  });

  testWidgets('an edit asked about has an Apply button, and scrolling up '
      'keeps the space below the message', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(text: [for (var i = 0; i < 40; i++) 'Point $i.'].join('\n\n')),
      mpa.ToolTurn(toolCalls: [
        mpa.ToolCall(id: 'c1', name: 'edit_translation', arguments: {
          'from': 'b1.1',
          'lines': ['Number one.'],
        }),
      ]),
      mpa.ToolTurn(text: 'It is shorter.'),
    ]);
    await pump(
      tester,
      const Size(400, 800),
      db!,
      view: const EditorChatPanel(bookId: 'book'),
      backend: backend,
    );
    await tester.tap(find.text('Edit'));
    await tester.pump();
    Future<void> send(String text) async {
      await tester.enterText(find.byKey(const Key('conversation-composer-field')), text);
      await tester.pump();
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pumpAndSettle();
      }
    }

    await send('Tell me about it');
    await send('Improve b1.1');
    await send('Why this edit?');
    final question = find.text('Why this edit?');
    final pinned = tester.getTopLeft(question).dy;
    expect(pinned, lessThan(160));

    // Up and back down: the message can go to the top again.
    final list = find.byType(ChatConversationView);
    await tester.drag(list, const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(question).dy, closeTo(pinned, 40));

    await tester.drag(list, const Offset(0, 250));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Apply'));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'b1.1'), 'Number one.');
    expect(find.text('Approved'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('Cancel leaves the paragraph as it was', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'One.'), 'Not this.');
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await settleSave(tester);

    expect(await translationOf(tester, db, 'b1.1'), 'One.');
    expect(find.text('One.'), findsOneWidget);
    expect(find.text('Not this.'), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('a check issue ignored stays away', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    Future<List<TranslationIssue>> issues() async =>
        (await tester.runAsync(() => ReviewRepository(database: db).batch('book', 1)))!.issues;
    final before = await issues();
    expect(before.where((i) => i.alias == 'b1.2'), isNotEmpty);

    await tester.tap(find.byTooltip('Ignore: not a real problem').first);
    await settleSave(tester);

    expect((await issues()).where((i) => i.alias == 'b1.2'), isEmpty);
    await unmount(tester, db);
  });

  testWidgets('a note can be dismissed', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-note')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('review-note-field')), 'Sounds stiff');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await settleSave(tester);
    expect(find.text('Sounds stiff'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await settleSave(tester);

    expect(find.text('Sounds stiff'), findsNothing);
    final batch = await tester.runAsync(() => ReviewRepository(database: db).batch('book', 1));
    expect(batch!.issues.where((i) => i.code == readerFlagCode), isEmpty);
    await unmount(tester, db);
  });

  testWidgets('the Japanese can be selected and explained on a phone', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    final source = find.byKey(const ValueKey(('review-source', 'b1.1')));
    expect(source, findsOneWidget);
    await tester.longPressAt(tester.getTopLeft(source) + const Offset(6, 10));
    await tester.pumpAndSettle();
    // Long-press selects the paragraph and offers Explain next to Copy.
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Explain'), findsOneWidget);
    // The English editor did not open.
    expect(find.byKey(const ValueKey('review-note')), findsNothing);

    await tester.tap(find.text('Explain'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    // The explain sheet opens on the selected Japanese.
    expect(find.byKey(const ValueKey('explain-source')), findsOneWidget);
    expect(find.text('“一。”'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });

  testWidgets('swiping over the Japanese still adds the paragraph', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    final source = find.byKey(const ValueKey(('review-source', 'b1.2')));
    await tester.dragFrom(
      tester.getTopLeft(source) + const Offset(10, 10),
      const Offset(250, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Goes with the next assistant message'), findsOneWidget);
    // Tapping the English still opens the editor.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-note')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });

  testWidgets('a mouse drag selects the Japanese instead of swiping', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    final source = find.byKey(const ValueKey(('review-source', 'b1.2')));
    final start = tester.getTopLeft(source) + const Offset(2, 8);
    final gesture = await tester.startGesture(start, kind: PointerDeviceKind.mouse);
    await tester.pump();
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(start + Offset(i * 8.0, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final region = tester.state<SelectableRegionState>(
      find.descendant(of: source, matching: find.byType(SelectableRegion)),
    );
    expect(region.contextMenuButtonItems.map((i) => i.type), contains(ContextMenuButtonType.copy));
    expect(find.byTooltip('Goes with the next assistant message'), findsNothing);
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
