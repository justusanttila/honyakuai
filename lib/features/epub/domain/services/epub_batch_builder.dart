import '../../../translation/data/models/translatable_chapter.dart';
import '../../../translation/data/models/translation_batch.dart';

/// Builds translation batches from translatable chapters
class EpubBatchBuilder {
  /// Build a metadata-only batch for book title, author, and all chapter titles translation
  TranslationBatch buildMetadataBatch({
    required String bookTitle,
    required String bookAuthor,
    required List<TranslatableChapter> allChapters,
  }) {
    // Build content with book metadata and all chapter titles
    final lines = <String>[];
    lines.add('Title: $bookTitle');
    lines.add('Author: $bookAuthor');
    lines.add(''); // Empty line separator
    
    // Add all chapter titles
    for (final chapter in allChapters) {
      if (chapter.pageType == 'chapter') {
        lines.add('Chapter: ${chapter.title}');
      }
    }
    
    final metadataContent = lines.join('\n');

    // Create a synthetic chapter for metadata
    final metadataChapter = TranslatableChapter(
      id: 'metadata_0',
      title: 'Book Metadata',
      htmlContent: metadataContent,
      htmlPrefix: '',
      htmlSuffix: '',
      imageRefs: [],
      pageType: 'metadata',
      sourceHref: '',
      originalFilename: '',
    );

    return TranslationBatch(
      id: 0,
      label: 'Book Metadata',
      pageIds: ['metadata_0'],
      chapters: [metadataChapter],
      pageCount: 1,
      approxContentLength: metadataChapter.htmlContent.length,
      batchType: 'metadata',
      batchIndex: 0,
      dbId: null,
    );
  }

  /// Build translation batches based on intelligent content splitting
  /// - Small chapters are combined
  /// - Large chapters are split on double newlines after character threshold
  /// - Metadata/titles are handled as separate batch at start
  Future<List<TranslationBatch>> buildTranslationBatches({
    required List<TranslatableChapter> allPages,
    String? bookTitle,
    String? bookAuthor,
    int maxBatchSizeBytes = 12000, // Conservative limit for content batches
    int minBatchSizeBytes = 2000, // Minimum size before combining
    int titleBatchSizeBytes = 3000, // Size limit for title batch
    bool oneChapterPerContentBatch = false,
  }) async {
    if (allPages.isEmpty && bookTitle == null) {
      return [];
    }

    final batches = <TranslationBatch>[];

    // Create metadata batch first if metadata is provided
    if (bookTitle != null && bookAuthor != null) {
      batches.add(buildMetadataBatch(
        bookTitle: bookTitle,
        bookAuthor: bookAuthor,
        allChapters: allPages,
      ));
    }

    if (allPages.isEmpty) {
      return batches;
    }

    // Separate metadata (titles) from content
    final metadataPages = <TranslatableChapter>[];
    final contentPages = <TranslatableChapter>[];

    for (final page in allPages) {
      if (page.pageType == 'metadata') {
        metadataPages.add(page);
      } else {
        contentPages.add(page);
      }
    }

    // Create metadata/title batch if any exist (after book metadata batch)
    if (metadataPages.isNotEmpty) {
      final metadataSubPages = <TranslatableChapter>[];
      for (final page in metadataPages) {
        metadataSubPages
            .addAll(_splitPageByDoubleNewlines(page, titleBatchSizeBytes));
      }

      // Group metadata into batches, starting after the book metadata batch
      final metadataBatches = _createBatchesFromPages(
          metadataSubPages, titleBatchSizeBytes, 'metadata', batches.length);
      batches.addAll(metadataBatches);
    }

    final contentBatches = oneChapterPerContentBatch
        ? _createOnePagePerBatch(contentPages, 'content', batches.length)
        : _buildIntelligentContentBatches(
            contentPages,
            maxBatchSizeBytes,
            minBatchSizeBytes,
            batches.length,
          );
    batches.addAll(contentBatches);

    return batches;
  }

  List<TranslationBatch> _buildIntelligentContentBatches(
    List<TranslatableChapter> contentPages,
    int maxBatchSizeBytes,
    int minBatchSizeBytes,
    int startBatchId,
  ) {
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
    return _createBatchesFromPages(
      contentSubPages,
      maxBatchSizeBytes,
      'content',
      startBatchId,
    );
  }

  List<TranslationBatch> _createOnePagePerBatch(
    List<TranslatableChapter> pages,
    String batchType,
    int startBatchId,
  ) {
    final batches = <TranslationBatch>[];
    int batchId = startBatchId;

    for (final page in pages) {
      batches.add(_createBatch(batchId, [page], batchType));
      batchId++;
    }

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

      // Keep split chapter fragments isolated so a chapter is either
      // merged as a whole or split into explicit part batches, never both.
      if (_isSplitPart(page.id)) {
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

  static bool _isSplitPart(String pageId) {
    return RegExp(r'_part_\d+$').hasMatch(pageId.trim());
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
      batchIndex: id,
      dbId: null,
    );
  }
}
