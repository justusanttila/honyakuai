import 'package:drift/drift.dart';
import 'dart:convert';
import 'package:async/async.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/language/languages.dart';
import '../../../../services/app_logger.dart';
import '../models/translatable_chapter.dart';
import '../models/translation_batch.dart' as model;

part 'translation_repository_write_part.dart';
part 'translation_repository_query_part.dart';
part 'translation_repository_reset_part.dart';

class TranslationProgress {
  final int totalBatches;
  final int translatedBatches;

  const TranslationProgress({
    required this.totalBatches,
    required this.translatedBatches,
  });

  int get percentage =>
      totalBatches > 0 ? (translatedBatches / totalBatches * 100).toInt() : 0;

  bool get isComplete =>
      totalBatches > 0 && translatedBatches == totalBatches;

  Map<String, dynamic> toJson() {
    return {
      'total_batches': totalBatches,
      'translated_batches': translatedBatches,
      'percentage': percentage,
      'is_complete': isComplete,
    };
  }

  factory TranslationProgress.empty() {
    return const TranslationProgress(totalBatches: 0, translatedBatches: 0);
  }
}

class BookWithProgress {
  final Book book;
  final TranslationProgress progress;

  const BookWithProgress({required this.book, required this.progress});
}

/// Repository for managing translated chapters in the database
class TranslationRepository {
  final AppDatabase db;

  late final _TranslationRepositoryWriteService _writeService =
      _TranslationRepositoryWriteService(this);
  late final _TranslationRepositoryQueryService _queryService =
      _TranslationRepositoryQueryService(this);
  late final _TranslationRepositoryResetService _resetService =
      _TranslationRepositoryResetService(this);

  TranslationRepository({required this.db});

  Future<void> saveBook({
    required String bookId,
    required String title,
    String? author,
    required String language,
    String? epubPath,
    String? yamlPath,
  }) {
    return saveBookImpl(
      this,
      bookId: bookId,
      title: title,
      author: author,
      language: language,
      epubPath: epubPath,
      yamlPath: yamlPath,
    );
  }

  Future<int> saveChapter({
    required String bookId,
    required int chapterIndex,
    required String title,
    String translatedTitle = '',
    required String originalContent,
    required String htmlPrefix,
    required String htmlSuffix,
    required String sourceHref,
    String? originalFilename,
    required List<String> imageRefs,
  }) {
    return saveChapterImpl(
      this,
      bookId: bookId,
      chapterIndex: chapterIndex,
      title: title,
      translatedTitle: translatedTitle,
      originalContent: originalContent,
      htmlPrefix: htmlPrefix,
      htmlSuffix: htmlSuffix,
      sourceHref: sourceHref,
      originalFilename: originalFilename,
      imageRefs: imageRefs,
    );
  }

  Future<Map<int, int>> saveChaptersBulk({
    required String bookId,
    required List<TranslatableChapter> chapters,
    required Map<String, String> bookMetadata,
  }) {
    return saveChaptersBulkImpl(
      this,
      bookId: bookId,
      chapters: chapters,
      bookMetadata: bookMetadata,
    );
  }

  /// Fills the web pages of a web novel stored before they were kept.
  Future<void> fillSourceUrls({
    required String bookId,
    String? bookUrl,
    required List<TranslatableChapter> chapters,
  }) => _writeService.fillSourceUrls(
    bookId: bookId,
    bookUrl: bookUrl,
    chapters: chapters,
  );

  Future<int> saveBatch({
    required String bookId,
    required int batchIndex,
    required String batchType,
    required String originalText,
    String translatedText = '',
    bool isTranslated = false,
  }) {
    return saveBatchImpl(
      this,
      bookId: bookId,
      batchIndex: batchIndex,
      batchType: batchType,
      originalText: originalText,
      translatedText: translatedText,
      isTranslated: isTranslated,
    );
  }

