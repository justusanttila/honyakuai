part of 'translation_orchestrator.dart';

Future<(int sentTokens, int receivedTokens)> translateMetadataBatchImpl(
  TranslationOrchestrator orchestrator,
  TranslationBatch batch,
  String bookId,
  Map<String, String> bookMetadata,
  List<GlossaryEntry> glossary,
  CancelToken? cancelToken, {
  double temperature = 0.3,
}) async {
  AppLogger().i('Translating metadata batch for book $bookId');

  final originalTitle = bookMetadata['title'] ?? 'Unknown Title';
  final originalAuthor = bookMetadata['author'] ?? 'Unknown Author';

  final dbChapters = await orchestrator.translationRepository.getChaptersByBook(bookId);
  final titled = dbChapters
      .where((ch) => ch.chapterIndex >= 0)
      .where((ch) => isMeaningfulMetadataTitle(ch.title))
      .toList();
  // Chapters added to a book after its titles were translated (a Syosetu
  // novel loaded in parts): translate only the new titles and keep the
  // book's title and the titles it has, so nothing already shown changes.
  final book = await orchestrator.translationRepository.getBook(bookId);
  final untranslated =
      titled.where((ch) => ch.translatedTitle.trim().isEmpty).toList();
  final onlyNewTitles = (book?.translatedTitle?.trim().isNotEmpty ?? false) &&
      untranslated.isNotEmpty &&
      untranslated.length < titled.length;
  final metadataChapters = onlyNewTitles ? untranslated : titled;
  final chapterTitles = metadataChapters.map((ch) => ch.title.trim()).toList();

  final metadataResult = await TranslationEngine.translateMetadata(
    aiService: orchestrator.aiService,
    originalTitle: originalTitle,
    originalAuthor: originalAuthor,
    chapterTitles: chapterTitles,
    glossary: glossary,
    temperature: temperature,
  );
  final translatedMetadata = metadataResult.translatedMetadata;

  if (!onlyNewTitles) {
    await orchestrator.translationRepository.updateTranslatedMetadata(
      bookId,
      translatedMetadata['title']!,
      translatedMetadata['author']!,
    );
  }

  final translatedChapters = translatedMetadata['chapters'] as List<String>;
  for (int i = 0; i < metadataChapters.length && i < translatedChapters.length; i++) {
    final chapter = metadataChapters[i];
    await orchestrator.translationRepository.updateChapterTranslatedTitle(
      chapter.id,
      translatedChapters[i],
    );
  }

  final dbBatch =
      await orchestrator.translationRepository.getBatchByBookAndIndex(bookId, batch.batchIndex!);
  if (dbBatch != null) {
    await orchestrator.translationRepository.markBatchAsTranslated(
      dbBatch.id,
      'Translated: ${translatedMetadata['title']} by ${translatedMetadata['author']} (${translatedChapters.length} chapters)',
    );
  }

  AppLogger().i('Metadata translation completed');
  return (metadataResult.inputTokens, metadataResult.outputTokens);
}
