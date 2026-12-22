import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_run_marks.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

Future<ProviderContainer> _container(List<QueueItem> queue) async {
  SharedPreferences.setMockInitialValues({
    'translation_queue': QueueItem.encodeList(queue),
  });
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('chapterRunMarksProvider', () {
    test(
      'the running batch is translating, the rest of the run queued',
      () async {
        final c = await _container(const []);
        c.read(activeRunProvider.notifier).state = ActiveRun(
          bookId: 'book',
          epubPath: '/b',
          pendingChapters: {3, 4, 5},
          currentChapters: {3},
        );
        final marks = c.read(chapterRunMarksProvider('book'));
        expect(marks.current, {3});
        expect(marks.waiting, {4, 5});
        expect(marks.of(3, translated: false), ChapterRunMark.translating);
        expect(marks.of(4, translated: false), ChapterRunMark.queued);
        // Chosen to be translated again.
        expect(marks.of(5, translated: true), ChapterRunMark.queued);
        expect(marks.of(6, translated: false), isNull);

        // Another book's run marks nothing here.
        expect(c.read(chapterRunMarksProvider('other')).isEmpty, isTrue);
      },
    );

    test('a finished batch is no longer translating', () async {
      final c = await _container(const []);
      c.read(activeRunProvider.notifier).state = ActiveRun(
        bookId: 'book',
        epubPath: '/b',
        pendingChapters: {4},
        currentChapters: {3},
      );
      final marks = c.read(chapterRunMarksProvider('book'));
      expect(marks.current, isEmpty);
      expect(marks.of(3, translated: true), isNull);
    });

    test('waiting queue items mark their untranslated chapters', () async {
      final c = await _container(const [
        QueueItem(
          id: '1',
          bookId: 'book',
          title: 'Book',
          chapterIndices: [7, 8],
          translateMetadata: false,
        ),
        QueueItem(
          id: '2',
          bookId: 'book',
          title: 'Book',
          chapterIndices: [9],
          status: QueueItemStatus.failed,
        ),
      ]);
      final marks = c.read(chapterRunMarksProvider('book'));
      expect(marks.queuedChapters, {7, 8});
      expect(marks.metadataQueued, isFalse);
      expect(marks.of(7, translated: false), ChapterRunMark.queued);
      // Translated chapters and failed queue items are not queued.
      expect(marks.of(8, translated: true), isNull);
      expect(marks.of(9, translated: false), isNull);
      expect(marks.busyChapters([7, 8, 9], {8}), {7});
    });

    test('a whole-book queue item marks every untranslated chapter', () async {
      final c = await _container(const [
        QueueItem(id: '1', bookId: 'book', title: 'Book'),
      ]);
      final marks = c.read(chapterRunMarksProvider('book'));
      expect(marks.allUntranslatedQueued, isTrue);
      expect(marks.busyChapters([1, 2, 3], {2}), {1, 3});
      expect(marks.ofMetadata(translated: false), ChapterRunMark.queued);
      expect(marks.ofMetadata(translated: true), isNull);
    });
  });

  group('ChapterRowTile', () {
    Future<ValueNotifier<Set<int>>> pumpRow(
      WidgetTester tester,
      ChapterRunMarks marks,
    ) async {
      final selection = ValueNotifier<Set<int>>({});
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChapterRowTile(
              item: ChapterListItem(
                listedChapter(5, title: 'The ruined castle'),
              ),
              number: '5',
              failedChapters: const {},
              selectedChapters: selection,
              selectedMetadata: ValueNotifier(false),
              runMarks: marks,
            ),
          ),
        ),
      );
      return selection;
    }

    testWidgets('a queued chapter says so and cannot be chosen', (
      tester,
    ) async {
      final selection = await pumpRow(
        tester,
        const ChapterRunMarks(queuedChapters: {5}),
      );
      expect(find.byKey(const Key('chapter-queued')), findsOneWidget);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, isEmpty);
    });

    testWidgets('the chapter being translated says so', (tester) async {
      final selection = await pumpRow(
        tester,
        const ChapterRunMarks(current: {5}),
      );
      expect(find.byKey(const Key('chapter-translating')), findsOneWidget);
      expect(find.text('Translating'), findsNothing);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, isEmpty);
    });

    testWidgets('a free chapter can still be chosen', (tester) async {
      final selection = await pumpRow(tester, ChapterRunMarks.none);
      expect(find.byKey(const Key('chapter-queued')), findsNothing);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, {5});
    });
  });
}
