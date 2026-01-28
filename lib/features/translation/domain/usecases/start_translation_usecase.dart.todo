import '../../data/models/translation_session.dart';
import '../../data/repositories/translation_repository.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../epub/domain/services/epub_parser.dart';
import '../../../epub/domain/services/epub_batch_builder.dart';

/// Use case for starting a translation session
class StartTranslationUsecase {
  final TranslationRepository repository;
  final AIService aiService;

  StartTranslationUsecase({
    required this.repository,
    required this.aiService,
  });

  /// Start a new translation session
  /// Returns the session state with extracted chapters and batches
  Future<TranslationSession> execute({
    required String bookId,
    required String bookTitle,
    required String author,
    required String epubPath,
    required String sourceLanguage,
    required String targetLanguage,
    List<int>? selectedChapterIndices,
  }) async {
    // Save book metadata
    await repository.saveBookMetadata(
      bookId: bookId,
      title: bookTitle,
      author: author,
      language: sourceLanguage, // Using source language as the book language
      totalChapters: selectedChapterIndices?.length ?? 0,
      epubPath: epubPath,
    );

    // Parse EPUB and extract chapters
    // Note: Actual EPUB parsing will be done in the orchestrator/engine
    // This is a placeholder for the use case flow

    return TranslationSession(
      sessionId: bookId,
      totalChapters: selectedChapterIndices?.length ?? 0,
    );
  }

  /// Resume a translation session
  Future<TranslationSession?> resume(String bookId) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) return null;

    final progress = await repository.getTranslationProgress(bookId);
    
    return TranslationSession(
      sessionId: bookId,
      totalChapters: progress['total_chapters'] ?? 0,
    );
  }
}
