import 'dart:convert';
import 'dart:isolate';

import 'package:drift/drift.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/language/languages.dart';
import '../../../../services/app_logger.dart';
import '../../../books/domain/book_details_service.dart' show BookDetailsOf;
import '../../../input/domain/syosetu/chapter_numbers.dart';
import '../../../paragraphs/domain/source_lines.dart';
import '../models/translatable_chapter.dart';

/// Stores books with their chapters, and takes translations off them.
class TranslationRepository {
  TranslationRepository({required this.db});

  final AppDatabase db;

  Future<void> saveBook({
    required String bookId,
    required String title,
    String? author,
    required String language,
    String? yamlPath,
  }) async {
    final existing = await db.booksDao.getBook(bookId);
    await db.booksDao.upsertBook(
      BooksCompanion.insert(
        id: bookId,
        title: title,
        author: Value(author),
        // A book keeps the language it was added with (detected, or chosen
        // by hand); only a new row takes [language].
        language: existing?.language ?? language,
        epubPath: Value(existing?.epubPath),
        yamlPath: Value(yamlPath),
        translatedTitle: Value(existing?.translatedTitle),
        translatedAuthor: Value(existing?.translatedAuthor),
        createdAt: DateTime.now(),
        lastAccessedAt: DateTime.now(),
      ),
    );
  }

  /// Stores the book and those of [chapters] it doesn't have, each with its
  /// text as paragraphs. Returns every chapter's row id by its index.
  Future<Map<int, int>> saveChaptersBulk({
    required String bookId,
    required List<TranslatableChapter> chapters,
    required Map<String, String> bookMetadata,
  }) async {
    await saveBook(
      bookId: bookId,
      title: bookMetadata['title']!,
      author: bookMetadata['author'],
      language: Languages.unknown,
    );
    return addChapters(
      bookId: bookId,
      chapters: chapters,
      sourceUrl: bookMetadata['sourceUrl'],
    );
  }

  /// Stores those of [chapters] that [bookId], which is stored already,
  /// doesn't have, and leaves the book itself as it is. Returns every
  /// chapter's row id by its index.
  Future<Map<int, int>> addChapters({
    required String bookId,
    required List<TranslatableChapter> chapters,
    String? sourceUrl,
  }) async {
    final lines = await _linesOf([for (final c in chapters) c.htmlContent]);

    return db.transaction(() async {
      final ids = <int, int>{
        for (final chapter in await db.chaptersDao.getChaptersByBook(bookId))
          chapter.chapterIndex: chapter.id,
      };
      for (final (i, chapter) in chapters.indexed) {
        final index = chapterIndexOf(chapter.id) ?? i;
        if (ids.containsKey(index)) continue;
        final id = ids[index] = await db.chaptersDao.insertChapter(
          ChaptersCompanion.insert(
            bookId: bookId,
            chapterIndex: index,
            title: chapter.title,
            translatedTitle: '',
            htmlPrefix: chapter.htmlPrefix,
            htmlSuffix: chapter.htmlSuffix,
            sourceHref: chapter.sourceHref,
            originalFilename: Value(chapter.originalFilename),
            imageRefs: jsonEncode(chapter.imageRefs),
            sourceUrl: Value(chapter.sourceUrl),
            siteNumber: Value(_siteNumber(index, chapter)),
          ),
        );
        await db.paragraphsDao.insertLines(id, lines[i]);
      }
      await _fillBookSourceUrl(bookId, sourceUrl);
      return ids;
    });
  }

  /// The chapter's number on its site, when that has to be kept because
  /// nothing else says it.
  static int? _siteNumber(int index, TranslatableChapter chapter) {
    final number = chapter.siteNumber;
    return number == impliedSiteNumber(index, chapter.sourceUrl)
        ? null
        : number;
  }

  /// Text enough to notice while it is read into paragraphs: a whole book
  /// is read away from the screen's thread.
  static const _readAside = 200000;

  static Future<List<List<({String text, bool gapBefore})>>> _linesOf(
    List<String> pages,
  ) async {
    final length = pages.fold(0, (sum, page) => sum + page.length);
    return length < _readAside
        ? _readLines(pages)
        : await Isolate.run(() => _readLines(pages));
  }

  static List<List<({String text, bool gapBefore})>> _readLines(
    List<String> pages,
  ) => [
    for (final page in pages)
      [
        for (final line in sourceLinesOf(page))
          (text: line.text, gapBefore: line.gapBefore),
      ],
  ];

  Future<void> _fillBookSourceUrl(String bookId, String? url) async {
    if (url == null || url.isEmpty) return;
    await (db.update(db.books)
          ..where((b) => b.id.equals(bookId) & b.sourceUrl.isNull()))
        .write(BooksCompanion(sourceUrl: Value(url)));
  }

  /// Notes the site pages and numbers of a web novel stored before they
  /// were kept: the book's page from [bookUrl], each chapter's from the
  /// chapter parsed from its file at the same place. Only empty ones are
  /// filled.
  Future<void> fillSourceUrls({
    required String bookId,
    String? bookUrl,
    required List<TranslatableChapter> chapters,
  }) => db.transaction(() async {
    await _fillBookSourceUrl(bookId, bookUrl);
    for (final (i, chapter) in chapters.indexed) {
      final index = chapterIndexOf(chapter.id) ?? i;
      final number = _siteNumber(index, chapter);
      if (number != null) {
        await (db.update(db.chapters)..where(
              (c) =>
                  c.bookId.equals(bookId) &
                  c.chapterIndex.equals(index) &
                  c.siteNumber.isNull(),
            ))
            .write(ChaptersCompanion(siteNumber: Value(number)));
      }
      final url = chapter.sourceUrl;
      if (url == null) continue;
      await (db.update(db.chapters)..where(
            (c) =>
                c.bookId.equals(bookId) &
                c.chapterIndex.equals(index) &
                c.sourceUrl.isNull(),
          ))
          .write(ChaptersCompanion(sourceUrl: Value(url)));
    }
  });

