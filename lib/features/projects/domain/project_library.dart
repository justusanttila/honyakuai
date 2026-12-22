import 'dart:io';

import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/daos/projects_dao.dart';
import '../../../core/language/languages.dart';
import '../../../core/utils/book_id.dart';
import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../../books/domain/book_details_service.dart';

/// Thrown when a file is added that is already a book of another project.
class BookInOtherProjectException implements Exception {
  BookInOtherProjectException(this.book, this.projectName);
  final Book book;
  final String projectName;

  @override
  String toString() =>
      '"${book.title}" is already a book in the series "$projectName".';
}

/// The projects and the books in them.
///
/// A project is one series: it owns a glossary and any number of books.
/// Each book keeps its own text, review notes and assistant chat, so
/// every book of a project can be opened for review and editing.
class ProjectLibrary {
  ProjectLibrary(this.db);

  final AppDatabase db;

  /// Loads where each book's file is, so a moved file still opens its book.
  Future<void> loadPaths() async {
    BookPaths.clear();
    for (final book in await db.booksDao.getAllBooks()) {
      BookPaths.remember(pathOf(book), book.id);
    }
  }

  /// The book for the file at [path] (or stored as [bookId] when the
  /// caller already knows it), added to [projectId] when the book is new. Throws [BookInOtherProjectException] when the file belongs to
  /// a book of a different project.
  Future<Book> addOrOpenFile({
    required int projectId,
    required String path,
    String? inputStyle,
    String? bookId,
  }) async {
    final id = bookId ?? await newBookIdForPath(path);
    final existing = await db.booksDao.getBook(id);
    if (existing != null) {
      if (existing.projectId != null && existing.projectId != projectId) {
        final project = await db.projectsDao.getProject(existing.projectId!);
        if (project != null) {
          throw BookInOtherProjectException(existing, project.name);
        }
      }
      // A book stored before paths were kept, or left outside a project.
      await db.booksDao.setPath(id, path, inputStyle: inputStyle);
      await db.booksDao.setProject(id, projectId);
    } else {
      final now = DateTime.now();
      await db.booksDao.upsertBook(
        BooksCompanion.insert(
          id: id,
          title: fileTitle(path),
          // Worked out from the text once it is stored
          // (BookLanguageDetection).
          language: Languages.unknown,
          epubPath: Value(path),
          projectId: Value(projectId),
          inputStyle: Value(inputStyle),
          createdAt: now,
          lastAccessedAt: now,
        ),
      );
    }
    BookPaths.remember(path, id);
    await db.booksDao.updateLastAccessed(id, DateTime.now());
    return (await db.booksDao.getBook(id))!;
  }

  /// The book for the file at [path]: a book it already is stays in its
  /// series; a new one gets a series of its own named [seriesName] (the
  /// file's title when null).
  Future<Book> addInNewSeries({
    required String path,
    String? seriesName,
    String? inputStyle,
    String? bookId,
  }) async {
    final id = bookId ?? await newBookIdForPath(path);
    final existing = await db.booksDao.getBook(id);
    final projectId =
        existing?.projectId ??
        await db.projectsDao.createProject(
          (seriesName ?? '').trim().isNotEmpty
              ? seriesName!.trim()
              : fileTitle(path),
        );
    return addOrOpenFile(
      projectId: projectId,
      path: path,
      inputStyle: inputStyle,
      bookId: id,
    );
  }

  /// Points a book at the file's new place. The book keeps its
  /// translation, review state and chat.
  Future<void> locate(Book book, String path, {String? inputStyle}) async {
    final other = await db.booksDao.getBook(await newBookIdForPath(path));
    if (other != null && other.id != book.id) {
      throw ArgumentError('That file is already the book "${other.title}".');
    }
    await db.booksDao.setPath(book.id, path, inputStyle: inputStyle);
    BookPaths.remember(path, book.id);
  }

  Future<void> moveBook(Book book, int projectId) =>
      db.booksDao.setProject(book.id, projectId);

