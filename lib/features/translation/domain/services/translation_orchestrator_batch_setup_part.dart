part of 'translation_orchestrator.dart';

Future<Map<int, int>> saveChaptersToDatabaseImpl(
  TranslationOrchestrator orchestrator, {
  required String bookId,
  required List<TranslatableChapter> chapters,
  required Map<String, String> bookMetadata,
}) async {
  return orchestrator.translationRepository.saveChaptersBulk(
    bookId: bookId,
    chapters: chapters,
    bookMetadata: bookMetadata,
  );
}

Future<void> saveBatchesToDatabaseImpl(
  TranslationOrchestrator orchestrator, {
  required String bookId,
  required List<TranslationBatch> batches,
  required Map<int, int> chapterIdMap,
}) async {
  return orchestrator.translationRepository.saveBatchesBulk(
    bookId: bookId,
    batches: batches,
    chapterIdMap: chapterIdMap,
  );
}
