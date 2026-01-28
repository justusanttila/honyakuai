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
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );

    // Parse EPUB and extract chapters
    // Note: Actual EPUB parsing will be done in the orchestrator/engine
    // This is a placeholder for the use case flow

    return TranslationSession(
      bookId: bookId,
      bookTitle: bookTitle,
      author: author,
      epubPath: epubPath,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      selectedChapterIndices: selectedChapterIndices,
      status: 'started',
      createdAt: DateTime.now(),
    );
  }

  /// Resume a translation session
  Future<TranslationSession?> resume(String bookId) async {
    final metadata = await repository.getBookMetadata(bookId);
    if (metadata == null) return null;

    final progress = await repository.getTranslationProgress(bookId);
    
    return TranslationSession(
      bookId: bookId,
      bookTitle: metadata.title,
      author: metadata.author,
      epubPath: '', // Will be provided by UI
      sourceLanguage: metadata.sourceLanguage ?? 'ja',
      targetLanguage: metadata.targetLanguage ?? 'en',
      status: progress['is_complete'] ? 'completed' : 'in_progress',
      createdAt: metadata.createdAt,
    );
  }
}
