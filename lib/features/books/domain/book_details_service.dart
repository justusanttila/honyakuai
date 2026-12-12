import 'dart:async';
import 'dart:convert';

import '../../../core/database/app_database.dart';
import '../../../core/language/book_languages.dart';
import '../../../core/language/language_profile.dart';
import '../../../core/language/languages.dart';
import '../../../services/background_work.dart';
import '../../../services/work_notices.dart';
import '../../ai/domain/services/ai_service.dart';
import '../../input/domain/syosetu/syosetu_importer.dart';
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

/// Looks up and translates the synopsis, tags and chapter total of books.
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

  /// Names the translation of [bookId]'s details to [BackgroundWork].
  static Object backgroundWorkKey(String bookId) => ('book details', bookId);

  /// Translates the synopsis and tags into [targetLanguage] (English when
  /// not given) with [ai].
  ///
  /// Like a translation run, it keeps going with the app in the background
  /// under the background work notification, and says when it finished or
  /// failed if nobody was looking.
  Future<void> translate(
    String bookId,
    AIService ai, {
    String targetLanguage = Languages.english,
  }) async {
    final book = await _db.booksDao.getBook(bookId);
    if (book == null) return;
    final key = backgroundWorkKey(bookId);
    BackgroundWork.instance.hold(key, 'Translating the synopsis');
    try {
      await _translate(book, ai, targetLanguage);
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.bookDetails,
          title: 'Synopsis translated',
          message: book.shownTitle,
        ),
      );
    } catch (e) {
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.bookDetails,
          title: 'Synopsis translation failed',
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
  ) async {
    final bookId = book.id;
    final languages = languagesOf(book, targetLanguage);
    final synopsis = (book.synopsis ?? '').trim();
    final tags = book.tagList;
    if (synopsis.isEmpty && tags.isEmpty) return;
    final chapters = await _db.chaptersDao.getChaptersByBook(bookId);
    final about = bookFacts(
      title: book.title,
      translatedTitle: book.translatedTitle,
      author: book.author,
      translatedAuthor: book.translatedAuthor,
      chapterTitles: [
        for (final c in chapters)
          if (c.chapterIndex >= 0) (c.title, c.translatedTitle),
      ],
    );
    final answer = await ai.generateCompletion(
      messages: [
        {
          'role': 'user',
          'content': detailsPrompt(
            book.shownTitle,
            synopsis,
            tags,
            languages: languages,
            about: about,
          ),
        },
      ],
      // Room for a thinking model to think before it answers.
      maxTokens: 8000,
      temperature: 0.3,
    );
    final parsed = parseDetailsAnswer(answer, tagCount: tags.length);
    if (parsed == null) {
      throw const FormatException(
        'The model did not answer with the synopsis and tags as JSON.',
      );
    }
    await _db.booksDao.saveTranslatedDetails(
      bookId,
      synopsis: synopsis.isEmpty ? null : parsed.synopsis,
      tags: tags.isEmpty ? null : parsed.tags,
    );
  }

  static String detailsPrompt(
    String title,
    String synopsis,
    List<String> tags, {
    LanguagePair languages = LanguagePair.japaneseToEnglish,
    String about = '',
  }) {
    final s = languages.source.name;
    final t = languages.target.name;
    final example = languages.source.isJapanese && languages.target.isEnglish
        ? ' (for example 異世界転生 → Reincarnated in another world, 主人公最強 → Overpowered protagonist)'
        : '';
    return '''
Translate the synopsis and tags of the $s web novel "$title" into natural $t for a reader deciding whether to read it.

Keep names as they are romanised elsewhere, keep the synopsis's paragraphs, and leave out links and notices about books, comics or anime adaptations. Translate each tag as a short $t tag$example, in the same order, one for one.

Answer with JSON only, in this shape:
{"synopsis": "…", "tags": ["…", "…"]}

${about.isEmpty ? '' : '$about\n\n'}Synopsis:
${synopsis.isEmpty ? '(none)' : synopsis}

Tags:
${tags.isEmpty ? '(none)' : jsonEncode(tags)}''';
  }

  /// The book's title, author and chapter titles, with their translations
  /// where there are some, so the synopsis names people and places the way
  /// the book's titles already do. Empty when there is nothing to add.
  static String bookFacts({
    required String title,
    String? translatedTitle,
    String? author,
    String? translatedAuthor,
    List<(String, String?)> chapterTitles = const [],
    int maxChapters = 40,
  }) {
    String pair(String original, String? translated) {
      final t = translated?.trim() ?? '';
      return t.isEmpty || t == original.trim()
          ? original.trim()
          : '${original.trim()} → $t';
    }

    final lines = <String>[
      if ((translatedTitle ?? '').trim().isNotEmpty)
        'Title: ${pair(title, translatedTitle)}',
      if ((author ?? '').trim().isNotEmpty)
        'Author: ${pair(author!, translatedAuthor)}',
    ];
    final chapters = [
      for (final (original, translated) in chapterTitles)
        if (original.trim().isNotEmpty) pair(original, translated),
    ];
    if (lines.isEmpty && chapters.isEmpty) return '';
    final shown = chapters.take(maxChapters).toList();
    return [
      'About the book, for context only (do not translate this part):',
      ...lines,
      if (shown.isNotEmpty) ...[
        'Chapter titles${chapters.length > shown.length ? ' (first ${shown.length} of ${chapters.length})' : ''}:',
        ...shown,
      ],
    ].join('\n');
  }

  /// Reads the model's JSON answer; null when it isn't one.
  static ({String synopsis, List<String> tags})? parseDetailsAnswer(
    String answer, {
    required int tagCount,
  }) {
    final start = answer.indexOf('{');
    final end = answer.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    try {
      final decoded = jsonDecode(answer.substring(start, end + 1));
      if (decoded is! Map) return null;
      final synopsis = '${decoded['synopsis'] ?? ''}'.trim();
      final tags = [
        for (final t in decoded['tags'] as List? ?? const []) '$t'.trim(),
      ].where((t) => t.isNotEmpty).toList();
      if (synopsis.isEmpty && tags.isEmpty) return null;
      return (synopsis: synopsis, tags: tags);
    } catch (_) {
      return null;
    }
  }
}
