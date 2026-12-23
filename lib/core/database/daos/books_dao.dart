import 'dart:convert';

import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/books_table.dart';

part 'books_dao.g.dart';

@DriftAccessor(tables: [Books])
class BooksDao extends DatabaseAccessor<AppDatabase> with _$BooksDaoMixin {
  BooksDao(super.db);

  /// Insert or update book
  Future<void> upsertBook(BooksCompanion book) async {
    // A series named after the file follows the title the book turns out
    // to have, until it has an English one.
    final title = book.title.present ? book.title.value : null;
    final id = book.id.present ? book.id.value : null;
    if (title != null && id != null) {
      final existing = await getBook(id);
      if (existing != null &&
          existing.title != title &&
          (existing.translatedTitle ?? '').isEmpty) {
        await _renameSeriesAfter(id, title);
      }
    }
    await into(books).insertOnConflictUpdate(book);
  }

  /// Get book by ID
  Future<Book?> getBook(String bookId) async {
    return (select(books)..where((b) => b.id.equals(bookId))).getSingleOrNull();
  }

  Stream<Book?> watchBook(String bookId) =>
      (select(books)..where((b) => b.id.equals(bookId))).watchSingleOrNull();

  /// Get all books
  Future<List<Book>> getAllBooks() async {
    return select(books).get();
  }

  Stream<List<Book>> watchProjectBooks(int projectId) =>
      (select(books)
            ..where((b) => b.projectId.equals(projectId))
            ..orderBy([(b) => OrderingTerm.asc(b.createdAt)]))
          .watch();

  Future<List<Book>> getProjectBooks(int projectId) =>
      (select(books)
            ..where((b) => b.projectId.equals(projectId))
            ..orderBy([(b) => OrderingTerm.asc(b.createdAt)]))
          .get();

  /// The book whose file is at [path], if one was added from there.
  Future<Book?> getBookByPath(String path) async {
    final rows = await (select(
      books,
    )..where((b) => b.epubPath.equals(path))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> setInputStyle(String bookId, String inputStyle) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(inputStyle: Value(inputStyle)),
      );

  /// Notes the file the book still has to be read from.
  Future<void> setPath(String bookId, String path, {String? inputStyle}) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(
          epubPath: Value(path),
          inputStyle: inputStyle == null
              ? const Value.absent()
              : Value(inputStyle),
        ),
      );

