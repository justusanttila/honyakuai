part of 'translation_orchestrator.dart';

/// The metadata batch of a run: see [translateBookMetadata].
Future<(int sentTokens, int receivedTokens)> translateMetadataBatchImpl(
  TranslationOrchestrator orchestrator,
  TranslationBatch batch,
  String bookId,
  Map<String, String> bookMetadata,
  List<GlossaryEntry> glossary,
  CancelToken? cancelToken, {
  double temperature = 0.3,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
}) {
  AppLogger().i('Translating metadata batch for book $bookId');
  return translateBookMetadata(
    repo: orchestrator.translationRepository,
    ai: orchestrator.aiService,
    bookId: bookId,
    originalTitle: bookMetadata['title'] ?? 'Unknown Title',
    originalAuthor: bookMetadata['author'] ?? 'Unknown Author',
    glossary: glossary,
    cancelToken: cancelToken,
    temperature: temperature,
    languages: languages,
  );
}

/// Translates the book's title, author, chapter titles, synopsis and tags:
/// the "Book metadata" batch of a run, and the book page's Translate book
/// details. Either one marks the batch translated, so the other has
/// nothing left to do.
///
/// Titles go in requests of [metadataTitlesPerRequest], since a long web
/// novel has more chapter titles than one answer can hold; the synopsis
/// and tags go with the first. Each request's answers are saved as they
/// come back. What the model left out or left in Japanese stays
/// untranslated, and this then fails saying what, so a retry asks for only
/// those.
///
/// With [maxTitles], only that many of the chapter titles still to do are
/// translated, the first ones; the batch is then marked translated only if
/// none are left, so a run does the rest.
Future<(int sentTokens, int receivedTokens)> translateBookMetadata({
  required TranslationRepository repo,
  required AIService ai,
  required String bookId,
  required String originalTitle,
  required String originalAuthor,
  List<GlossaryEntry> glossary = const [],
  CancelToken? cancelToken,
  double temperature = 0.3,
  LanguagePair languages = LanguagePair.japaneseToEnglish,
  int? maxTitles,
}) async {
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
  final detailsMissing = book?.detailsNeedTranslation ?? false;
  // Some titles are translated already: chapters added after the titles
  // were translated (a Syosetu novel loaded in parts), titles an earlier
  // attempt missed, or a synopsis looked up after them. Translate only the
  // rest and keep what is shown. With nothing left to do, the batch was
  // reset on purpose: start over.
  final resume =
      untranslated.length < titled.length &&
      (untranslated.isNotEmpty || !hasBookTitle || detailsMissing);
  final toDo = resume ? untranslated : titled;
  final metadataChapters = maxTitles == null
      ? toDo
      : toDo.take(maxTitles).toList();
  final titlesLeft = toDo.length - metadataChapters.length;
  final needBookTitle = !resume || !hasBookTitle;
  final synopsis = (book?.synopsis ?? '').trim();
  final tags = book?.tagList ?? const <String>[];
  final details =
      (synopsis.isNotEmpty || tags.isNotEmpty) && (!resume || detailsMissing)
      ? (synopsis: synopsis, tags: tags)
      : null;
  // Translated already and not asked again, they set the titles' tone.
  final bookContext = book == null || details != null
      ? ''
      : metadataBookContext(book);
  var detailsDone = details == null;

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
        aiService: ai,
        originalTitle: originalTitle,
        originalAuthor: originalAuthor,
        chapterTitles: chunk.map((ch) => ch.title.trim()).toList(),
        glossary: glossary,
        temperature: temperature,
        cancelToken: cancelToken,
        languages: languages,
        bookContext: bookContext,
        details: c == 0 ? details : null,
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

    if (c == 0 && details != null) {
      final synopsisOk = details.synopsis.isEmpty || result.synopsis != null;
      final tagsOk = details.tags.isEmpty || result.tags != null;
      await repo.db.booksDao.saveTranslatedDetails(
        bookId,
        synopsis: details.synopsis.isEmpty ? null : result.synopsis,
        tags: details.tags.isEmpty ? null : result.tags,
      );
      detailsDone = synopsisOk && tagsOk;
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
    if (!detailsDone) 'the synopsis and tags',
    if (missingCount > 0)
      '$missingCount of ${metadataChapters.length} chapter titles',
  ];
  if (problems.isNotEmpty) {
    throw MetadataTranslationException(
      'Not translated: ${problems.join(' and ')} (the model left them out '
      'or kept them in Japanese). Retry translates only these.',
    );
  }

  final dbBatch = await repo.getBatchByBookAndIndex(bookId, 0);
  if (titlesLeft == 0 && dbBatch != null && dbBatch.batchType == 'metadata') {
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
  String cut(String text) =>
      text.length <= maxSynopsis ? text : '${text.substring(0, maxSynopsis)}…';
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