  /// Moves [book] into a new series of its own, named after it, with a copy
  /// of its old series' glossary and choices so its names keep their
  /// English, on the
  /// shelves the old series is on. Returns
  /// the new series' id.
  Future<int> moveToNewSeries(Book book, String name) =>
      db.transaction(() async {
        final id = await db.projectsDao.createProject(name);
        final from = book.projectId;
        if (from != null) {
          final entries = await db.glossaryDao.getProjectUserEntries(from);
          await db.glossaryDao.batchInsertEntries([
            for (final e in entries)
              e
                  .toCompanion(false)
                  .copyWith(id: const Value.absent(), projectId: Value(id)),
          ]);
          final series = await db.projectsDao.getProject(from);
          await db.projectsDao.setHonorifics(id, series?.honorifics);
          // The book stays on the shelves it was on.
          await db.shelvesDao.copyShelves(from, id);
        }
        await db.booksDao.setProject(book.id, id);
        return id;
      });

  /// Gives every book of [projectId] but the first a series of its own,
  /// named after it, with a copy of the series' glossary, for series that
  /// held several unrelated stories. The first book keeps the series; when
  /// that still has the name the app gave it, it is named after the book.
  /// Returns the books that moved.
  Future<List<Book>> splitSeries(int projectId) => db.transaction(() async {
    final books = await db.booksDao.getProjectBooks(projectId);
    if (books.length < 2) return const <Book>[];
    final moved = books.skip(1).toList();
    for (final book in moved) {
      await moveToNewSeries(book, book.shownTitle);
    }
    final project = await db.projectsDao.getProject(projectId);
    if (project?.name == ProjectsDao.firstProjectName) {
      await db.projectsDao.renameProject(projectId, books.first.shownTitle);
    }
    return moved;
  });

  /// Deletes a book's stored text, translation and chat. The project's
  /// glossary and the file itself stay.
  Future<void> deleteBook(String bookId) async {
    await db.transaction(() async {
      await db.paragraphsDao.deleteByBook(bookId);
      await db.chaptersDao.deleteChaptersByBook(bookId);
      await (db.delete(
        db.aiSessions,
      )..where((s) => s.bookId.equals(bookId))).go();
      await (db.delete(
        db.bookImages,
      )..where((i) => i.bookId.equals(bookId))).go();
      await db.booksDao.deleteBook(bookId);
    });
    BookPaths.forget(bookId);
    try {
      await BookImageStore(db).removeUnused();
    } catch (e) {
      AppLogger().w('Could not remove unused pictures: $e');
    }
  }

  /// Deletes a project with its books and its glossary.
  Future<void> deleteProject(int projectId) async {
    for (final book in await db.booksDao.getProjectBooks(projectId)) {
      await deleteBook(book.id);
    }
    await db.projectsDao.deleteProject(projectId);
  }

  /// The most recently opened book of a project, if it has any.
  Future<Book?> lastOpened(int projectId) async {
    final books = await db.booksDao.getProjectBooks(projectId);
    if (books.isEmpty) return null;
    return books.reduce(
      (a, b) => b.lastAccessedAt.isAfter(a.lastAccessedAt) ? b : a,
    );
  }

  /// The path a book is opened by: its file's, or a stand-in when the app
  /// has no record of the file.
  static String pathOf(Book book) => book.epubPath ?? missingFilePath(book.id);

  /// A file name without its folder and extension, used as a book's title
  /// until the file has been read.
  static String fileTitle(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  static Future<bool> fileExists(String? path) async =>
      path != null && await File(path).exists();

  /// Whether the book opened by [path] can be read and translated: its
  /// file is there, or its chapters are stored, which is all it needs.
  static Future<bool> isUsable(AppDatabase db, String path) async {
    if (!isMissingFilePath(path) && await fileExists(path)) return true;
    final id = isMissingFilePath(path)
        ? path.substring('missing-file:'.length)
        : (await db.booksDao.getBookByPath(path))?.id ?? bookIdForPath(path);
    return db.paragraphsDao.bookHasChapters(id);
  }
}
