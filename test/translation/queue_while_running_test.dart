import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/ai_service_provider.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/chapter_status_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_queue_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/action_buttons_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A run that is going on, set by hand.
class _Running extends TranslationStateNotifier {
  _Running(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker()) {
    state = const TranslationState.translating(
      current: 1,
      total: 5,
      currentChapter: 'Chapter 2',
      progressPercent: 20,
      elapsedTime: Duration.zero,
    );
  }
}

/// Remembers what was queued.
class _Queue extends TranslationQueueController {
  _Queue(super.ref);

  final added = <(String, List<int>?)>[];

  @override
  Future<void> add({
    required String bookId,
    List<int>? chapterIndices,
    bool translateMetadata = true,
    bool again = false,
    String? chapterLabel,
    bool first = false,
    bool automatic = false,
  }) async => added.add((bookId, chapterIndices));
}

void main() {
  const path = '/books/slime.html';
  final bookId = bookIdForPath(path);

  late _Queue queue;
  late ValueNotifier<Set<int>> selected;

  Future<void> pump(WidgetTester tester, {required ActiveRun run}) async {
    // A small phone: Stop and Add to queue share the bar's row.
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    selected = ValueNotifier(<int>{});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          translationStateProvider.overrideWith((ref) => _Running(ref)),
          translationQueueProvider.overrideWith((ref) => queue = _Queue(ref)),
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
          activeRunProvider.overrideWith((ref) => run),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: selected,
              builder: (context, _, _) => ActionButtonsWidget(
                selectedChapters: selected,
                compact: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('chapters of the book being translated can be queued', (
    tester,
  ) async {
    await pump(
      tester,
      run: ActiveRun(bookId: bookId, epubPath: path, pendingChapters: {1}),
    );
    // Nothing chosen: just Stop.
    expect(find.text('Stop translation'), findsOneWidget);
    expect(find.text('Add to queue'), findsNothing);

    selected.value = {7, 8};
    await tester.pump();
    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.text('Add to queue'));
    await tester.pump();
    expect(queue.added.single.$1, bookId);
    expect(queue.added.single.$2, [7, 8]);
    // The choice is cleared once queued.
    expect(selected.value, isEmpty);
    expect(find.text('Add to queue'), findsNothing);
  });

  testWidgets('another book running still offers only Add to queue', (
    tester,
  ) async {
    await pump(
      tester,
      run: ActiveRun(bookId: 'other', epubPath: '/books/other.html'),
    );
    selected.value = {3};
    await tester.pump();
    expect(find.text('Stop translation'), findsNothing);
    await tester.tap(find.text('Add to queue'));
    await tester.pump();
    expect(queue.added.single.$1, bookId);
    expect(queue.added.single.$2, [3]);
  });
}
