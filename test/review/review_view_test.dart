import 'package:conversation_ui/conversation_ui.dart' show ChatConversationView;
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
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
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/review/domain/added_paragraphs.dart';
import 'package:honyakuai/features/review/domain/editor_tools.dart'
    show EditorMode;
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/review/presentation/review_providers.dart';
import 'package:honyakuai/features/review/presentation/review_view.dart';
import 'package:honyakuai/features/review/presentation/widgets/editor_chat_panel.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';

import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../helpers/queue_backend.dart';
import '../helpers/scene.dart';
import '../helpers/texts.dart';

typedef _Run = ({List<int> chapters, bool skipTranslated});

/// Notes the runs asked for instead of translating.
class _FakeRuns extends TranslationStateNotifier {
  _FakeRuns(Ref ref, this.runs)
    : super(ref: ref, progressTracker: TranslationProgressTracker());

  final List<_Run> runs;

  @override
  Future<void> startTranslation({
    required String epubPath,
    required String? yamlPath,
    required List<int> selectedChapterIndices,
    bool translateMetadata = true,
    List<TranslationBatch>? retry,
    bool allChapters = false,
    bool skipTranslated = false,
    bool automatic = false,
  }) async => runs.add((
    chapters: selectedChapterIndices,
    skipTranslated: skipTranslated,
  ));
}