  static final _indexInId = RegExp(r'ch(?:apter)?[-_](\d+)');

  /// The chapter's place in the book from the id its parser gave it
  /// (`ch_5`, `chapter_5`).
  static int? chapterIndexOf(String chapterId) =>
      int.tryParse(_indexInId.firstMatch(chapterId)?.group(1) ?? '');

  Future<List<Chapter>> getChaptersByBook(String bookId) =>
      db.chaptersDao.getChaptersByBook(bookId);

  Future<Chapter?> getChapterByBookAndIndex(String bookId, int chapterIndex) =>
      db.chaptersDao.getChapterByBookAndIndex(bookId, chapterIndex);

  Future<void> updateChapterTranslatedTitle(
    int chapterId,
    String translatedTitle,
  ) => db.chaptersDao.updateTranslatedTitle(chapterId, translatedTitle);

  Future<Book?> getBook(String bookId) => db.booksDao.getBook(bookId);

  Future<List<Book>> getAllBooks() => db.booksDao.getAllBooks();

  Future<void> updateTranslatedMetadata(
    String bookId,
    String translatedTitle,
    String translatedAuthor,
  ) => db.booksDao.updateTranslatedMetadata(
    bookId,
    translatedTitle,
    translatedAuthor,
  );

  Future<Map<String, String>?> getTranslatedMetadata(String bookId) =>
      db.booksDao.getTranslatedMetadata(bookId);

  /// Whether the book's title, its synopsis and tags, and every chapter
  /// title worth translating have their translation; with [chapters], only
  /// the book's title and the titles of those, by index.
  Future<bool> bookDetailsTranslated(
    String bookId, {
    Set<int>? chapters,
  }) async {
    final book = await getBook(bookId);
    if (book == null) return false;
    final titles = [
      for (final chapter in await getChaptersByBook(bookId))
        if (chapters == null || chapters.contains(chapter.chapterIndex))
          (title: chapter.title, translated: chapter.translatedTitle),
    ];
    return chapters == null
        ? bookDetailsDone(book, titles)
        : (book.translatedTitle ?? '').trim().isNotEmpty && titlesDone(titles);
  }

  /// Whether a title of [chapters] of book [bookId], or of any when null,
  /// waits for its translation.
  Future<bool> chapterTitlesMissing(String bookId, Set<int>? chapters) async =>
      !titlesDone([
        for (final chapter in await getChaptersByBook(bookId))
          if (chapters == null || chapters.contains(chapter.chapterIndex))
            (title: chapter.title, translated: chapter.translatedTitle),
      ]);

  /// [bookDetailsTranslated] for a book and chapter titles at hand.
  static bool bookDetailsDone(
    Book book,
    Iterable<({String title, String translated})> titles,
  ) =>
      (book.translatedTitle ?? '').trim().isNotEmpty &&
      !book.detailsNeedTranslation &&
      titlesDone(titles);

  /// Whether none of the chapter [titles] waits for its translation.
  static bool titlesDone(
    Iterable<({String title, String translated})> titles,
  ) => titles.every(
    (t) => t.translated.trim().isNotEmpty || !isTitleToTranslate(t.title),
  );

  static final _shortNumber = RegExp(r'^\d{1,2}$');

  /// Whether a chapter's title says something: a bare number needs no
  /// translation.
  static bool isTitleToTranslate(String title) {
    final text = title.trim();
    return text.isNotEmpty && !_shortNumber.hasMatch(text);
  }

  Future<void> deleteBook(String bookId) => db.transaction(() async {
    try {
      await db.paragraphsDao.deleteByBook(bookId);
      await db.chaptersDao.deleteChaptersByBook(bookId);
      await (db.delete(
        db.aiSessions,
      )..where((s) => s.bookId.equals(bookId))).go();
      await (db.delete(
        db.bookImages,
      )..where((i) => i.bookId.equals(bookId))).go();
      // The glossary belongs to the project, not to the book, so it stays.
      await db.booksDao.deleteBook(bookId);
    } catch (e) {
      AppLogger().e('Error deleting book $bookId: $e');
      rethrow;
    }
  });

  /// Takes the translation off the chapters at [chapterIndices].
  Future<void> resetChaptersTranslation(
    String bookId,
    Iterable<int> chapterIndices,
  ) async {
    final wanted = chapterIndices.toSet();
    await db.paragraphsDao.clearTranslations([
      for (final chapter in await getChaptersByBook(bookId))
        if (wanted.contains(chapter.chapterIndex)) chapter.id,
    ]);
  }

  /// Takes the translation off the whole text and every chapter title. The
  /// book keeps its translated title until the next run gives it a new one.
  Future<void> resetAllTranslations(String bookId) => db.transaction(() async {
    final chapters = await getChaptersByBook(bookId);
    await db.paragraphsDao.clearTranslations([
      for (final chapter in chapters) chapter.id,
    ]);
    await _clearTitles(chapters);
  });

  /// Takes the translation off every chapter title.
  Future<void> resetChapterTitles(String bookId) =>
      db.transaction(() async => _clearTitles(await getChaptersByBook(bookId)));

  Future<void> _clearTitles(List<Chapter> chapters) async {
    for (final chapter in chapters) {
      if (chapter.translatedTitle.isEmpty) continue;
      await db.chaptersDao.updateTranslatedTitle(chapter.id, '');
    }
  }
}
