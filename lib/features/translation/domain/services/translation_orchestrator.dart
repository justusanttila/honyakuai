import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:epubx/epubx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/language/book_languages.dart';
import '../../../../core/language/language_profile.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/cost_estimator.dart';
import '../../../../core/database/app_database.dart' show Book;
import '../../../ai/domain/services/ai_service.dart';
import '../../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../../../epub/domain/services/epub_pipeline_refactored.dart';
import '../../../epub/domain/services/epub_preprocess_isolate.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../data/models/translatable_chapter.dart';
import '../../data/models/translation_batch.dart';
import '../../data/repositories/translation_repository.dart';
import 'constants.dart';
import 'translation_engine.dart';
import '../../../review/domain/batch_document.dart';
import '../../../review/domain/translation_issue.dart';
import '../session/batch_sizing.dart';
import '../session/translation_context_settings.dart';
import '../session/translation_session.dart';

part 'translation_orchestrator_batch_setup_part.dart';
part 'translation_orchestrator_batch_execution_part.dart';
part 'translation_orchestrator_costing_part.dart';
part 'translation_orchestrator_metadata_part.dart';
part 'translation_orchestrator_shared_part.dart';

class ChapterTranslationResult {
  final int chapterIndex;
  final String title;

  ChapterTranslationResult({
    required this.chapterIndex,
    required this.title,
  });
}

class BatchTranslationResult {
  final int batchId;
  final List<ChapterTranslationResult> chapterResults;
  final int sentTokens;
  final int receivedTokens;

  BatchTranslationResult({
    required this.batchId,
    required this.chapterResults,
    required this.sentTokens,
    required this.receivedTokens,
  });
}

/// Thrown when a batch was translated and saved, but the checks found
/// errors (a lost page, a cut-off answer, ...). The batch stays untranslated
/// with its issues, so the review screen can show it. Retrying the whole run
/// will not help: the engine already retried.
class BatchChecksFailedException implements Exception {
  BatchChecksFailedException({
    required this.batchLabel,
    required this.issues,
    this.sentTokens = 0,
    this.receivedTokens = 0,
  });

  final String batchLabel;
  final List<TranslationIssue> issues;
  final int sentTokens;
  final int receivedTokens;

  @override
  String toString() =>
      'Batch $batchLabel failed checks: ${issues.map((i) => i.describe()).join('; ')}';
}

/// Service responsible for coordinating the translation workflow.
class TranslationOrchestrator {
  final AIService aiService;
  final TranslationRepository translationRepository;
  final EpubPipelineRefactored Function(EpubBook) epubPipelineFactory;

  TranslationOrchestrator({
    required this.aiService,
    required this.translationRepository,
    required this.epubPipelineFactory,
  });

  Future<EpubBook> loadEpubBook(String epubPath) {
    return loadEpubBookImpl(epubPath);
  }

  Map<String, String> extractMetadata(EpubBook book) {
    return extractMetadataImpl(book);
  }

  Future<EpubPreprocessResult> preprocessEpubForTranslation(
    String epubPath, {
    bool oneChapterPerContentBatch = false,
    BatchMeasure? measure,
  }) {
    return preprocessEpubForTranslationImpl(
      epubPath,
      oneChapterPerContentBatch: oneChapterPerContentBatch,
      measure: measure,
    );
  }

  Future<Map<int, int>> saveChaptersToDatabase({
    required String bookId,
    required List<TranslatableChapter> chapters,
    required Map<String, String> bookMetadata,
  }) {
    return saveChaptersToDatabaseImpl(
      this,
      bookId: bookId,
      chapters: chapters,
      bookMetadata: bookMetadata,
    );
  }

  Future<void> saveBatchesToDatabase({
    required String bookId,
    required List<TranslationBatch> batches,
    required Map<int, int> chapterIdMap,
  }) {
    return saveBatchesToDatabaseImpl(
      this,
      bookId: bookId,
      batches: batches,
      chapterIdMap: chapterIdMap,
    );
  }

  Future<(double cost, int tokens)> calculateActualCost(
    String epubPath,
    List<int> selectedBatchIds,
    String model,
  ) {
    return calculateActualCostImpl(this, epubPath, selectedBatchIds, model);
  }

  Future<(int sentTokens, int receivedTokens)> translateMetadataBatch(
    TranslationBatch batch,
    String bookId,
    Map<String, String> bookMetadata,
    List<GlossaryEntry> glossary,
    CancelToken? cancelToken, {
    double temperature = 0.3,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    return translateMetadataBatchImpl(
      this,
      batch,
      bookId,
      bookMetadata,
      glossary,
      cancelToken,
      temperature: temperature,
      languages: languages,
    );
  }

  Future<BatchTranslationResult> translateBatch(
    Map<String, String> bookMetadata,
    TranslationBatch batch,
    List<GlossaryEntry> glossary,
    String bookId,
    String filePath,
    CancelToken? cancelToken,
    Ref ref, {
    double temperature = 0.3,
    int? projectId,
  }) {
    return translateBatchImpl(
      this,
      bookMetadata,
      batch,
      glossary,
      bookId,
      filePath,
      cancelToken,
      ref,
      temperature: temperature,
      projectId: projectId,
    );
  }
}
