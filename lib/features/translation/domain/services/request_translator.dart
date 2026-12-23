import 'package:dio/dio.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/language/language_profile.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../paragraphs/data/chapter_texts.dart';
import '../../../paragraphs/data/earlier_text.dart';
import '../../data/models/translation_batch.dart';
import '../request/translation_request.dart';
import '../session/translation_context_settings.dart';
import '../session/translation_session.dart';
import 'constants.dart';
import 'translation_engine.dart';

/// Asks the model for the text of a batch: for a run, and for a chapter
/// translated again from Review.
class RequestTranslator {
  const RequestTranslator({
    required this.aiService,
    required this.db,
    this.conversation = TranslationSessionService.translatorKind,
  });

  final AIService aiService;
  final AppDatabase db;

  /// Which of the book's conversations the requests belong to.
  final String conversation;

  /// How much of the text before a request its answer is compared with, to
  /// notice a model that copies it.
  static const _earlierCharacters = 2000;

  /// The request for what [batch] still has to translate, or null when
  /// that is nothing.
  Future<TranslationRequest?> requestFor(TranslationBatch batch) async {
    final parts = <RequestPart>[];
    for (final part in batch.parts) {
      final chapter = await db.chapterText(part.chapterId);
      if (chapter == null) continue;
      final wanted = [
        for (final p in chapter.paragraphs)
          if (part.rows.contains(p.id) && (part.again || !p.isTranslated)) p,
      ];
      if (wanted.isEmpty) continue;
      parts.add(
        RequestPart(
          chapter: chapter,
          paragraphs: wanted,
          hasSummary: (await db.summariesDao.linesOfChapter(
            part.chapterId,
          )).isNotEmpty,
        ),
      );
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
    for (final chapter in await db.chaptersDao.getChaptersByBook(bookId)) {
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

  TranslationSessionService get _session => TranslationSessionService(
    aiService: aiService,
    db: db,
    kind: conversation,
  );

  /// Forgets the conversation about [bookId], before a run and after a
  /// chapter's own.
  Future<void> startOver(String bookId) => _session.reset(bookId);

  /// Asks the model for [request], in the book's long conversation where the
  /// settings and the model allow it.
  Future<RequestOutput> translate(
    TranslationRequest request, {
    required String bookId,
    required List<GlossaryEntry> glossary,
    required TranslationContextSettings settings,
    CancelToken? cancelToken,
    double temperature = translationTemperature,
    required LanguagePair languages,
  }) async {
    final titles = await _titlesFor(bookId, request);
    if (settings.longContext && aiService.supportsToolCalls) {
      return _session.translate(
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
          : await db.earlierText(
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
