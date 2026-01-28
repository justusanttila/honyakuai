import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';

/// Builds translation batches from translatable chapters
class EpubBatchBuilder {
  /// Build translation batches based on token/character count
  /// Groups all pages (front matter + chapters) into batches for API calls
  /// Each batch stays under maxBatchSizeBytes to avoid excessive token usage
  Future<List<TranslationBatch>> buildTranslationBatches({
    required List<TranslatableChapter> allPages,
    int maxBatchSizeBytes = 15000, // Reduced to 15KB for smaller batches
  }) async {
    if (allPages.isEmpty) {
      return [];
    }

    // Split long pages at <br/> tags to create smaller sub-pages
    final allSubPages = <TranslatableChapter>[];
    for (final page in allPages) {
      if (page.htmlContent.length <= maxBatchSizeBytes) {
        allSubPages.add(page);
      } else {
        // Split at <br/> tags
        final brRegex = RegExp(r'<br\s*/?>', caseSensitive: false);
        final parts = page.htmlContent.split(brRegex);
        if (parts.length <= 1) {
          // No <br/>, can't split, add as is
          allSubPages.add(page);
        } else {
          // Reconstruct sub-contents, each ending with <br/>
          final subContents = <String>[];
          var currentContent = '';
          for (int i = 0; i < parts.length; i++) {
            currentContent += parts[i];
            if (i < parts.length - 1) {
              currentContent += '<br/>'; // Reinsert <br/>
            }
            // If this sub-content exceeds threshold or is the last part, create sub-page
            if (currentContent.length >= maxBatchSizeBytes || i == parts.length - 1) {
              if (currentContent.isNotEmpty) {
                subContents.add(currentContent);
                currentContent = '';
              }
            }
          }
          // Create sub-pages
          for (int i = 0; i < subContents.length; i++) {
            final subId = subContents.length > 1 ? '${page.id}_part_${i + 1}' : page.id;
            final subTitle = subContents.length > 1 ? '${page.title} (Part ${i + 1})' : page.title;
            allSubPages.add(TranslatableChapter(
              id: subId,
              title: subTitle,
              htmlContent: subContents[i],
              htmlPrefix: page.htmlPrefix,
              htmlSuffix: page.htmlSuffix,
              imageRefs: page.imageRefs, // Shared image refs
              pageType: page.pageType,
              sourceHref: page.sourceHref,
              originalFilename: page.originalFilename,
            ));
          }
        }
      }
    }

    final batches = <TranslationBatch>[];
    var currentBatch = <TranslatableChapter>[];
    var currentSize = 0;
    int batchId = 0;

    for (final page in allSubPages) {
      final pageSize = page.htmlContent.length;

      // If single page exceeds limit, put it in its own batch
      if (pageSize > maxBatchSizeBytes) {
        if (currentBatch.isNotEmpty) {
          batches.add(createBatch(batchId, currentBatch));
          batchId++;
          currentBatch = [];
          currentSize = 0;
        }
        batches.add(createBatch(batchId, [page]));
        batchId++;
        continue;
      }

      // If adding this page would exceed limit, start new batch
      if (currentSize + pageSize > maxBatchSizeBytes && currentBatch.isNotEmpty) {
        batches.add(createBatch(batchId, currentBatch));
        batchId++;
        currentBatch = [];
        currentSize = 0;
      }

      currentBatch.add(page);
      currentSize += pageSize;
    }

    // Add remaining pages
    if (currentBatch.isNotEmpty) {
      batches.add(createBatch(batchId, currentBatch));
    }

    return batches;
  }

  /// Helper: create a batch from a list of pages
  TranslationBatch createBatch(int id, List<TranslatableChapter> pages) {
    final contentLength =
        pages.fold<int>(0, (sum, p) => sum + p.htmlContent.length);
    final label = pages.length == 1
        ? pages.first.title
        : '${pages.first.title}...${pages.last.title}';

    return TranslationBatch(
      id: id,
      label: label,
      pageIds: pages.map((p) => p.id).toList(),
      pageCount: pages.length,
      approxContentLength: contentLength,
    );
  }
}
