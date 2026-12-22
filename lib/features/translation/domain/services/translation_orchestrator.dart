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
import '../../../glossary/domain/services/glossary_names.dart';
import '../../../glossary/presentation/providers/glossary_provider.dart';
import '../../../paragraphs/data/chapter_texts.dart';
import '../../../paragraphs/data/earlier_text.dart';
import '../../../paragraphs/data/save_request.dart';
import '../../data/models/translation_batch.dart';
import '../../data/repositories/translation_repository.dart';
import '../request/translation_request.dart';
import '../session/translation_context_settings.dart';
import '../session/translation_session.dart';
import 'constants.dart';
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

  /// How much of the text before a batch its answer is compared with, to
  /// notice a model that copies it.
  static const _earlierCharacters = 2000;

  AppDatabase get _db => translationRepository.db;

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
      );
      return BatchTranslationResult(sentTokens: sent, receivedTokens: received);
    }
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: ''),
        type: DioExceptionType.cancel,
      );
    }

    final request = await _requestFor(batch);
    if (request == null) {
      AppLogger().i('${batch.label} is already translated, skipping.');
      return const BatchTranslationResult();
    }
    final output = await _translate(
      request,
      bookId: bookId,
      glossary: glossary,
      titles: await _titlesFor(bookId, request),
      settings: ref.read(translationContextSettingsProvider),
      cancelToken: cancelToken,
      temperature: temperature,
      languages: languages,
    );
    await _db.saveRequest(output);
    if (output.translated.isNotEmpty) {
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

  /// The request for what [batch] still has to translate, or null when
  /// that is nothing.
  Future<TranslationRequest?> _requestFor(TranslationBatch batch) async {
    final parts = <RequestPart>[];
    for (final part in batch.parts) {
      final chapter = await _db.chapterText(part.chapterId);
      if (chapter == null) continue;
      final wanted = [
        for (final p in chapter.paragraphs)
          if (part.rows.contains(p.id) && (part.again || !p.isTranslated)) p,
      ];
      if (wanted.isEmpty) continue;
      parts.add(RequestPart(chapter: chapter, paragraphs: wanted));
    }
    return parts.isEmpty ? null : TranslationRequest(parts);
  }

  /// The translated titles of the chapters asked for, and of those whose
  /// title the text names.
  Future<List<String>> _titlesFor(
    String bookId,
    TranslationRequest request,
  ) async {
    final asked = {for (final p in request.parts) p.chapter.chapterIndex};
    final text = request.sourceText;
    final titles = <String>{};
    final named = <String>{};
    for (final chapter in await translationRepository.getChaptersByBook(
      bookId,
    )) {
      final translated = chapter.translatedTitle.trim();
      if (translated.isEmpty) continue;
      if (asked.contains(chapter.chapterIndex)) {
        titles.add(translated);
      } else if (chapter.title.trim().isNotEmpty &&
          text.contains(chapter.title.trim())) {
        named.add(translated);
      }
    }
    return {...titles, ...named}.toList();
  }

  Future<RequestOutput> _translate(
    TranslationRequest request, {
    required String bookId,
    required List<GlossaryEntry> glossary,
    required List<String> titles,
    required TranslationContextSettings settings,
    required CancelToken? cancelToken,
    required double temperature,
    required LanguagePair languages,
  }) async {
    if (settings.longContext && aiService.supportsToolCalls) {
      return TranslationSessionService(aiService: aiService, db: _db).translate(
        bookId: bookId,
        request: request,
        glossary: glossary,
        settings: settings,
        chapterTitles: titles,
        cancelToken: cancelToken,
        temperature: temperature,
        languages: languages,
      );
    }
    return TranslationEngine.translateRequest(
      aiService: aiService,
      request: request,
      glossary: glossary,
      chapterTitles: titles,
      earlier: request.nothingToTranslate
          ? const []
          : await _db.earlierText(
              bookId,
              request.place,
              minCharacters: _earlierCharacters,
            ),
      cancelToken: cancelToken,
      temperature: temperature,
      contextLength: settings.contextLength,
      languages: languages,
    );
  }
}
