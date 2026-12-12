part of 'epub_batch_builder.dart';

TranslationBatch buildMetadataBatchImpl({
  required String bookTitle,
  required String bookAuthor,
  required List<TranslatableChapter> allChapters,
}) {
  final lines = <String>[
    'Title: $bookTitle',
    'Author: $bookAuthor',
    '',
  ];

  for (final chapter in allChapters) {
    if (chapter.pageType == 'chapter') {
      lines.add('Chapter: ${chapter.title}');
    }
  }

  final metadataChapter = TranslatableChapter(
    id: 'metadata_0',
    title: 'Book Metadata',
    htmlContent: lines.join('\n'),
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
    pageIds: const ['metadata_0'],
    chapters: [metadataChapter],
    pageCount: 1,
    approxContentLength: metadataChapter.htmlContent.length,
    batchType: 'metadata',
    batchIndex: 0,
    dbId: null,
  );
}

Future<List<TranslationBatch>> buildTranslationBatchesImpl(
  EpubBatchBuilder builder, {
  required List<TranslatableChapter> allPages,
  String? bookTitle,
  String? bookAuthor,
  PageSize contentSize = _characters,
  int maxBatchSize = 10000,
  int minBatchSize = 2000,
  int titleBatchSizeBytes = 3000,
  bool oneChapterPerContentBatch = false,
}) async {
  if (allPages.isEmpty && bookTitle == null) {
    return [];
  }

  final batches = <TranslationBatch>[];

  if (bookTitle != null && bookAuthor != null) {
    batches.add(
      buildMetadataBatchImpl(
        bookTitle: bookTitle,
        bookAuthor: bookAuthor,
        allChapters: allPages,
      ),
    );
  }

  if (allPages.isEmpty) {
    return batches;
  }

  final metadataPages = <TranslatableChapter>[];
  final contentPages = <TranslatableChapter>[];
  for (final page in allPages) {
    if (page.pageType == 'metadata') {
      metadataPages.add(page);
    } else {
      contentPages.add(page);
    }
  }

  if (metadataPages.isNotEmpty) {
    final metadataSubPages = <TranslatableChapter>[];
    for (final page in metadataPages) {
      metadataSubPages.addAll(
        splitPageByDoubleNewlinesImpl(page, titleBatchSizeBytes, _characters),
      );
    }

    final metadataBatches = createBatchesFromPagesImpl(
      metadataSubPages,
      titleBatchSizeBytes,
      'metadata',
      batches.length,
      _characters,
    );
    batches.addAll(metadataBatches);
  }

  final contentBatches = oneChapterPerContentBatch
      ? createOnePagePerBatchImpl(
          contentPages,
          'content',
          batches.length,
          contentSize,
          maxBatchSize,
        )
      : buildIntelligentContentBatchesImpl(
          contentPages,
          maxBatchSize,
          minBatchSize,
          batches.length,
          contentSize,
        );
  batches.addAll(contentBatches);

  return batches;
}
