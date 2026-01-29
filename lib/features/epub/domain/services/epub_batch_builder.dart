import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';

/// Builds translation batches from translatable chapters
class EpubBatchBuilder {
  /// Build translation batches based on intelligent content splitting
  /// - Small chapters are combined
  /// - Large chapters are split on double newlines after character threshold
  /// - Metadata/titles are handled as separate batch at start
  Future<List<TranslationBatch>> buildTranslationBatches({
    required List<TranslatableChapter> allPages,
    int maxBatchSizeBytes = 12000, // Conservative limit for content batches
    int minBatchSizeBytes = 2000, // Minimum size before combining
    int titleBatchSizeBytes = 3000, // Size limit for title batch
  }) async {
    if (allPages.isEmpty) {
      return [];
    }

    // Separate metadata (titles) from content
    final metadataPages = <TranslatableChapter>[];
    final contentPages = <TranslatableChapter>[];

    for (final page in allPages) {
      // Consider pages with very short content or title-like content as metadata
      if (page.pageType == 'metadata' ||
          page.htmlContent.length < 500 ||
          page.title.toLowerCase().contains('title') ||
          page.title.toLowerCase().contains('copyright') ||
          page.title.toLowerCase().contains('dedication')) {
        metadataPages.add(page);
      } else {
        contentPages.add(page);
      }
    }

    final batches = <TranslationBatch>[];

    // Create metadata/title batch first
    if (metadataPages.isNotEmpty) {
      final metadataSubPages = <TranslatableChapter>[];
      for (final page in metadataPages) {
        metadataSubPages
            .addAll(_splitPageByDoubleNewlines(page, titleBatchSizeBytes));
      }

      // Group metadata into batches
      final metadataBatches = _createBatchesFromPages(
          metadataSubPages, titleBatchSizeBytes, 'metadata', 0);
      batches.addAll(metadataBatches);
    }

    // Process content pages with intelligent splitting/combining
    final contentSubPages = <TranslatableChapter>[];
    for (final page in contentPages) {
      if (page.htmlContent.length <= minBatchSizeBytes) {
        // Small page, will be combined later
        contentSubPages.add(page);
      } else {
        // Split large pages at double newlines
        contentSubPages
            .addAll(_splitPageByDoubleNewlines(page, maxBatchSizeBytes));
      }
    }

    // Create content batches with combining logic
    final contentBatches = _createBatchesFromPages(
        contentSubPages, maxBatchSizeBytes, 'content', batches.length);
    batches.addAll(contentBatches);

    return batches;
  }

  /// Split a page by double newlines after reaching character threshold
  List<TranslatableChapter> _splitPageByDoubleNewlines(
      TranslatableChapter page, int maxSize) {
    if (page.htmlContent.length <= maxSize) {
      return [page];
    }

    final parts = <String>[];
    var currentPart = '';
    final lines = page.htmlContent.split('\n');

    for (final line in lines) {
      // Check if adding this line would exceed the limit
      if (('$currentPart$line\n').length > maxSize && currentPart.isNotEmpty) {
        // Look for double newline to split nicely
        final doubleNewlineIndex = currentPart.lastIndexOf('\n\n');
        if (doubleNewlineIndex > maxSize * 0.3) {
          // Only split if we have reasonable content
          final beforeSplit = currentPart.substring(0, doubleNewlineIndex);
          final afterSplit =
              '${currentPart.substring(doubleNewlineIndex)}$line\n';

          if (beforeSplit.isNotEmpty) {
            parts.add(beforeSplit);
          }
          currentPart = afterSplit;
        } else {
          // No good double newline found, split here
          if (currentPart.isNotEmpty) {
            parts.add(currentPart);
          }
          currentPart = '$line\n';
        }
      } else {
        currentPart += '$line\n';
      }
    }

    if (currentPart.isNotEmpty) {
      parts.add(currentPart);
    }

    // Create sub-pages
    final subPages = <TranslatableChapter>[];
    for (int i = 0; i < parts.length; i++) {
      final content = parts[i];
      final subId = parts.length > 1 ? '${page.id}_part_${i + 1}' : page.id;
      final subTitle =
          parts.length > 1 ? '${page.title} (Part ${i + 1})' : page.title;

      subPages.add(TranslatableChapter(
        id: subId,
        title: subTitle,
        htmlContent: content,
        htmlPrefix: page.htmlPrefix,
        htmlSuffix: page.htmlSuffix,
        imageRefs: page.imageRefs,
        pageType: page.pageType,
        sourceHref: page.sourceHref,
        originalFilename: page.originalFilename,
      ));
    }
    return subPages;
  }

  /// Create batches from pages with intelligent combining
  List<TranslationBatch> _createBatchesFromPages(
    List<TranslatableChapter> pages,
    int maxBatchSize,
    String batchType,
    int startBatchId,
  ) {
    final batches = <TranslationBatch>[];
    var currentBatch = <TranslatableChapter>[];
    var currentSize = 0;
    int batchId = startBatchId;

    for (final page in pages) {
      final pageSize = page.htmlContent.length;

      // If single page exceeds limit, put it in its own batch
      if (pageSize > maxBatchSize) {
        if (currentBatch.isNotEmpty) {
          batches.add(_createBatch(batchId, currentBatch, batchType));
          batchId++;
          currentBatch = [];
          currentSize = 0;
        }
        batches.add(_createBatch(batchId, [page], batchType));
        batchId++;
        continue;
      }

      // If adding this page would exceed limit, start new batch
      if (currentSize + pageSize > maxBatchSize && currentBatch.isNotEmpty) {
        batches.add(_createBatch(batchId, currentBatch, batchType));
        batchId++;
        currentBatch = [];
        currentSize = 0;
      }

      currentBatch.add(page);
      currentSize += pageSize;
    }

    // Add remaining pages
    if (currentBatch.isNotEmpty) {
      batches.add(_createBatch(batchId, currentBatch, batchType));
    }

    return batches;
  }

  /// Helper: create a batch from a list of pages
  TranslationBatch _createBatch(
      int id, List<TranslatableChapter> pages, String batchType) {
    final contentLength =
        pages.fold<int>(0, (sum, p) => sum + p.htmlContent.length);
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
    );
  }
}