/// A book of two translated chapters; the second paragraph kept its
/// Japanese.
Future<AppDatabase> seededDatabase() async {
  final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
  await db.seedBook('book');
  for (final (i, (title, lines)) in <(String, List<Line>)>[
    ('Prologue', [('一。', 'One.'), ('二です。', '二です。')]),
    ('Chapter 1', [('三。', 'Three.')]),
  ].indexed) {
    await db.seedChapter(
      'book',
      i,
      lines,
      title: title,
      issues: TranslationChecks.run(textOf(lines, chapterIndex: i).paragraphs),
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
  test('chapter names use translated chapter titles', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await db.seedBook('book');
    await db.seedChapter(
      'book',
      0,
      [('一。', 'One.')],
      title: 'プロローグ',
      translatedTitle: 'Prologue',
    );
    final second = await db.seedChapter('book', 1, [
      ('二。', null),
    ], title: '第1話');
    final repository = ReviewRepository(database: db);
    // Untranslated titles fall back to the original.
    expect((await repository.chapters('book')).map((c) => c.label), [
      'Chapter 1 · Prologue',
      'Chapter 2 · 第1話',
    ]);
    expect((await repository.chapter('book', 1)).label, 'Chapter 2 · 第1話');

    final updates = repository
        .watchChapters('book')
        .map((list) => list.map((c) => c.label).toList());
    final seen = expectLater(
      updates,
      emitsThrough(['Chapter 1 · Prologue', 'Chapter 2 · Episode 1']),
    );
    await db.chaptersDao.setTranslatedTitleByHand(second, 'Episode 1');
    await seen;
  });

  Future<void> pump(
    WidgetTester tester,
    Size size,
    AppDatabase db, {
    Widget view = const ReviewView(bookId: 'book'),
    QueueBackend? backend,
    List<_Run>? runs,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          if (runs != null)
            translationStateProvider.overrideWith(
              (ref) => _FakeRuns(ref, runs),
            ),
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'wide layout shows chapters, paragraphs and issues, without the assistant',
    (tester) async {
      final db = await tester.runAsync(seededDatabase);
      await pump(tester, const Size(1400, 900), db!);

      expect(find.text('2 of 2 chapters translated'), findsOneWidget);
      expect(find.text('c1.2'), findsOneWidget);
      expect(find.text('二です。'), findsNWidgets(2));
      expect(find.textContaining('Japanese'), findsWidgets);
      // The assistant has a tab of its own on the book screen.
      expect(find.text('Assistant'), findsNothing);
      expect(find.byTooltip('Open the assistant'), findsNothing);
      await unmount(tester, db);
    },
  );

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

    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Hello there',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.pump();
    expect(find.text('Hello there'), findsOneWidget);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('the task list of a longer job shows over the field', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 't',
            name: 'update_tasks',
            arguments: {
              'tasks': [
                {'task': 'Check chapter 1', 'status': 'done'},
                {'task': 'Check chapter 2', 'status': 'doing'},
              ],
            },
          ),
        ],
      ),
      mpa.ToolTurn(text: 'Half done.'),
    ]);
    await pump(
      tester,
      const Size(400, 800),
      db!,
      backend: backend,
      view: const EditorChatPanel(bookId: 'book'),
    );
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Check it',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 done · Check chapter 2'), findsOneWidget);
    expect(find.text('Check chapter 1'), findsNothing);
    await tester.tap(find.byKey(const Key('assistant-tasks')));
    await tester.pumpAndSettle();
    expect(find.text('Check chapter 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove the task list'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-tasks')), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('swiping a paragraph adds it to the assistant message', (
    tester,
  ) async {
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
    final row = find.byKey(const ValueKey(('add-swipe', 'c1.2')));
    final text = find.text('c1.2');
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
    expect(find.byKey(const ValueKey('added-c1.2')), findsOneWidget);
    expect(
      find.byTooltip('Goes with the next assistant message'),
      findsOneWidget,
    );

    // Swiping it again takes it out; once more puts it back.
    await tester.drag(row, const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-c1.2')), findsNothing);
    await tester.drag(row, const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-c1.2')), findsOneWidget);

    // Let the snack bar go, as it covers the composer here.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Better?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('added-c1.2')), findsNothing);
    expect(
      backend.requests.first.last.content,
      contains('[Paragraphs the user added: c1.2]\nc1.2\nJapanese: 二です。\n'),
    );
    await unmount(tester, db);
  });

  testWidgets('a right click on a translation opens the row menu', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    await tester.tap(find.text('One.'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Add note…'), findsOneWidget);
    expect(find.text('Join with previous'), findsNothing);
    // What the AI does goes through the chat.
    expect(find.text('Translate again'), findsNothing);
    await tester.tap(find.text('Add to chat'));
    await tester.pumpAndSettle();
    expect(find.text('Added c1.1 to the assistant message.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('a chat is found again among the recent ones by its title', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend(
      [mpa.ToolTurn(text: 'Because.')],
      texts: ['Haruka\'s pronoun'],
    );
    await pump(
      tester,
      const Size(360, 740),
      db!,
      backend: backend,
      view: const EditorChatPanel(bookId: 'book'),
    );
    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'why is this he?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await settle();
    expect(find.text('Because.'), findsOneWidget);
    // The meter is there now too, and all of it still fits.
    expect(find.byKey(const Key('context-meter')), findsOneWidget);

    await tester.tap(find.byTooltip('New conversation'));
    await settle();
    expect(find.text('Because.'), findsNothing);

    await tester.tap(find.byKey(const Key('recent-chats')));
    await settle();
    await tester.tap(find.text('Haruka\'s pronoun'));
    await settle();
    expect(find.text('Recent chats'), findsNothing);
    expect(find.text('Because.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('recent-chats')));
    await settle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle();
    expect(find.text('No chats about this book yet.'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle();
    expect(find.text('Because.'), findsNothing);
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

  testWidgets('a rejected edit can say why, and the model reads it', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c1',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.1',
              'lines': ['Number one.'],
            },
          ),
        ],
      ),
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
    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'Improve c1.1',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, 'Reject'));
    await tester.pumpAndSettle();
    expect(find.text('Why? (optional)'), findsOneWidget);
    await tester.tap(find.text('Too literal'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Too literal'),
      'Too literal; keep it short',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rejected: Too literal; keep it short'), findsOneWidget);
    final result = backend.requests.last.lastWhere((m) => m.toolCallId == 'c1');
    expect(result.content, contains('Too literal; keep it short'));
    await unmount(tester, db);
  });

  testWidgets('an edit passed over with a new message can be rejected', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c1',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.1',
              'lines': ['Number one.'],
            },
          ),
        ],
      ),
      mpa.ToolTurn(text: 'It means one.'),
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
    for (final text in ['Improve c1.1', 'What does it mean?']) {
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        text,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    expect(find.text('Not applied'), findsOneWidget);
    expect(find.text('Apply'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Reject'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Too literal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Too literal'));
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rejected: Too literal'), findsOneWidget);
    expect(find.text('Apply'), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('narrow layout uses a dropdown and no assistant button', (
    tester,
  ) async {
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

  testWidgets('J and K step through the notes from the keyboard', (
    tester,
  ) async {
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

  testWidgets(
    'on a phone the note arrows are in the bar over the chapter picker',
    (tester) async {
      final db = await tester.runAsync(seededDatabase);
      await pump(tester, const Size(390, 800), db!);

      final picker = tester.getCenter(find.byType(DropdownButton<int>)).dy;
      expect(
        tester.getCenter(find.byTooltip('Next note')).dy,
        lessThan(picker - 20),
      );
      // The line has one button beside the arrows, and stays one line.
      expect(find.text('Fix'), findsOneWidget);
      expect(
        tester.getCenter(find.byTooltip('Chapter actions')).dy,
        closeTo(picker, 2),
      );
      // No second title or paragraph count under the picker.
      expect(find.textContaining('paragraphs'), findsNothing);
      expect(tester.takeException(), isNull);
      await unmount(tester, db);
    },
  );

  testWidgets('a note can be added in Review, and shows as one slim line', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-note')));
    await tester.pumpAndSettle();
    expect(find.text('Add note to c1.1'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('review-note-field')),
      'Sounds stiff',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sounds stiff'), findsOneWidget);
    expect(find.text('1 flagged'), findsOneWidget);
    expect(
      tester
          .getSize(
            find
                .ancestor(
                  of: find.text('1 flagged'),
                  matching: find.byType(SizedBox),
                )
                .first,
          )
          .height,
      40,
    );
    final chapter = await tester.runAsync(
      () => ReviewRepository(database: db).chapter('book', 0),
    );
    expect(
      chapter!.issues.where(
        (i) => i.code == readerFlagCode && i.alias == 'c1.1',
      ),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });
  Future<String?> translationOf(
    WidgetTester tester,
    AppDatabase db,
    String alias,
  ) async {
    final chapter = await tester.runAsync(
      () => ReviewRepository(database: db).chapter('book', 0),
    );
    return chapter!.document.paragraphs
        .where((p) => p.alias == alias)
        .firstOrNull
        ?.translation;
  }

  Future<void> settleSave(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an edit by hand is saved, and Undo takes it back', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'One.'), 'Just one.');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settleSave(tester);

    expect(await translationOf(tester, db, 'c1.1'), 'Just one.');
    expect(find.text('Just one.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);

    await tester.tap(find.byTooltip('Undo: Edited c1.1'));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'c1.1'), 'One.');
    expect(find.text('One.'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets(
    'Translate in the chapter menu starts a run of the Translate tab',
    (tester) async {
      final db = await tester.runAsync(seededDatabase);
      final runs = <_Run>[];
      await pump(tester, const Size(390, 800), db!, runs: runs);
      await tester.tap(find.byTooltip('Chapter actions'));
      await tester.pumpAndSettle();
      expect(
        [
          for (final item in tester.widgetList<PopupMenuItem<String>>(
            find.byType(PopupMenuItem<String>),
          ))
            item.value,
        ],
        ['translate', 'summary', 'review'],
      );
      // Everything is translated, so it asks before replacing that.
      await tester.tap(find.text('Translate again…'));
      await tester.pumpAndSettle();
      expect(find.text('Translate chapter 1 again?'), findsOneWidget);
      expect(runs, isEmpty);
      await tester.tap(find.text('Translate again'));
      await settleSave(tester);
      expect(runs.single.chapters, [0]);
      expect(runs.single.skipTranslated, isFalse);
      await unmount(tester, db);
    },
  );

  testWidgets('a chapter with no translation starts at a tap', (tester) async {
    final db = await tester.runAsync(() async {
      final db = await seededDatabase();
      await db.seedChapter('book', 2, [('四。', null)], title: 'Chapter 2');
      return db;
    });
    final runs = <_Run>[];
    await pump(tester, const Size(1400, 900), db!, runs: runs);
    ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    ).read(selectedReviewChapterProvider('book').notifier).state = 2;
    await settleSave(tester);
    await tester.tap(find.text('Translate this chapter'));
    await settleSave(tester);
    expect(runs.single.chapters, [2]);
    expect(runs.single.skipTranslated, isTrue);
    await unmount(tester, db);
  });

  testWidgets('Fix flagged asks the assistant for an edit of each passage', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = await seededDatabase();
      await flagPassages(ReviewRepository(database: db), 'book', const [
        SelectedPassage(ParagraphRef(1, 1), 'Three.'),
      ], note: 'odd');
      return db;
    });
    final backend = QueueBackend([
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'e1',
            name: 'edit_translation',
            arguments: {
              'from': 'c2.1',
              'lines': ['The third.'],
            },
          ),
        ],
      ),
    ]);
    await pump(tester, const Size(390, 800), db!, backend: backend);
    await tester.tap(find.byKey(const ValueKey('review-fix-flagged')));
    await settleSave(tester);
    // The whole book: what the checks found and what was flagged by hand.
    final asked = backend.requests.first.last.content;
    expect(asked, contains('- c1.2: '));
    expect(asked, contains('- c2.1: The reader flagged it ("Three.")'));
    final chat = ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    ).read(editorChatProvider('book'))!;
    expect(chat.mode, EditorMode.edit);
    // Nothing changes before it is approved.
    expect(chat.pendingProposals, hasLength(1));
    final chapter = await tester.runAsync(
      () => ReviewRepository(database: db).chapter('book', 1),
    );
    expect(chapter!.document.paragraphs.single.translation, 'Three.');

    // A second tap leaves the waiting edit alone.
    await tester.tap(find.byKey(const ValueKey('review-fix-flagged')));
    await tester.pump();
    expect(
      find.text('Decide on the edits waiting in the chat first.'),
      findsOneWidget,
    );
    expect(backend.requests, hasLength(1));
    chat.cancel();
    await tester.pumpAndSettle(const Duration(seconds: 4));
    await settleSave(tester);
    await unmount(tester, db);
  });

  testWidgets('a chapter is checked by the glossary of now as it opens', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = await seededDatabase();
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '三郎',
          preferredEn: 'Saburo',
          aliases: const [],
          updatedAt: DateTime(2026),
        ),
      );
      await db.seedChapter('book', 2, [
        ('三郎が来た。', 'Mitsuro came.'),
      ], title: 'Chapter 2');
      return db;
    });
    await pump(tester, const Size(390, 800), db!);
    ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    ).read(selectedReviewChapterProvider('book').notifier).state = 2;
    await settleSave(tester);
    await settleSave(tester);
    expect(find.textContaining('Saburo'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('tapping a paragraph named in the chat shows it', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(text: 'Look at `c1.1` first, then c9.9.'),
    ]);
    final container = ValueNotifier<ProviderContainer?>(null);
    await pump(
      tester,
      const Size(900, 900),
      db!,
      backend: backend,
      view: Builder(
        builder: (context) {
          container.value = ProviderScope.containerOf(context);
          return const EditorChatPanel(bookId: 'book');
        },
      ),
    );
    container.value!
        .read(addedParagraphsProvider('book').notifier)
        .state = const [
      AddedParagraph(chapterIndex: 0, number: 2, words: '二'),
      AddedParagraph(chapterIndex: 1, number: 1),
    ];
    await tester.pump();

    Future<void> settle() async {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
    }

    /// Taps [words] in an answer, whose text can be selected.
    Future<void> tapWords(String words) async {
      final state = tester
          .stateList<EditableTextState>(find.byType(EditableText))
          .firstWhere((s) => s.textEditingValue.text.contains(words));
      final at = state.textEditingValue.text.indexOf(words);
      final box = state.renderEditable
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + words.length),
          )
          .first;
      await tester.tapAt(
        state.renderEditable.localToGlobal(box.toRect().center),
      );
    }

    // A chip shows what goes along before it is sent.
    await tester.tap(find.byKey(const ValueKey('added-c1.2')));
    await settle();
    expect(find.text('Selected: 二'), findsOneWidget);
    await tester.tapAt(const Offset(450, 40));
    await settle();

    await tester.enterText(
      find.byKey(const Key('conversation-composer-field')),
      'What is wrong here?',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('conversation-composer-submit')));
    await settle();

    // So does the sent message, for all of them.
    await tester.tap(find.byKey(const ValueKey('sent-paragraphs')));
    await settle();
    expect(find.text('Three.'), findsOneWidget);
    expect(find.text('Selected: 二'), findsOneWidget);
    await tester.tapAt(const Offset(450, 40));
    await settle();
    expect(find.text('Three.'), findsNothing);

    await tapWords('c9.9');
    await settle();
    expect(find.text('c9.9 is not in the book.'), findsOneWidget);
    expect(find.text('Open in Review'), findsNothing);
    await tester.tapAt(const Offset(450, 40));
    await settle();

    await tapWords('c1.1');
    await settle();
    expect(find.text('一。'), findsOneWidget);
    expect(find.text('One.'), findsOneWidget);
    await tester.tap(find.text('Open in Review'));
    await settle();
    expect(find.text('One.'), findsNothing);
    expect(container.value!.read(reviewFocusProvider('book')), ['c1.1']);
    expect(container.value!.read(mainTabRequestProvider), 1);
    await unmount(tester, db);
  });

  testWidgets('a suggested title is taken with a tap', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await tester.runAsync(() async {
      final chapter = await db!.chaptersDao.getChapterByBookAndIndex('book', 0);
      await db.chaptersDao.updateTranslatedTitle(chapter!.id, 'Alarm Clock');
      await db.chaptersDao.suggestTitle(chapter.id, 'Awakening');
    });
    await pump(tester, const Size(390, 800), db!);

    final bar = find.byKey(const Key('title-suggestion'));
    expect(bar, findsOneWidget);
    // Beside the title it has now.
    for (final text in ['Now: Alarm Clock', 'Suggested: Awakening']) {
      expect(
        find.descendant(of: bar, matching: find.text(text, findRichText: true)),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const Key('title-suggestion-use')));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('title-suggestion')), findsNothing);
    final chapter = await tester.runAsync(
      () => db.chaptersDao.getChapterByBookAndIndex('book', 0),
    );
    expect(chapter!.translatedTitle, 'Awakening');
    expect(chapter.suggestedTitle, isNull);
    await unmount(tester, db);
  });

  testWidgets('misaligned translations are moved from their note', (
    tester,
  ) async {
    // Paragraph 5 was skipped.
    final lines = [
      for (final (i, line) in sceneLines.indexed)
        (
          line.$1,
          i < 4 || i == sceneLines.length - 1 ? line.$2 : sceneLines[i + 1].$2,
        ),
    ];
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book');
      await db.seedChapter(
        'book',
        0,
        lines,
        issues: TranslationChecks.run(textOf(lines).paragraphs),
      );
      return db;
    });
    await pump(tester, const Size(1000, 2400), db!);

    await tester.tap(find.text('Move…'));
    await tester.pumpAndSettle();
    expect(find.text('Move translations from c1.5'), findsOneWidget);
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final moved = await tester.runAsync(() => db.translationsOf('book', 0));
    expect(moved![4], '');
    expect(moved[5], sceneLines[5].$2);
    expect(moved[28], sceneLines[28].$2);
    expect(find.text('Move…'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('joined paragraphs can be split again', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-fix-lines')));
    await tester.pumpAndSettle();
    // A chapter's first paragraph has none before it.
    expect(find.text('Join with previous'), findsNothing);
    expect(find.text('Split joined lines'), findsNothing);
    expect(find.text('Move translations up or down…'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // The second row's text shows as source and translation.
    await tester.tap(find.text('二です。').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-fix-lines')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-join-previous')));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'c1.1'), 'One. 二です。');
    expect(find.text('c1.2'), findsNothing);

    // The message over the first row goes by itself.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One. 二です。'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-fix-lines')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-split')));
    await settleSave(tester);
    expect(await translationOf(tester, db, 'c1.1'), 'One.');
    expect(await translationOf(tester, db, 'c1.2'), '二です。');
    expect(find.text('c1.2'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('every paragraph selected in the reader is marked', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    final context = tester.element(find.byType(ReviewView));
    final color = Theme.of(context).colorScheme.primaryContainer;
    final marked = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).color == color &&
          (w.decoration! as BoxDecoration).border != null,
    );
    expect(marked, findsNothing);
    ProviderScope.containerOf(
      context,
    ).read(reviewFocusProvider('book').notifier).state = [
      'c1.1',
      'c1.2',
    ];
    await tester.pumpAndSettle();
    expect(marked, findsNWidgets(2));
    await unmount(tester, db);
  });

  testWidgets('an edit asked about has an Apply button, and scrolling up '
      'keeps the space below the message', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([
      mpa.ToolTurn(
        text: [for (var i = 0; i < 40; i++) 'Point $i.'].join('\n\n'),
      ),
      mpa.ToolTurn(
        toolCalls: [
          mpa.ToolCall(
            id: 'c1',
            name: 'edit_translation',
            arguments: {
              'from': 'c1.1',
              'lines': ['Number one.'],
            },
          ),
        ],
      ),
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
      await tester.enterText(
        find.byKey(const Key('conversation-composer-field')),
        text,
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('conversation-composer-submit')));
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();
      }
    }

    await send('Tell me about it');
    await send('Improve c1.1');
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
    expect(await translationOf(tester, db, 'c1.1'), 'Number one.');
    expect(find.text('Approved'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('tapping elsewhere in the edit box keeps the keyboard up', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    final box = find.widgetWithText(TextField, 'One.');
    await tester.tap(box);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.testTextInput.isVisible, isTrue);

    // Any hide, even one a show follows at once, is the keyboard flickering.
    tester.testTextInput.log.clear();
    for (final x in [14.0, 40.0]) {
      await tester.tapAt(tester.getTopLeft(box) + Offset(x, 20));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
    }
    final calls = tester.testTextInput.log.map((call) => call.method);
    expect(calls, isNot(contains('TextInput.hide')));
    expect(calls, isNot(contains('TextInput.clearClient')));
    expect(tester.testTextInput.isVisible, isTrue);
    await unmount(tester, db);
  });

  testWidgets('J and K are letters while a paragraph is edited', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);

    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextField, 'One.'));
    await tester.pumpAndSettle();
    // Left unhandled, the key goes on to the text field as typing.
    expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyJ), isFalse);
    await tester.pumpAndSettle();
    expect(find.text('1 note'), findsOneWidget);

    // Once the edit is closed they step through the notes again, also after
    // a click on a label, whose text can be selected but not typed in.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('c1.1'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    expect(find.text('Note 1 of 1'), findsOneWidget);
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

    expect(await translationOf(tester, db, 'c1.1'), 'One.');
    expect(find.text('One.'), findsOneWidget);
    expect(find.text('Not this.'), findsNothing);
    await unmount(tester, db);
  });

  testWidgets('a check issue ignored stays away', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    Future<List<TranslationIssue>> issues() async => (await tester.runAsync(
      () => ReviewRepository(database: db).chapter('book', 0),
    ))!.issues;
    final before = await issues();
    expect(before.where((i) => i.alias == 'c1.2'), isNotEmpty);

    await tester.tap(find.byTooltip('Ignore: not a real problem').first);
    await settleSave(tester);

    expect((await issues()).where((i) => i.alias == 'c1.2'), isEmpty);
    await unmount(tester, db);
  });

  testWidgets('a note can be dismissed', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-note')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('review-note-field')),
      'Sounds stiff',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await settleSave(tester);
    expect(find.text('Sounds stiff'), findsOneWidget);

    await tester.tap(find.byTooltip('Dismiss'));
    await settleSave(tester);

    expect(find.text('Sounds stiff'), findsNothing);
    final chapter = await tester.runAsync(
      () => ReviewRepository(database: db).chapter('book', 0),
    );
    expect(chapter!.issues.where((i) => i.code == readerFlagCode), isEmpty);
    await unmount(tester, db);
  });

  testWidgets('words selected in the Japanese go to the chat', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);

    final source = find.byKey(const ValueKey(('review-source', 'c1.1')));
    await tester.longPressAt(tester.getTopLeft(source) + const Offset(6, 10));
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsOneWidget);
    // The English editor did not open.
    expect(find.byKey(const ValueKey('review-note')), findsNothing);

    await tester.tap(find.text('Add to chat'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    );
    final added = container.read(addedParagraphsProvider('book')).single;
    expect((added.alias, added.words), ('c1.1', '一。'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await unmount(tester, db);
  });

  testWidgets('the chat is told which of several same words were selected', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final db = await tester.runAsync(() async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      await db.seedBook('book');
      await db.seedChapter('book', 0, [('彼は彼に会った。', 'He met him.')]);
      return db;
    });
    await pump(tester, const Size(390, 800), db!);
    final text = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.byKey(const ValueKey(('review-source', 'c1.1'))),
        matching: find.byType(RichText),
      ),
    );
    Offset at(int offset) => text.localToGlobal(
      text.getOffsetForCaret(TextPosition(offset: offset), Rect.zero) +
          const Offset(0, 8),
    );
    // The second 彼, dragged over with the mouse.
    final mouse = await tester.startGesture(
      at(2),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    await mouse.moveTo(at(3));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    await tester.tapAt(
      at(2) + const Offset(3, 0),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to chat'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    );
    final added = container.read(addedParagraphsProvider('book')).single;
    expect(added.words, '彼');
    expect(added.place?.marked, '彼は⟪彼⟫に会った。');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await unmount(tester, db);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('the edit mode has only what is done by hand', (tester) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    final buttons = tester
        .widgetList<Text>(
          find.descendant(
            of: find.bySubtype<ButtonStyleButton>(),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        // The bar over the chapter has one of its own.
        .where((label) => label != 'Fix');
    expect(buttons, ['Add note', 'Fix lines…', 'Cancel', 'Save']);
    await unmount(tester, db);
  });

  testWidgets('the chapter menu has the assistant review the chapter', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    final backend = QueueBackend([mpa.ToolTurn(text: 'All fine.')]);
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
    // Nothing floats over the message box.
    expect(find.text('Review this chapter'), findsNothing);
    await tester.tap(find.byTooltip('Chapter actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review this chapter'));
    await settleSave(tester);
    expect(
      backend.requests.first.last.content,
      contains('Review chapter 1 against the original'),
    );
    expect(find.text('All fine.'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ReviewView)),
    );
    expect(container.read(mainTabRequestProvider), assistantTabIndex);
    await unmount(tester, db);
  });

  testWidgets('the arrows go on while a paragraph is being edited', (
    tester,
  ) async {
    final db = await tester.runAsync(() async {
      final db = await seededDatabase();
      await flagPassages(ReviewRepository(database: db), 'book', const [
        SelectedPassage(ParagraphRef(0, 1), 'One.'),
        SelectedPassage(ParagraphRef(1, 1), 'Three.'),
      ], note: 'odd');
      return db;
    });
    await pump(tester, const Size(1400, 900), db!);
    expect(find.text('2 passages flagged while reading'), findsOneWidget);
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    final next = find.byTooltip('Next note');
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Note 1 of 2'), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Note 2 of 2'), findsOneWidget);
    // On to the next chapter.
    await tester.tap(next);
    await settleSave(tester);
    expect(find.text('Note 1 of 1'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('on a phone the chapter list opens over the whole width', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    final item = find.ancestor(
      of: find.text('Chapter 2 · Chapter 1').last,
      matching: find.byType(DropdownMenuItem<int>),
    );
    final row = tester.getSize(item.first);
    expect(row.width, greaterThan(300));
    expect(row.height, greaterThanOrEqualTo(56));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Chapter 2 · Chapter 1').last);
    await settleSave(tester);
    expect(find.text('Three.'), findsOneWidget);
    await unmount(tester, db);
  });

  testWidgets('swiping over the Japanese still adds the paragraph', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(390, 800), db!);
    final source = find.byKey(const ValueKey(('review-source', 'c1.2')));
    await tester.dragFrom(
      tester.getTopLeft(source) + const Offset(10, 10),
      const Offset(250, 0),
    );
    await tester.pumpAndSettle();
    expect(
      find.byTooltip('Goes with the next assistant message'),
      findsOneWidget,
    );
    // Tapping the English still opens the editor.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('One.'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-note')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  });

  testWidgets('a mouse drag selects the Japanese instead of swiping', (
    tester,
  ) async {
    final db = await tester.runAsync(seededDatabase);
    await pump(tester, const Size(1400, 900), db!);
    final source = find.byKey(const ValueKey(('review-source', 'c1.2')));
    final start = tester.getTopLeft(source) + const Offset(2, 8);
    final gesture = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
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
    expect(
      region.contextMenuButtonItems.map((i) => i.type),
      contains(ContextMenuButtonType.copy),
    );
    expect(
      find.byTooltip('Goes with the next assistant message'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await unmount(tester, db);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
