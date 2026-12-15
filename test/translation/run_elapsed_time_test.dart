import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/progress_indicator_widget.dart';

class _Running extends TranslationStateNotifier {
  _Running(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker()) {
    state = const TranslationState.translating(
      current: 1,
      total: 4,
      currentChapter: 'Chapter 2',
      progressPercent: 25,
      elapsedTime: Duration.zero,
    );
  }
}

void main() {
  const path = '/books/slime.html';
  final bookId = bookIdForPath(path);

  testWidgets('elapsed time counts from the run start, also after leaving '
      'and reopening the page', (tester) async {
    final shown = ValueNotifier(true);
    final run = ActiveRun(
      bookId: bookId,
      epubPath: path,
      startedAt: DateTime.now().subtract(const Duration(minutes: 3)),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          translationStateProvider.overrideWith((ref) => _Running(ref)),
          isTranslatingProvider.overrideWith((ref) => true),
          generationActivityProvider.overrideWith((ref) => null),
          epubPathProvider.overrideWith((ref) => path),
          activeRunProvider.overrideWith((ref) => run),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ValueListenableBuilder<bool>(
                valueListenable: shown,
                builder: (context, show, _) => show
                    ? const ProgressIndicatorWidget()
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('3m '), findsOneWidget);

    // Leave the page and come back: the time carries on, not from 0.
    shown.value = false;
    await tester.pump();
    shown.value = true;
    await tester.pump();
    expect(find.textContaining('3m '), findsOneWidget);
    expect(find.text('0s'), findsNothing);

    shown.value = false;
    await tester.pump();
  });
}
