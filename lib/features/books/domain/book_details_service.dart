import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/book_languages.dart';
import '../../../core/language/languages.dart';
import '../../../services/background_work.dart';
import '../../../services/work_notices.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../glossary/data/repositories/glossary_repository.dart';
import '../../input/domain/syosetu/syosetu_importer.dart';
import '../../translation/data/repositories/translation_repository.dart';
import '../../translation/domain/services/translation_orchestrator.dart'
    show translateBookMetadata;
import 'web_novel_details.dart';

/// The details of a book as the book page shows them.
extension BookDetailsOf on Book {
  List<String> get tagList => _decodeList(tags);
  List<String> get translatedTagList => _decodeList(translatedTags);

  /// The English title when there is one, else the original.
  String get shownTitle {
    final english = translatedTitle?.trim() ?? '';
    return english.isEmpty ? title : english;
  }

  bool get isWebNovel => inputStyle == 'syosetu_html';

  /// Whether the synopsis or tags still wait for an English version.
  bool get detailsNeedTranslation =>
      ((synopsis ?? '').trim().isNotEmpty &&
          (translatedSynopsis ?? '').trim().isEmpty) ||
      (tagList.isNotEmpty && translatedTagList.isEmpty);
}

List<String> _decodeList(String? json) {
  if (json == null || json.isEmpty) return const [];
  try {
    final decoded = jsonDecode(json);
    if (decoded is! List) return const [];
    return [for (final v in decoded) '$v'];
  } catch (_) {
    return const [];
  }
}

/// Looks up the synopsis, tags and chapter total of books, and translates
/// them with the titles.
class BookDetailsService {
  BookDetailsService(this._db, {WebNovelDetailsFetcher? fetcher})
    : _fetcher = fetcher;

  final AppDatabase _db;
  WebNovelDetailsFetcher? _fetcher;

  WebNovelDetailsFetcher get fetcher => _fetcher ??= WebNovelDetailsFetcher();

  /// Asks a web novel's site for its details and stores them. Without an
  /// answer, the chapter total falls back to the one the last import saw.
  /// Returns false when the book is no web novel.
  Future<bool> refresh(String bookId) async {
    final book = await _db.booksDao.getBook(bookId);
    if (book == null) return false;
    final novel = await syosetuNovelOfFile(book.epubPath);
    if (novel == null) return false;
    WebNovelDetails? details;
    try {
      details = await fetcher.fetch(novel);
    } catch (_) {
      details = null;
    }
    final listed = details?.totalChapters ?? await _listedInFile(book);
    await _db.booksDao.saveDetails(
      bookId,
      synopsis: details?.synopsis,
      tags: details?.tags,
      totalChapters: listed,
      storyStatus: details?.status,
      coverUrl: details?.coverUrl,
      startedAt: details?.startedAt,
      latestChapterAt: details?.latestChapterAt,
      checkedAt: details == null ? null : DateTime.now(),
    );
    return details != null;
  }

  /// Stores what an import learnt: the chapters its table of contents
  /// listed.
  Future<void> recordImport(String bookId, int listedChapters) =>
      _db.booksDao.saveDetails(bookId, totalChapters: listedChapters);

  static Future<int?> _listedInFile(Book book) =>
      listedEpisodesOfFile(book.epubPath);

  /// How many chapter titles Translate book details does, the first ones
  /// still untranslated: enough for the book page's list to read in the
  /// translation, while the rest wait for a run's Book Metadata batch.
  static const detailsChapterTitles = 10;

  /// Names the translation of [bookId]'s details to [BackgroundWork].
  static Object backgroundWorkKey(String bookId) => ('book details', bookId);

  /// Translates the book's title, author, synopsis, tags and first
  /// [detailsChapterTitles] chapter titles into [targetLanguage] (English
  /// when not given) with [ai], with the request of a run's "Book metadata"
  /// batch.
  ///
  /// Like a translation run, it keeps going with the app in the background
  /// under the background work notification, and says when it finished or
  /// failed if nobody was looking.
  Future<void> translate(
    String bookId,
    AIService ai, {
    String targetLanguage = Languages.english,
    CancelToken? cancelToken,
  }) async {
    final book = await _db.booksDao.getBook(bookId);
    if (book == null) return;
    final key = backgroundWorkKey(bookId);
    BackgroundWork.instance.hold(key, 'Translating the book details');
    try {
      await _translate(book, ai, targetLanguage, cancelToken);
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.bookDetails,
          title: 'Book details translated',
          message: book.shownTitle,
        ),
      );
    } catch (e) {
      // Stopped as the account's library closes: nothing to tell.
      if (cancelToken?.isCancelled ?? false) rethrow;
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.bookDetails,
          title: 'Book details not translated',
          message: '${book.shownTitle}: $e',
        ),
      );
      rethrow;
    } finally {
      BackgroundWork.instance.release(key);
    }
  }

  Future<void> _translate(
    Book book,
    AIService ai,
    String targetLanguage,
    CancelToken? cancelToken,
  ) async {
    final glossary = await GlossaryRepository(
      database: _db,
    ).fetchGlossary(projectId: book.projectId);
    await translateBookMetadata(
      repo: TranslationRepository(db: _db),
      ai: ai,
      bookId: book.id,
      originalTitle: book.title,
      originalAuthor: book.author ?? 'Unknown Author',
      glossary: glossary,
      languages: languagesOf(book, targetLanguage),
      maxTitles: detailsChapterTitles,
      cancelToken: cancelToken,
    );
  }
}