  /// Notes that the book needs its file no longer: all of it is stored.
  Future<void> clearPath(String bookId) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        const BooksCompanion(epubPath: Value(null)),
      );

  /// Sets the language the book is written in (a BCP 47 code).
  Future<void> setLanguage(String bookId, String language) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(language: Value(language)),
      );

  /// Marks a book as read in its own language ([readAsIs]) or translated.
  Future<void> setReadAsIs(String bookId, bool readAsIs) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(readAsIs: Value(readAsIs)),
      );

  Future<void> setProject(String bookId, int projectId) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(projectId: Value(projectId)),
      );

  /// Deletes the book's row alone; its chapters and the rest are deleted
  /// by `TranslationRepository.deleteBook`.
  Future<void> deleteBook(String bookId) async {
    await (delete(books)..where((b) => b.id.equals(bookId))).go();
  }

  /// Update last accessed timestamp
  Future<void> updateLastAccessed(String bookId, DateTime timestamp) async {
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(lastAccessedAt: Value(timestamp)),
    );
  }

  /// Follows [bookId] from now, its chapters so far ([seen], when the
  /// site told how many) not counting as new; or stops following it.
  Future<void> setFollowed(String bookId, bool follow, {int? seen}) async {
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        followedAt: Value(follow ? DateTime.now() : null),
        seenChapters: Value(follow ? seen : null),
      ),
    );
  }

  /// Notes that the reader has seen [bookId]'s new chapters: every one its
  /// site has, or [chapters].
  Future<void> markChaptersSeen(String bookId, {int? chapters}) async {
    final book = await getBook(bookId);
    final seen = chapters ?? book?.totalChapters;
    if (book?.followedAt == null || seen == null) return;
    if (book!.seenChapters == seen) return;
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(seenChapters: Value(seen)),
    );
  }

  /// Notes that [bookId] was read through its first [chapters] chapters.
  /// Never lowers it: reading an old chapter again takes nothing back.
  Future<void> raiseChaptersRead(String bookId, int chapters) async {
    await (update(books)..where(
          (b) =>
              b.id.equals(bookId) &
              coalesce([
                b.chaptersRead,
                const Constant(0),
              ]).isSmallerThanValue(chapters),
        ))
        .write(BooksCompanion(chaptersRead: Value(chapters)));
  }

  /// Update translated metadata
  Future<void> updateTranslatedMetadata(
    String bookId,
    String translatedTitle,
    String translatedAuthor,
  ) async {
    await _renameSeriesAfter(bookId, translatedTitle);
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        translatedTitle: Value(translatedTitle),
        translatedAuthor: Value(translatedAuthor),
      ),
    );
  }

  /// Sets the book's English title by hand. An empty title clears it, so
  /// the original title shows again.
  Future<void> setTranslatedTitle(String bookId, String title) async {
    final trimmed = title.trim();
    if (trimmed.isNotEmpty) await _renameSeriesAfter(bookId, trimmed);
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(translatedTitle: Value(trimmed.isEmpty ? null : trimmed)),
    );
  }

  /// Drops the English title and author, so the book shows under its own
  /// again. A series named after the book follows.
  Future<void> clearTranslatedTitle(String bookId) async {
    final book = await getBook(bookId);
    if (book == null) return;
    if ((book.translatedTitle ?? '').isNotEmpty) {
      await _renameSeriesAfter(bookId, book.title);
    }
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      const BooksCompanion(
        translatedTitle: Value(null),
        translatedAuthor: Value(null),
      ),
    );
  }

  /// Drops the English synopsis and tags.
  Future<void> clearTranslatedAbout(String bookId) =>
      (update(books)..where((b) => b.id.equals(bookId))).write(
        const BooksCompanion(
          translatedSynopsis: Value(null),
          translatedTags: Value(null),
        ),
      );

  /// A series made for one book is named after it: when that book gets a
  /// new English title, so does the series, unless it was renamed by hand
  /// or holds other books too.
  Future<void> _renameSeriesAfter(String bookId, String newTitle) async {
    final book = await getBook(bookId);
    final projectId = book?.projectId;
    final title = newTitle.trim();
    if (book == null || projectId == null || title.isEmpty) return;
    await customUpdate(
      'UPDATE projects SET name = ? '
      'WHERE id = ? AND name IN (?, ?) '
      'AND (SELECT COUNT(*) FROM books WHERE project_id = ?) = 1',
      variables: [
        Variable.withString(title),
        Variable.withInt(projectId),
        Variable.withString(book.title),
        Variable.withString(book.translatedTitle ?? book.title),
        Variable.withInt(projectId),
      ],
      updates: {attachedDatabase.projects},
      updateKind: UpdateKind.update,
    );
  }

  /// Get translated metadata
  Future<Map<String, String>?> getTranslatedMetadata(String bookId) async {
    final book = await getBook(bookId);
    if (book == null) return null;
    return {
      'title': book.translatedTitle ?? '',
      'author': book.translatedAuthor ?? '',
    };
  }

  /// Every book, newest opened first.
  Stream<List<Book>> watchAllBooks() => (select(
    books,
  )..orderBy([(b) => OrderingTerm.desc(b.lastAccessedAt)])).watch();

  /// Stores what the novel's site says about it. Null fields keep what is
  /// stored; changed Japanese drops a translation that no longer fits it.
  Future<void> saveDetails(
    String bookId, {
    String? synopsis,
    List<String>? tags,
    int? totalChapters,
    String? storyStatus,
    String? coverUrl,
    DateTime? startedAt,
    DateTime? latestChapterAt,
    DateTime? checkedAt,
  }) => transaction(() async {
    final book = await getBook(bookId);
    if (book == null) return;
    final tagsJson = tags == null ? null : jsonEncode(tags);
    final synopsisChanged =
        synopsis != null && synopsis.trim() != (book.synopsis ?? '').trim();
    final tagsChanged = tagsJson != null && tagsJson != book.tags;
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        synopsis: synopsis == null ? const Value.absent() : Value(synopsis),
        tags: tagsJson == null ? const Value.absent() : Value(tagsJson),
        totalChapters: totalChapters == null
            ? const Value.absent()
            : Value(totalChapters),
        storyStatus: storyStatus == null
            ? const Value.absent()
            : Value(storyStatus),
        coverUrl: coverUrl == null ? const Value.absent() : Value(coverUrl),
        storyStartedAt: startedAt == null
            ? const Value.absent()
            : Value(startedAt),
        latestChapterAt: latestChapterAt == null
            ? const Value.absent()
            : Value(latestChapterAt),
        translatedSynopsis: synopsisChanged
            ? const Value(null)
            : const Value.absent(),
        translatedTags: tagsChanged ? const Value(null) : const Value.absent(),
        detailsUpdatedAt: checkedAt == null
            ? const Value.absent()
            : Value(checkedAt),
      ),
    );
  });

  /// Stores the English synopsis and tags.
  Future<void> saveTranslatedDetails(
    String bookId, {
    String? synopsis,
    List<String>? tags,
  }) async {
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        translatedSynopsis: synopsis == null
            ? const Value.absent()
            : Value(synopsis),
        translatedTags: tags == null
            ? const Value.absent()
            : Value(jsonEncode(tags)),
      ),
    );
  }
}
