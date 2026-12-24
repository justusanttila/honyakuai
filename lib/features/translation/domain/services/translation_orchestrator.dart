import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/language/book_languages.dart';
import '../../../../core/language/language_profile.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/text/furigana.dart';
import '../../../../services/app_logger.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../../../glossary/data/models/glossary.dart';
import '../../../glossary/data/repositories/glossary_repository.dart';
import '../../../glossary/domain/services/glossary_names.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../paragraphs/data/save_request.dart';
import '../../data/models/translation_batch.dart';
import '../../data/repositories/translation_repository.dart';
import '../request/translation_request.dart';
import '../session/translation_context_settings.dart';
import 'constants.dart';
import 'request_translator.dart';
import 'translation_engine.dart';

part 'translation_orchestrator_glossary_part.dart';
part 'translation_orchestrator_metadata_part.dart';

class BatchTranslationResult {
  const BatchTranslationResult({this.sentTokens = 0, this.receivedTokens = 0});

  final int sentTokens;
  final int receivedTokens;
}

/// Thrown when a batch came back with some paragraphs missing after every
/// try. The rest of it is saved, and Review marks the missing ones. Trying
/// the whole batch again would not help: the engine already asked again.
class IncompleteTranslationException implements Exception {
  IncompleteTranslationException({
    required this.batch,
    required this.missing,
    this.reason,
    this.sentTokens = 0,
    this.receivedTokens = 0,
  });

  /// What is still to be translated, to ask for only that.
  final TranslationBatch batch;

  /// How many paragraphs have no translation, by the chapter's index.
  final Map<int, int> missing;

  /// What was wrong with the last answer.
  final String? reason;
  final int sentTokens;
  final int receivedTokens;

  /// The failure as the run's card shows it.
  String get message => [
    for (final MapEntry(key: chapter, value: count) in missing.entries)
      'Chapter ${chapter + 1}: $count '
          '${count == 1 ? 'paragraph was' : 'paragraphs were'} not translated.',
    ?reason,
  ].join('\n');

  @override
  String toString() => '${batch.label} is not complete: $message';
}

/// Translates the batches of a run and stores what comes back.
class TranslationOrchestrator {
  TranslationOrchestrator({
    required this.aiService,
    required this.translationRepository,
  });

  final AIService aiService;
  final TranslationRepository translationRepository;

  AppDatabase get _db => translationRepository.db;

  late final _requests = RequestTranslator(aiService: aiService, db: _db);

  /// Begins a run over [bookId] with a conversation of its own, so the
  /// batches follow the text as it is now, with the corrections made since
  /// the last run.
  Future<void> beginRun(String bookId) => _requests.startOver(bookId);

  /// Brings [glossary], the run's own list, up to what is stored for
  /// [projectId]: a term corrected while the run goes on holds from the
  /// next batch, and isn't written over with what it was before.
  Future<void> _followGlossary(
    List<GlossaryEntry> glossary,
    int? projectId,
  ) async {
    if (projectId == null) return;
    final stored = await GlossaryRepository(
      database: _db,
    ).fetchGlossary(projectId: projectId);
    glossary
      ..clear()
      ..addAll(stored);
  }

  /// Translates [batch] of book [bookId] and saves it. New terms the model
  /// names join [glossary], the run's own list, and the glossary of
  /// [projectId] (the open project when null).
  ///
  /// Throws [IncompleteTranslationException] when some of it has no
  /// translation after every try; the rest is saved then.
  Future<BatchTranslationResult> translateBatch(
    TranslationBatch batch, {
    required String bookId,
    required List<GlossaryEntry> glossary,
    required Ref ref,
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    int? projectId,
  }) async {
    final languages = await languagesOfBook(
      _db,
      bookId,
      ref.read(targetLanguageProvider),
    );
    if (batch.isBookDetails) {
      final book = await translationRepository.getBook(bookId);
      final (sent, received) = await translateBookMetadata(
        repo: translationRepository,
        ai: aiService,
        bookId: bookId,
        originalTitle: book?.title ?? 'Unknown Title',
        originalAuthor: book?.author ?? 'Unknown Author',
        glossary: glossary,
        cancelToken: cancelToken,
        temperature: temperature,
        languages: languages,
        parts: {
          BookDetailsPart.title,
          BookDetailsPart.chapterTitles,
          if (batch.titlesOf == null) BookDetailsPart.about,
        },
        onlyChapters: batch.titlesOf,
      );
      return BatchTranslationResult(sentTokens: sent, receivedTokens: received);
    }
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    await _followGlossary(glossary, projectId);
    final request = await _requests.requestFor(batch);
    if (request == null) {
      AppLogger().i('${batch.label} is already translated, skipping.');
      return const BatchTranslationResult();
    }
    final output = await _requests.translate(
      request,
      bookId: bookId,
      glossary: glossary,
      settings: ref.read(translationContextSettingsProvider),
      cancelToken: cancelToken,
      temperature: temperature,
      languages: languages,
    );
    await _db.saveRequest(output);
    if (output.translated.isNotEmpty) {
      // Again: the model may have been at it for minutes.
      await _followGlossary(glossary, projectId);
      await _takeGlossaryEntries(
        output,
        glossary,
        ref.read(glossaryManagerProvider.notifier),
        projectId: projectId,
      );
    }
    if (!output.isComplete) {
      final missing = <int, int>{};
      for (final p in output.untranslated) {
        missing[p.chapterIndex] = (missing[p.chapterIndex] ?? 0) + 1;
      }
      final open = {for (final p in output.untranslated) p.id};
      throw IncompleteTranslationException(
        batch: batch.only(open),
        missing: missing,
        reason: output.failure,
        sentTokens: output.inputTokens,
        receivedTokens: output.outputTokens,
      );
    }
    return BatchTranslationResult(
      sentTokens: output.inputTokens,
      receivedTokens: output.outputTokens,
    );
  }
}
