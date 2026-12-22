import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/chapter_status_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/features/translation/presentation/widgets/action_buttons_widget.dart';
import 'package:honyakuai/features/translation/presentation/widgets/phone_run_panel.dart';
import 'package:honyakuai/features/translation/presentation/widgets/progress_indicator_widget.dart';
import 'package:honyakuai/features/translation/presentation/widgets/translation_queue_panel.dart';
import 'package:honyakuai/features/translation/presentation/widgets/web_novel_import_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A run that is going on, set by hand.
class _Running extends TranslationStateNotifier {
  _Running(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker()) {
    state = const TranslationState.translating(
      current: 3,
      total: 12,
      currentChapter: '第四話　ギルドの受付嬢と、初めての依頼について',
      progressPercent: 25,
      elapsedTime: Duration.zero,
    );
  }
}

/// A queue whose items the test sets.
class _Queue extends TranslationQueueController {
  _Queue(super.ref, List<QueueItem> items) {
    state = TranslationQueueState(items: items);
  }
}

/// A web novel download that keeps going.
class _Imports extends WebNovelImports {
  _Imports(super.ref) {
    state = const [
      WebNovelImport(
        id: 1,
        label: 'https://ncode.syosetu.com/n1234ab/',
        name: 'My novel',
        loadsMore: true,
        progress: SyosetuImportProgress('episodes', 12, 40, 'Chapter 13'),
      ),
    ];
  }
}

void main() {
  const path = '/books/slime.html';
  final bookId = bookIdForPath(path);

  Future<void> pump(
    WidgetTester tester, {
    List<QueueItem> queue = const [],
    bool translating = true,
  }) async {
    // A small phone's Translate tab: what is left under the app bar, tabs
    // and system bars.
    tester.view.physicalSize = const Size(360, 470);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          translationStateProvider.overrideWith((ref) => _Running(ref)),
          translationQueueProvider.overrideWith((ref) => _Queue(ref, queue)),
          webNovelImportsProvider.overrideWith((ref) => _Imports(ref)),
          isTranslatingProvider.overrideWith((ref) => translating),
          generationActivityProvider.overrideWith(
            (ref) => GenerationActivity(
              phase: GenerationPhase.waiting,
              characters: 0,
              since: DateTime.now().subtract(const Duration(seconds: 25)),
            ),
          ),
          hasTranslatedChaptersProvider.overrideWith(
            (ref, id) => Stream.value(false),
          ),
          epubPathProvider.overrideWith((ref) => path),
          aiProviderProvider.overrideWith((ref) => AIProvider.fakeaiId),
          availableModelsProvider.overrideWith((ref) {
            final models = ModelsNotifier(ref);
            models.state = const AsyncValue.data(['fake']);
            return models;
          }),
          activeRunProvider.overrideWith(
            (ref) =>
                ActiveRun(bookId: bookId, epubPath: path, pendingChapters: {1}),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const WebNovelImportBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) => Column(
                      children: [
                        const Expanded(child: Placeholder()),
                        PhoneRunPanel(
                          availableHeight: constraints.maxHeight,
                          children: [
                            const ProgressIndicatorWidget(compact: true),
                            const SizedBox(height: 4),
                            const TranslationQueueLine(),
                            ActionButtonsWidget(
                              selectedChapters: ValueNotifier({7}),
                              selectedMetadata: ValueNotifier(false),
                              compact: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  ScrollPosition panelScroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.descendant(
          of: find.byKey(const Key('phone-run-panel')),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  testWidgets('a running translation fits its panel while chapters download', (
    tester,
  ) async {
    await pump(
      tester,
      queue: const [
        QueueItem(
          id: 'a',
          bookId: 'other',
          title: 'Other',
          status: QueueItemStatus.done,
        ),
      ],
    );
    expect(find.byKey(const Key('web-novel-import-bar')), findsOneWidget);
    expect(find.byKey(const Key('compact-run-card')), findsOneWidget);
    expect(find.text('Add to queue'), findsOneWidget);
    expect(panelScroll(tester).maxScrollExtent, 0);
    // The chapter list keeps room above the panel.
    expect(tester.getSize(find.byType(Placeholder)).height, greaterThan(100));
  });

  testWidgets('the queue line says nothing comes after a run started by hand', (
    tester,
  ) async {
    await pump(
      tester,
      queue: const [
        QueueItem(
          id: 'a',
          bookId: 'other',
          title: 'Other',
          status: QueueItemStatus.done,
        ),
      ],
    );
    expect(find.text('Queue: nothing after this run'), findsOneWidget);
    expect(find.text('Queue: all books have run'), findsNothing);
  });

  testWidgets('the queue line says all have run when nothing is going on', (
    tester,
  ) async {
    await pump(
      tester,
      translating: false,
      queue: const [
        QueueItem(
          id: 'a',
          bookId: 'other',
          title: 'Other',
          status: QueueItemStatus.done,
        ),
      ],
    );
    expect(find.text('Queue: all books have run'), findsOneWidget);
  });

  test('the panel leaves the chapter list room on any phone', () {
    expect(PhoneRunPanel.maxHeightFor(600), 420);
    expect(PhoneRunPanel.maxHeightFor(300), 150);
  });
}