  Future<void> saveBatchesBulk({
    required String bookId,
    required List<model.TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) {
    return saveBatchesBulkImpl(
      this,
      bookId: bookId,
      batches: batches,
      chapterIdMap: chapterIdMap,
    );
  }

  /// Adds [batches] after the book's last batch (see
  /// [_TranslationRepositoryWriteService.appendBatches]).
  Future<void> appendBatches({
    required String bookId,
    required List<model.TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) {
    return _writeService.appendBatches(
      bookId: bookId,
      batches: batches,
      chapterIdMap: chapterIdMap,
    );
  }

  Future<void> linkChapterToBatch(
    int chapterId,
    int batchId,
    int sequenceOrder,
    int? partNumber,
  ) {
    return linkChapterToBatchImpl(
      this,
      chapterId,
      batchId,
      sequenceOrder,
      partNumber,
    );
  }

  Future<void> saveTranslatedBatch(
    int batchId,
    String translatedText, {
    String summary = '',
    String chapterTitles = '[]',
  }) {
    return saveTranslatedBatchImpl(
      this,
      batchId,
      translatedText,
      summary: summary,
      chapterTitles: chapterTitles,
    );
  }

  Future<List<TranslationBatch>> getBatchesForBook(String bookId) {
    return getBatchesForBookImpl(this, bookId);
  }

  Future<List<model.TranslationBatch>> getBatchesForBookWithChapters(
    String bookId,
  ) {
    return getBatchesForBookWithChaptersImpl(this, bookId);
  }

  Future<TranslationBatch?> getBatchByBookAndIndex(String bookId, int batchIndex) {
    return getBatchByBookAndIndexImpl(this, bookId, batchIndex);
  }

  Future<TranslationBatch?> getBatchById(int batchId) {
    return getBatchByIdImpl(this, batchId);
  }

  Future<List<Chapter>> getChaptersForBatch(int batchId) {
    return getChaptersForBatchImpl(this, batchId);
  }

  Future<List<Chapter>> getTranslatedChaptersForBatch(int batchId) {
    return getTranslatedChaptersForBatchImpl(this, batchId);
  }

  Future<List<TranslationBatch>> getBatchesForChapter(int chapterId) {
    return getBatchesForChapterImpl(this, chapterId);
  }

  Future<List<ChapterBatchJunctionData>> getJunctionsForBatch(int batchId) {
    return getJunctionsForBatchImpl(this, batchId);
  }

  Future<List<ChapterBatchJunctionData>> getJunctionsForChapter(int chapterId) {
    return getJunctionsForChapterImpl(this, chapterId);
  }

  Future<TranslationProgress> getTranslationProgress(String bookId) {
    return getTranslationProgressImpl(this, bookId);
  }

  Future<bool> isChapterFullyTranslated(int chapterId) {
    return isChapterFullyTranslatedImpl(this, chapterId);
  }

  Future<void> markBatchesAsExported(List<int> batchIds) {
    return markBatchesAsExportedImpl(this, batchIds);
  }

  Future<List<Chapter>> getChaptersByBook(String bookId) {
    return getChaptersByBookImpl(this, bookId);
  }

  Future<Chapter?> getChapterByBookAndTitle(String bookId, String title) {
    return getChapterByBookAndTitleImpl(this, bookId, title);
  }

  Future<Chapter?> getChapterByBookAndIndex(String bookId, int chapterIndex) {
    return getChapterByBookAndIndexImpl(this, bookId, chapterIndex);
  }

  Future<void> updateChapterTranslatedTitle(int chapterId, String translatedTitle) {
    return updateChapterTranslatedTitleImpl(this, chapterId, translatedTitle);
  }

  Future<void> updateChapterTranslatedHtml(int chapterId, String html) {
    return updateChapterTranslatedHtmlImpl(this, chapterId, html);
  }

  Future<Book?> getBook(String bookId) {
    return getBookImpl(this, bookId);
  }

  Future<List<Book>> getAllBooks() {
    return getAllBooksImpl(this);
  }

  Future<void> updateTranslatedMetadata(
    String bookId,
    String translatedTitle,
    String translatedAuthor,
  ) {
    return updateTranslatedMetadataImpl(
      this,
      bookId,
      translatedTitle,
      translatedAuthor,
    );
  }

  Future<Map<String, String>?> getTranslatedMetadata(String bookId) {
    return getTranslatedMetadataImpl(this, bookId);
  }

  Future<void> markBatchAsTranslated(int batchId, String translatedText) {
    return markBatchAsTranslatedImpl(this, batchId, translatedText);
  }

  Future<void> resetBatchTranslationById(int batchId) {
    return resetBatchTranslationByIdImpl(this, batchId);
  }

  Future<void> deleteBook(String bookId) {
    return deleteBookImpl(this, bookId);
  }

  Future<List<Chapter>> getTranslatedChaptersForBook(String bookId) {
    return getTranslatedChaptersForBookImpl(this, bookId);
  }

  Future<void> resetChapterTranslation(String bookId, int chapterIndex) {
    return resetChapterTranslationImpl(this, bookId, chapterIndex);
  }

  Future<void> resetChaptersTranslation(String bookId, List<int> chapterIndices) {
    return resetChaptersTranslationImpl(this, bookId, chapterIndices);
  }

  Future<void> resetAllTranslations(String bookId) {
    return resetAllTranslationsImpl(this, bookId);
  }

  Future<void> resetMetadataBatch(String bookId) {
    return resetMetadataBatchImpl(this, bookId);
  }

  Future<void> resetMetadataTranslation(String bookId) {
    return resetMetadataTranslationImpl(this, bookId);
  }

  Future<List<BookWithProgress>> getAllBooksWithProgress() {
    return getAllBooksWithProgressImpl(this);
  }

  Future<int> getTranslatedCharacterCount(String bookId) {
    return getTranslatedCharacterCountImpl(this, bookId);
  }

  Stream<List<Chapter>> watchTranslatedChapters(String bookId) {
    return watchTranslatedChaptersImpl(this, bookId);
  }

  Stream<List<TranslationBatch>> watchTranslatedBatches(String bookId) {
    return watchTranslatedBatchesImpl(this, bookId);
  }

  Future<List<Chapter>> getFullyTranslatedChapters(String bookId) {
    return getFullyTranslatedChaptersImpl(this, bookId);
  }
}
