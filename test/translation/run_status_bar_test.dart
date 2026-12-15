import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/navigation/top_page.dart';
import 'package:honyakuai/features/ai/domain/services/ai_service.dart';
import 'package:honyakuai/features/books/presentation/book_navigation.dart';
import 'package:honyakuai/features/translation/domain/services/translation_progress_tracker.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/run_status_bar.dart';

/// A translation state the test sets by hand.
class _State extends TranslationStateNotifier {
  _State(Ref ref)
    : super(ref: ref, progressTracker: TranslationProgressTracker());

  void show(TranslationState next) => state = next;
}

/// Lets a page transition finish; pumpAndSettle would wait for ever on
/// the bar's running progress line.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

final _run = ActiveRun(bookId: 'b1', epubPath: '/b1.html', title: 'Slime');

void main() {
  group('runBarShows', () {
    bool shows({
      bool noRun = false,
      String? page,
      bool translateShown = false,
      bool keyboard = false,
    }) => runBarShows(
      run: noRun ? null : _run,
      topPage: page,
      translatePanelShown: translateShown,
      keyboardUp: keyboard,
    );

    test('shows on any page while a book is translated', () {
      expect(shows(), isTrue);
      expect(shows(page: BookRoutes.page('b1')), isTrue);
      expect(shows(page: BookRoutes.work('b2'), translateShown: true), isTrue);
    });

    test('stays away without a run, in the reader and with the keyboard', () {
      expect(shows(noRun: true), isFalse);
      expect(shows(page: BookRoutes.read('b2')), isFalse);
      expect(shows(keyboard: true), isFalse);
    });

    test('steps aside only on the running book\'s Translate tab', () {
      expect(shows(page: BookRoutes.work('b1'), translateShown: true), isFalse);
      expect(shows(page: BookRoutes.work('b1')), isTrue);
    });
  });

  late _State state;
  late ProviderContainer container;

  Future<void> pumpApp(WidgetTester tester, {required Widget home}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          translationStateProvider.overrideWith((ref) => state = _State(ref)),
          queuedBooksProvider.overrideWithValue(2),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return MaterialApp(
              navigatorKey: appNavigatorKey,
              navigatorObservers: [appTopPage],
              builder: (context, child) => RunBarHost(child: child!),
              home: home,
            );
          },
        ),
      ),
    );
    container.read(translationStateProvider);
  }

  testWidgets('the bar sums up the run and opens its book on tap', (
    tester,
  ) async {
    String? opened;
    await pumpApp(
      tester,
      home: Scaffold(body: RunStatusBar(onOpen: (id) => opened = id)),
    );
    // Nothing runs: no bar, and the page keeps its full height.
    expect(find.byKey(const Key('run-status-bar')), findsNothing);

    container.read(activeRunProvider.notifier).state = _run;
    state.show(
      const TranslationState.translating(
        current: 3,
        total: 12,
        currentChapter: 'Chapter 4',
        progressPercent: 25.4,
        elapsedTime: Duration.zero,
      ),
    );
    container
        .read(generationActivityProvider.notifier)
        .state = GenerationActivity(
      phase: GenerationPhase.writing,
      characters: 4200,
      since: DateTime.now(),
    );
    await tester.pump();

    // One in the page, one in the app's bottom bar.
    expect(find.byKey(const Key('run-status-bar')), findsNWidgets(2));
    expect(find.text('Translating Slime'), findsNWidgets(2));
    expect(
      find.text('3 of 12 batches · 25% · Writing 4.2k · 2 queued'),
      findsNWidgets(2),
    );

    await tester.tap(find.byKey(const Key('run-status-bar')).first);
    expect(opened, 'b1');
  });

  testWidgets('the app bar hides in the reader and comes back after it', (
    tester,
  ) async {
    await pumpApp(tester, home: const Scaffold(body: Text('Library')));
    container.read(activeRunProvider.notifier).state = _run;
    await tester.pump();
    expect(find.byKey(const Key('run-status-bar')), findsOneWidget);

    appNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: BookRoutes.read('b1')),
        builder: (_) => const Scaffold(body: Text('Reader')),
      ),
    );
    await _settle(tester);
    expect(find.text('Reader'), findsOneWidget);
    expect(find.byKey(const Key('run-status-bar')), findsNothing);

    // A sheet over a page leaves that page on top.
    appNavigatorKey.currentState!.pop();
    await _settle(tester);
    unawaited(
      showModalBottomSheet<void>(
        context: appNavigatorKey.currentContext!,
        builder: (_) => const Text('Sheet'),
      ),
    );
    await _settle(tester);
    expect(find.byKey(const Key('run-status-bar')), findsOneWidget);
  });
}
