part of 'epub_batch_builder.dart';

List<TranslationBatch> buildIntelligentContentBatchesImpl(
  List<TranslatableChapter> contentPages,
  int maxBatchSizeBytes,
  int minBatchSizeBytes,
  int startBatchId,
) {
  final contentSubPages = <TranslatableChapter>[];
  for (final page in contentPages) {
    if (page.htmlContent.length <= minBatchSizeBytes) {
      contentSubPages.add(page);
    } else {
      contentSubPages.addAll(splitPageByDoubleNewlinesImpl(page, maxBatchSizeBytes));
    }
  }

  return createBatchesFromPagesImpl(
    contentSubPages,
    maxBatchSizeBytes,
    'content',
    startBatchId,
  );
}

List<TranslationBatch> createOnePagePerBatchImpl(
  List<TranslatableChapter> pages,
  String batchType,
  int startBatchId,
) {
  final batches = <TranslationBatch>[];
  var batchId = startBatchId;

  for (final page in pages) {
    batches.add(createBatchImpl(batchId, [page], batchType));
    batchId++;
  }

  return batches;
}

List<TranslationBatch> createBatchesFromPagesImpl(
  List<TranslatableChapter> pages,
  int maxBatchSize,
  String batchType,
  int startBatchId,
) {
  final batches = <TranslationBatch>[];
  var currentBatch = <TranslatableChapter>[];
  var currentSize = 0;
  var batchId = startBatchId;

  for (final page in pages) {
    final pageSize = page.htmlContent.length;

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
  final contentLength = pages.fold<int>(0, (sum, p) => sum + p.htmlContent.length);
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
