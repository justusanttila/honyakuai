import '../../data/repositories/translation_repository.dart';

/// Use case for pausing a translation session
class PauseTranslationUsecase {
  final TranslationRepository repository;

  PauseTranslationUsecase({required this.repository});

  /// Pause a translation session
  /// Saves the current state to the database
  Future<void> execute({
    required String bookId,
    String? currentChapterId,
    int? currentBatchIndex,
  }) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) return;

    // Update metadata with pause information
    final updatedMetadata = {
      ...?metadata.metadata,
      'paused_at': DateTime.now().toIso8601String(),
      'current_chapter_id': currentChapterId,
      'current_batch_index': currentBatchIndex,
    };

    await repository.updateBookMetadata(
      bookId: bookId,
      metadata: updatedMetadata,
    );
  }

  /// Resume a paused translation session
  Future<Map<String, dynamic>?> resume(String bookId) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) return null;

    final pausedData = metadata.metadata;
    if (pausedData == null) return null;

    return {
      'current_chapter_id': pausedData['current_chapter_id'],
      'current_batch_index': pausedData['current_batch_index'],
      'paused_at': pausedData['paused_at'],
    };
  }
}
