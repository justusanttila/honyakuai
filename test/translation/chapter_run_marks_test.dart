import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart'
    as model;
import 'package:honyakuai/features/translation/domain/queue/translation_queue.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_run_marks.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

model.TranslationBatch _batch(
  int index,
  List<int> chapters, {
  String type = 'chapter',
}) => model.TranslationBatch(
  id: index,
  label: 'Batch $index',
  pageIds: [for (final c in chapters) 'chapter_$c'],
  chapters: [
    for (final c in chapters)
      TranslatableChapter(
        id: 'chapter_$c',
        title: 'Chapter $c',
        htmlContent: '',
        pageType: 'chapter',
        sourceHref: '',
      ),
  ],
  pageCount: chapters.length,
  approxContentLength: 0,
  batchType: type,
  batchIndex: index,
);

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
          pendingBatches: {3, 4, 5},
          currentBatch: 3,
        );
        final marks = c.read(chapterRunMarksProvider('book'));
        expect(marks.currentBatch, 3);
        expect(marks.runBatches, {4, 5});
        expect(
          marks.of(
            batches: [
              _batch(3, [3]),
            ],
            chapters: [3],
            translated: {},
          ),
          ChapterRunMark.translating,
        );
        expect(
          marks.of(
            batches: [
              _batch(4, [4]),
            ],
            chapters: [4],
            translated: {},
          ),
          ChapterRunMark.queued,
        );
        expect(
          marks.of(
            batches: [
              _batch(6, [6]),
            ],
            chapters: [6],
            translated: {},
          ),
          isNull,
        );

        // Another book's run marks nothing here.
        expect(c.read(chapterRunMarksProvider('other')).isEmpty, isTrue);
      },
    );

    test('a finished batch is no longer translating', () async {
      final c = await _container(const []);
      c.read(activeRunProvider.notifier).state = ActiveRun(
        bookId: 'book',
        epubPath: '/b',
        pendingBatches: {4},
        currentBatch: 3,
      );
      final marks = c.read(chapterRunMarksProvider('book'));
      expect(marks.currentBatch, isNull);
      expect(
        marks.of(
          batches: [
            _batch(3, [3]),
          ],
          chapters: [3],
          translated: {3},
        ),
        isNull,
      );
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
      expect(
        marks.of(
          batches: [
            _batch(7, [7]),
          ],
          chapters: [7],
          translated: {},
        ),
        ChapterRunMark.queued,
      );
      // Translated chapters and failed queue items are not queued.
      expect(
        marks.of(
          batches: [
            _batch(8, [8]),
          ],
          chapters: [8],
          translated: {8},
        ),
        isNull,
      );
      expect(
        marks.of(
          batches: [
            _batch(9, [9]),
          ],
          chapters: [9],
          translated: {},
        ),
        isNull,
      );
      expect(
        marks.busyChapters(
          [
            _batch(7, [7, 8]),
            _batch(9, [9]),
          ],
          {8},
        ),
        {7},
      );
    });

    test('a whole-book queue item marks every untranslated chapter', () async {
      final c = await _container(const [
        QueueItem(id: '1', bookId: 'book', title: 'Book'),
      ]);
      final marks = c.read(chapterRunMarksProvider('book'));
      expect(marks.allUntranslatedQueued, isTrue);
      expect(
        marks.busyChapters(
          [
            _batch(1, [1, 2, 3]),
          ],
          {2},
        ),
        {1, 3},
      );
      final metadata = _batch(0, const [], type: 'metadata');
      expect(
        marks.ofMetadata(metadata, translated: false),
        ChapterRunMark.queued,
      );
      expect(marks.ofMetadata(metadata, translated: true), isNull);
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
              item: ChapterSelectionDisplayItem(
                isBatchLevel: false,
                label: 'The ruined castle',
                batches: [
                  _batch(5, [5]),
                ],
                chapterIndices: const [5],
              ),
              number: '5',
              translatedChapters: const {},
              translatedBatches: const {},
              failedBatches: const {},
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
      expect(find.text('Queued'), findsOneWidget);
      expect(find.byKey(const Key('chapter-queued')), findsOneWidget);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, isEmpty);
    });

    testWidgets('the chapter being translated says so', (tester) async {
      final selection = await pumpRow(
        tester,
        const ChapterRunMarks(currentBatch: 5),
      );
      expect(find.text('Translating'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, isEmpty);
    });

    testWidgets('a free chapter can still be chosen', (tester) async {
      final selection = await pumpRow(tester, ChapterRunMarks.none);
      expect(find.text('Queued'), findsNothing);
      await tester.tap(find.text('The ruined castle'));
      expect(selection.value, {5});
    });
  });
}
