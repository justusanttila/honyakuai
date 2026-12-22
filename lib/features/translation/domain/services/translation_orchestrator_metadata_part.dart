part of 'translation_orchestrator.dart';

/// What a book has besides its text, each translated on its own: see
/// [translateBookMetadata].
enum BookDetailsPart {
  /// The title and the author's name.
  title,

  /// The synopsis and tags.
  about,

  chapterTitles,
}

/// Translates what is still missing of the book's [parts]: the title and
/// author, the synopsis and tags, and the chapter titles (of
/// [onlyChapters], by index, when given). What has a translation, by hand
/// or not, stays as it is, and with nothing missing no request is made.
///
/// Titles go in requests of [metadataTitlesPerRequest], since a long web
/// novel has more chapter titles than one answer can hold; the synopsis
/// and tags go with the first. Each request's answers are saved as they
/// come back. What the model left out or left in Japanese stays
/// untranslated, and this then fails saying what, so a retry asks for only
/// those.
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
  Set<BookDetailsPart> parts = const {...BookDetailsPart.values},
  Set<int>? onlyChapters,
}) async {
  final book = await repo.getBook(bookId);
  final keptTitle = (book?.translatedTitle ?? '').trim();
  final wantsTitle = parts.contains(BookDetailsPart.title);
  final needBookTitle = wantsTitle && keptTitle.isEmpty;
  // A title written by hand has no author's name with it yet.
  final needAuthor =
      wantsTitle &&
      (book?.author ?? '').trim().isNotEmpty &&
      (book?.translatedAuthor ?? '').trim().isEmpty;
  final metadataChapters = [
    if (parts.contains(BookDetailsPart.chapterTitles))
      for (final ch in await repo.getChaptersByBook(bookId))
        if (ch.chapterIndex >= 0 &&
            (onlyChapters == null || onlyChapters.contains(ch.chapterIndex)) &&
            ch.translatedTitle.trim().isEmpty &&
            TranslationRepository.isTitleToTranslate(ch.title))
          ch,
  ];
  final synopsis = (book?.synopsis ?? '').trim();
  final tags = book?.tagList ?? const <String>[];
  final details =
      parts.contains(BookDetailsPart.about) &&
          (book?.detailsNeedTranslation ?? false)
      ? (synopsis: synopsis, tags: tags)
      : null;
  if (!needBookTitle &&
      !needAuthor &&
      details == null &&
      metadataChapters.isEmpty) {
    return (0, 0);
  }
  // Translated already and not asked again, they set the titles' tone.
  final bookContext = book == null || details != null
      ? ''
      : metadataBookContext(book);
  var detailsDone = details == null;

  var sentTokens = 0;
  var receivedTokens = 0;
  var missingCount = 0;
  String? bookTitle;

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

    final title = keptTitle.isEmpty ? result.title : keptTitle;
    if ((needBookTitle || needAuthor) && bookTitle == null && title != null) {
      bookTitle = title;
      await repo.updateTranslatedMetadata(
        bookId,
        title,
        result.author ?? originalAuthor,
      );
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
