part of 'epub_batch_builder.dart';

List<TranslationBatch> buildIntelligentContentBatchesImpl(
  List<TranslatableChapter> contentPages,
  int maxBatchSize,
  int minBatchSize,
  int startBatchId,
  PageSize size,
) {
  final contentSubPages = <TranslatableChapter>[];
  for (final page in contentPages) {
    if (isSplitPartImpl(page.id) || size(page.htmlContent) <= minBatchSize) {
      contentSubPages.add(page);
    } else {
      contentSubPages.addAll(
        splitPageByDoubleNewlinesImpl(page, maxBatchSize, size),
      );
    }
  }

  return createBatchesFromPagesImpl(
    contentSubPages,
    maxBatchSize,
    'content',
    startBatchId,
    size,
  );
}

/// One batch per page, a page too long for one batch split into parts
/// that each get a batch of their own. A page that already is a part is
/// kept as it is.
List<TranslationBatch> createOnePagePerBatchImpl(
  List<TranslatableChapter> pages,
  String batchType,
  int startBatchId,
  PageSize size,
  int maxBatchSize,
) {
  final batches = <TranslationBatch>[];
  var batchId = startBatchId;

  for (final page in pages) {
    final parts = isSplitPartImpl(page.id)
        ? [page]
        : splitPageByDoubleNewlinesImpl(page, maxBatchSize, size);
    for (final part in parts) {
      batches.add(createBatchImpl(batchId, [part], batchType));
      batchId++;
    }
  }

  return batches;
}

List<TranslationBatch> createBatchesFromPagesImpl(
  List<TranslatableChapter> pages,
  int maxBatchSize,
  String batchType,
  int startBatchId,
  PageSize size,
) {
  final batches = <TranslationBatch>[];
  var currentBatch = <TranslatableChapter>[];
  var currentSize = 0;
  var batchId = startBatchId;

  for (final page in pages) {
    if (isSplitPartImpl(page.id)) {
      if (currentBatch.isNotEmpty) {
        batches.add(createBatchImpl(batchId, currentBatch, batchType));
        batchId++;
        currentBatch = [];
        currentSize = 0;
      }
      batches.add(createBatchImpl(batchId, [page], batchType));
      batchId++;
      continue;
    }

    final pageSize = size(page.htmlContent);

    if (pageSize > maxBatchSize) {
      if (currentBatch.isNotEmpty) {
        batches.add(createBatchImpl(batchId, currentBatch, batchType));
        batchId++;
        currentBatch = [];
        currentSize = 0;
      }
      batches.add(createBatchImpl(batchId, [page], batchType));
      batchId++;
      continue;
    }

    if (currentSize + pageSize > maxBatchSize && currentBatch.isNotEmpty) {
      batches.add(createBatchImpl(batchId, currentBatch, batchType));
      batchId++;
      currentBatch = [];
      currentSize = 0;
    }

    currentBatch.add(page);
    currentSize += pageSize;
  }

  if (currentBatch.isNotEmpty) {
    batches.add(createBatchImpl(batchId, currentBatch, batchType));
  }

  return batches;
}

bool isSplitPartImpl(String pageId) {
  return RegExp(r'_part_\d+$').hasMatch(pageId.trim());
}

TranslationBatch createBatchImpl(
  int id,
  List<TranslatableChapter> pages,
  String batchType,
) {
  final contentLength = pages.fold<int>(
    0,
    (sum, p) => sum + p.htmlContent.length,
  );
  final label = pages.length == 1
      ? pages.first.title
      : '${pages.first.title}...${pages.last.title}';

  return TranslationBatch(
    id: id,
    label: label,
    pageIds: pages.map((p) => p.id).toList(),
    chapters: pages,
    pageCount: pages.length,
    approxContentLength: contentLength,
    batchType: batchType,
    batchIndex: id,
    dbId: null,
  );
}
