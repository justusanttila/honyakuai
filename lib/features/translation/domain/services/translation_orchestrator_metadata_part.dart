part of 'translation_orchestrator.dart';

/// Translates the book title and chapter titles.
///
/// Titles go in requests of [metadataTitlesPerRequest], since a long web
/// novel has more chapter titles than one answer can hold. Each request's
/// titles are saved as they come back. Titles the model left out or left
/// in Japanese stay untranslated, and the batch then fails with a count of
/// them, so a retry asks for only those.
Future<(int sentTokens, int receivedTokens)> translateMetadataBatchImpl(
  TranslationOrchestrator orchestrator,
  TranslationBatch batch,
  String bookId,
  Map<String, String> bookMetadata,
  List<GlossaryEntry> glossary,
  CancelToken? cancelToken, {
  double temperature = 0.3,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) async {
  AppLogger().i('Translating metadata batch for book $bookId');

  final originalTitle = bookMetadata['title'] ?? 'Unknown Title';
  final originalAuthor = bookMetadata['author'] ?? 'Unknown Author';

  final repo = orchestrator.translationRepository;
  final dbChapters = await repo.getChaptersByBook(bookId);
  final titled = dbChapters
      .where((ch) => ch.chapterIndex >= 0)
      .where((ch) => isMeaningfulMetadataTitle(ch.title))
      .toList();
  final book = await repo.getBook(bookId);
  final hasBookTitle = book?.translatedTitle?.trim().isNotEmpty ?? false;
  final untranslated = titled
      .where((ch) => ch.translatedTitle.trim().isEmpty)
      .toList();
  // Some titles are translated already: chapters added after the titles
  // were translated (a Syosetu novel loaded in parts), or titles an earlier
  // attempt missed. Translate only the rest and keep what is shown. With
  // nothing left to do, the batch was reset on purpose: start over.
  final resume =
      untranslated.length < titled.length &&
      (untranslated.isNotEmpty || !hasBookTitle);
  final metadataChapters = resume ? untranslated : titled;
  final bookContext = book == null ? '' : metadataBookContext(book);
  final needBookTitle = !resume || !hasBookTitle;

  var sentTokens = 0;
  var receivedTokens = 0;
  var translatedCount = 0;
  var missingCount = 0;
  String? bookTitle;
  String? bookAuthor;

  final chunkCount = metadataChapters.isEmpty
      ? 1
      : (metadataChapters.length / metadataTitlesPerRequest).ceil();
  for (var c = 0; c < chunkCount; c++) {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }
    final chunk = metadataChapters
        .skip(c * metadataTitlesPerRequest)
        .take(metadataTitlesPerRequest)
        .toList();
    if (chunkCount > 1) {
      AppLogger().i(
        'Metadata request ${c + 1}/$chunkCount (${chunk.length} chapter titles)',
      );
    }

    MetadataTranslationResult result;
    try {
      result = await TranslationEngine.translateMetadata(
        aiService: orchestrator.aiService,
        originalTitle: originalTitle,
        originalAuthor: originalAuthor,
        chapterTitles: chunk.map((ch) => ch.title.trim()).toList(),
        glossary: glossary,
        temperature: temperature,
        cancelToken: cancelToken,
        languages: languages,
        bookContext: bookContext,
      );
    } on MetadataTranslationException catch (e) {
      // Keep going: the other requests' titles are still worth saving.
      AppLogger().w('Metadata request ${c + 1}/$chunkCount failed: $e');
      missingCount += chunk.length;
      if (chunkCount == 1) rethrow;
      continue;
    }
    sentTokens += result.inputTokens;
    receivedTokens += result.outputTokens;

    if (needBookTitle && bookTitle == null && result.title != null) {
      final title = result.title!;
      final author = result.author ?? originalAuthor;
      bookTitle = title;
      bookAuthor = author;
      await repo.updateTranslatedMetadata(bookId, title, author);
    }

    for (var i = 0; i < chunk.length; i++) {
      final translated = result.chapterTitles[i];
      if (translated == null) {
        missingCount++;
        continue;
      }
      await repo.updateChapterTranslatedTitle(chunk[i].id, translated);
      translatedCount++;
    }
  }

  final problems = [
    if (needBookTitle && bookTitle == null) 'the book title',
    if (missingCount > 0)
      '$missingCount of ${metadataChapters.length} chapter titles',
  ];
  if (problems.isNotEmpty) {
    throw MetadataTranslationException(
      'Not translated: ${problems.join(' and ')} (the model left them out '
      'or kept them in Japanese). Retry translates only these.',
    );
  }

  final dbBatch = await repo.getBatchByBookAndIndex(bookId, batch.batchIndex!);
  if (dbBatch != null) {
    final shownTitle = bookTitle ?? book?.translatedTitle ?? originalTitle;
    final shownAuthor = bookAuthor ?? book?.translatedAuthor ?? originalAuthor;
    await repo.markBatchAsTranslated(
      dbBatch.id,
      'Translated: $shownTitle by $shownAuthor ($translatedCount chapters)',
    );
  }

  AppLogger().i('Metadata translation completed');
  return (sentTokens, receivedTokens);
}

/// The synopsis and tags of [book], with their translations when there are
/// some, for the titles' request. Empty when the book has neither.
String metadataBookContext(Book book, {int maxSynopsis = 2500}) {
  String cut(String text) => text.length <= maxSynopsis
      ? text
      : '${text.substring(0, maxSynopsis)}…';
  final synopsis = (book.synopsis ?? '').trim();
  final translatedSynopsis = (book.translatedSynopsis ?? '').trim();
  final tags = book.tagList;
  final translatedTags = book.translatedTagList;
  final lines = <String>[
    if (synopsis.isNotEmpty) ...['Synopsis:', cut(synopsis)],
    if (translatedSynopsis.isNotEmpty) ...[
      'Synopsis, translated:',
      cut(translatedSynopsis),
    ],
    if (tags.isNotEmpty) 'Tags: ${tags.join(', ')}',
    if (translatedTags.isNotEmpty)
      'Tags, translated: ${translatedTags.join(', ')}',
  ];
  if (lines.isEmpty) return '';
  return [
    'ABOUT THE BOOK (for context only; do not translate this part):',
    ...lines,
  ].join('\n');
}
