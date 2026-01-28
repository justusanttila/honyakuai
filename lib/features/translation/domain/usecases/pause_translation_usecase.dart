import '../../data/repositories/translation_repository.dart';

/// Use case for pausing a translation session
class PauseTranslationUsecase {
  final TranslationRepository repository;

  PauseTranslationUsecase({required this.repository});

  /// Pause a translation session
  /// Note: In the current schema, pause state is not persisted
  /// This is a placeholder for future implementation
  Future<void> execute({
    required String bookId,
    String? currentChapterId,
    int? currentBatchIndex,
  }) async {
    // Pause functionality not implemented in current schema
    // Could be added back with additional fields in BookMetadata table
    return;
  }

  /// Resume a paused translation session
  Future<Map<String, dynamic>?> resume(String bookId) async {
    // Resume functionality not implemented in current schema
    // Could be added back with additional fields in BookMetadata table
    return null;
  }
}
