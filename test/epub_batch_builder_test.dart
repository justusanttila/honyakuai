import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';

TranslatableChapter _chapter({
  required String id,
  required String title,
  required int size,
}) {
  return TranslatableChapter(
    id: id,
    title: title,
    htmlContent: 'x' * size,
    pageType: 'content',
    sourceHref: '$id.xhtml',
  );
}

void main() {
  group('EpubBatchBuilder', () {
    test('split chapter parts are isolated from combined chapter batches', () async {
      final builder = EpubBatchBuilder();

      final pages = [
        _chapter(id: 'ch_000', title: 'Ch 0', size: 1200),
        _chapter(id: 'ch_001_part_1', title: 'Ch 1 (Part 1)', size: 3000),
        _chapter(id: 'ch_001_part_2', title: 'Ch 1 (Part 2)', size: 2800),
        _chapter(id: 'ch_002', title: 'Ch 2', size: 1000),
      ];

      final batches = await builder.buildTranslationBatches(
        allPages: pages,
        maxBatchSizeBytes: 6000,
        minBatchSizeBytes: 2000,
      );

      final contentBatches = batches.where((b) => b.batchType == 'content').toList();

      expect(contentBatches.length, 4);
      expect(contentBatches[0].pageIds, ['ch_000']);
      expect(contentBatches[1].pageIds, ['ch_001_part_1']);
      expect(contentBatches[2].pageIds, ['ch_001_part_2']);
      expect(contentBatches[3].pageIds, ['ch_002']);

      for (final batch in contentBatches) {
        final hasSplit = batch.pageIds.any((id) => id.contains('_part_'));
        final hasNonSplit = batch.pageIds.any((id) => !id.contains('_part_'));
        expect(hasSplit && hasNonSplit, isFalse,
            reason: 'Split parts must not share a batch with whole chapters');
        if (hasSplit) {
          expect(batch.pageIds.length, 1,
              reason: 'Each split part should be translated in its own batch');
        }
      }
    });

    test('oneChapterPerContentBatch keeps each chapter in exactly one batch',
        () async {
      final builder = EpubBatchBuilder();

      final pages = [
        _chapter(id: 'ch_000', title: 'Ch 0', size: 900),
        _chapter(id: 'ch_001', title: 'Ch 1', size: 12000),
        _chapter(id: 'ch_002', title: 'Ch 2', size: 800),
      ];

      final batches = await builder.buildTranslationBatches(
        allPages: pages,
        maxBatchSizeBytes: 2000,
        minBatchSizeBytes: 1500,
        oneChapterPerContentBatch: true,
      );

      final contentBatches =
          batches.where((b) => b.batchType == 'content').toList();

      expect(contentBatches.length, 3);
      expect(contentBatches[0].pageIds, ['ch_000']);
      expect(contentBatches[1].pageIds, ['ch_001']);
      expect(contentBatches[2].pageIds, ['ch_002']);

      for (final batch in contentBatches) {
        expect(batch.pageIds.length, 1,
            reason: 'Strict mode must create exactly one chapter per batch');
      }
    });

    test('second pass rebalances skewed split parts', () async {
      final builder = EpubBatchBuilder();

      final content = [
        'a' * 3300,
        'b' * 3200,
        'c' * 180,
      ].join('\n\n');

      final page = TranslatableChapter(
        id: 'ch_big',
        title: 'Big Chapter',
        htmlContent: content,
        pageType: 'content',
        sourceHref: 'ch_big.xhtml',
      );

      final batches = await builder.buildTranslationBatches(
        allPages: [page],
        maxBatchSizeBytes: 4000,
        minBatchSizeBytes: 100,
      );

      final contentBatches =
          batches.where((b) => b.batchType == 'content').toList();

      expect(contentBatches.length, 2,
          reason: 'Second pass should avoid tiny trailing fragments');
      expect(contentBatches[0].approxContentLength, lessThanOrEqualTo(4000));
      expect(contentBatches[1].approxContentLength, lessThanOrEqualTo(4000));
      expect(contentBatches[0].approxContentLength, greaterThan(2500));
      expect(contentBatches[1].approxContentLength, greaterThan(2500));
    });

    test('second pass force-splits oversized content without paragraph breaks',
        () async {
      final builder = EpubBatchBuilder();

      final page = _chapter(id: 'ch_huge', title: 'Huge', size: 9500);

      final batches = await builder.buildTranslationBatches(
        allPages: [page],
        maxBatchSizeBytes: 3000,
        minBatchSizeBytes: 100,
      );

      final contentBatches =
          batches.where((b) => b.batchType == 'content').toList();

      expect(contentBatches.length, greaterThan(1));
      for (final batch in contentBatches) {
        expect(batch.approxContentLength, lessThanOrEqualTo(3000));
      }
    });
  });
}
