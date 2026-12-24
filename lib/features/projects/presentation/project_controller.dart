import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../books/presentation/book_titles_jobs.dart';
import '../../../core/database/app_database.dart';
import '../../../core/language/book_language_detection.dart';
import '../../../core/language/languages.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/book_id.dart';
import '../../../services/app_logger.dart';
import '../../../services/chapter_notices.dart';
import '../../books/domain/book_structure.dart';
import '../../input/domain/book_input_parser.dart';
import '../../input/domain/input_style_registry.dart';
import '../domain/project_library.dart';

final projectLibraryProvider = Provider<ProjectLibrary>(
  (ref) => ProjectLibrary(ref.watch(databaseProvider)),
);

final projectControllerProvider = Provider<ProjectController>(
  (ref) => ProjectController(ref),
);

/// Opens the project and book that were open last. Watched once by the app.
final projectInitializerProvider = FutureProvider<void>(
  (ref) => ref.watch(projectControllerProvider).start(),
);

/// Switches between projects and between the books of a project.
///
/// The open book is always one of the open project's books, so the
/// glossary in use is always that book's series' glossary.
class ProjectController {
  ProjectController(this.ref);

  final Ref ref;

  ProjectLibrary get _library => ref.read(projectLibraryProvider);
  AppDatabase get _db => ref.read(databaseProvider);

  Future<void> start() async {
    try {
      final settings = ref.read(settingsServiceProvider);
      final first = await _db.projectsDao.ensureProject();
      await _library.loadPaths();

      final saved = settings.getCurrentProjectId();
      var current =
          saved != null && await _db.projectsDao.getProject(saved) != null
          ? saved
          : first;

      // The book that was open decides the project: it may have been
      // opened before projects existed.
      final path = settings.getEpubPath();
      if (path != null) {
        final book = await _db.booksDao.getBook(bookIdForPath(path));
        if (book != null) {
          if (book.projectId != null) current = book.projectId!;
          if (book.epubPath == null && !isMissingFilePath(path)) {
            if (await _db.paragraphsDao.bookHasChapters(book.id)) {
              ref.read(epubPathProvider.notifier).state = ProjectLibrary.pathOf(
                book,
              );
              ref.read(epubPathValidProvider.notifier).state = true;
            } else {
              await _library.locate(book, path);
            }
          }
        } else if (isMissingFilePath(path)) {
          await settings.clearEpubPath();
          ref.read(epubPathProvider.notifier).state = null;
        } else if (await File(path).exists()) {
          await _library.addOrOpen(
            projectId: current,
            path: path,
            inputStyle: InputStyleRegistry.findForFile(path)?.id,
          );
        }
      }

      ref.read(currentProjectIdProvider.notifier).state = current;
      await settings.setCurrentProjectId(current);
    } catch (e, st) {
      AppLogger().e(
        'Failed to open the last project',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Opens a project and the book last opened in it.
  Future<void> select(int projectId) async {
    ref.read(currentProjectIdProvider.notifier).state = projectId;
    await ref.read(settingsServiceProvider).setCurrentProjectId(projectId);
    final book = await _library.lastOpened(projectId);
    if (book != null) {
      await openBook(book);
    } else {
      await _closeBook();
    }
  }

  Future<int> create(String name) async {
    final id = await _db.projectsDao.createProject(name);
    await select(id);
    return id;
  }

  Future<void> rename(int projectId, String name) =>
      _db.projectsDao.renameProject(projectId, name);

  /// Deletes a project with its books and glossary, and opens another.
  Future<void> deleteProject(int projectId) async {
    await _library.deleteProject(projectId);
    if (ref.read(currentProjectIdProvider) == projectId) {
      await select(await _db.projectsDao.ensureProject());
    }
  }

  /// Makes [book] the open book on every tab.
  Future<void> openBook(Book book) async {
    final path = ProjectLibrary.pathOf(book);
    BookPaths.remember(path, book.id);
    ref.read(epubPathValidProvider.notifier).state =
        await ProjectLibrary.isUsable(_db, path);
    ref.read(epubPathProvider.notifier).state = path;
    await _db.booksDao.updateLastAccessed(book.id, DateTime.now());
  }

  /// Opens the book stored as [bookId], with its project, wherever the
  /// app is now. Returns false when there is no such book.
  Future<bool> showBook(String bookId) async {
    final book = await _db.booksDao.getBook(bookId);
    if (book == null) return false;
    final projectId = book.projectId;
    if (projectId != null && projectId != ref.read(currentProjectIdProvider)) {
      ref.read(currentProjectIdProvider.notifier).state = projectId;
      await ref.read(settingsServiceProvider).setCurrentProjectId(projectId);
    }
    await openBook(book);
    // Its new chapters are no news any more, on any device.
    await _db.booksDao.markChaptersSeen(bookId);
    unawaited(ChapterNotices.instance.clear(bookId));
    return true;
  }

  /// Opens the series the open book is in now, when a sync round moved the
  /// book to another or deleted the open series: the glossary in use is
  /// always the open book's.
  Future<void> followOpenBook() async {
    final current = ref.read(currentProjectIdProvider);
    if (current == null) return;
    final path = ref.read(epubPathProvider);
    final book = path == null
        ? null
        : await _db.booksDao.getBook(bookIdForPath(path));
    final projectId =
        book?.projectId ??
        (await _db.projectsDao.getProject(current) == null
            ? await _db.projectsDao.ensureProject()
            : current);
    if (projectId == current) return;
    ref.read(currentProjectIdProvider.notifier).state = projectId;
    await ref.read(settingsServiceProvider).setCurrentProjectId(projectId);
  }

  /// Adds the file at [path] as a book of [projectId], or of a series of
  /// its own when that is null, and opens it. A file that is a book
  /// already opens as that book. Throws [BookInOtherProjectException] when
  /// it is a book of another series than [projectId].
  Future<Book> addFile(
    String path, {
    int? projectId,
    bool readAsIs = false,
  }) async {
    final book = await addFileTo(
      projectId,
      path,
      inputStyle: InputStyleRegistry.findForFile(path)?.id,
      readAsIs: readAsIs,
    );
    ref.read(bookTitlesProvider.notifier).onBookAdded(book.id);
    await openBook(book);
    return book;
  }

  /// Adds [path] as a book of [projectId] without opening it, for work
  /// that finishes in the background. With no [projectId] a new book gets
  /// a series of its own, and a book the file already is stays where it is. Throws [BookInOtherProjectException] when the
  /// file is a book of another series than [projectId].
  ///
  /// A new book's chapters, text and pictures are stored right away
  /// (`BookStructure`), so it never needs its file again. When that fails,
  /// the book page tries again as it opens. A file that holds no book the
  /// app could read is not added: [UnreadableBookException] says why.
  ///
  /// With [readAsIs] the book is read in its own language, untranslated.
  /// A new book whose language turns out to be the translation language
  /// is read as is too, since there is nothing to translate it into.
  Future<Book> addFileTo(
    int? projectId,
    String path, {
    String? inputStyle,
    bool readAsIs = false,
  }) async {
    final isNew =
        await _db.booksDao.getBook(await newBookIdForPath(path)) == null;
    final book = await (projectId == null
        ? _library.addInNewSeries(path: path, inputStyle: inputStyle)
        : _library.addOrOpen(
            projectId: projectId,
            path: path,
            inputStyle: inputStyle,
          ));
    try {
      await ref.read(bookStructureProvider).takeFromFile(book.id);
    } on UnreadableBookException {
      if (isNew) {
        // Its series was made for it.
        await (projectId == null
            ? _library.deleteProject(book.projectId!)
            : _library.deleteBook(book.id));
        await ref.read(ownBookFilesProvider).removeUnused(_db, stored: path);
      }
      rethrow;
    } catch (e, st) {
      AppLogger().w(
        'Could not store the chapters of ${book.id}',
        error: e,
        stackTrace: st,
      );
    }
    return _readyToRead(book, readAsIs: readAsIs);
  }

  /// [addFileTo] for web novel [bookId], whose chapters are stored already:
  /// gives it its series, called [title] when it is a new one.
  Future<Book> addNovel(
    int? projectId, {
    required String bookId,
    required String title,
    bool readAsIs = false,
  }) async {
    final book = await (projectId == null
        ? _library.addInNewSeries(
            title: title,
            inputStyle: 'syosetu_html',
            bookId: bookId,
          )
        : _library.addOrOpen(
            projectId: projectId,
            title: title,
            inputStyle: 'syosetu_html',
            bookId: bookId,
          ));
    return _readyToRead(book, readAsIs: readAsIs);
  }

  /// Works out a new book's language, and whether it is only read.
  Future<Book> _readyToRead(Book book, {required bool readAsIs}) async {
    final prefs = ref.read(sharedPreferencesProvider);
    // Detection runs once per book, so a book not looked at before is new.
    final isNew =
        !(prefs.getBool(BookLanguageDetection.prefsKey(book.id)) ?? false);
    var sameLanguage = false;
    try {
      final language = await BookLanguageDetection.ensure(_db, prefs, book.id);
      sameLanguage =
          isNew &&
          Languages.isKnown(language) &&
          Languages.baseOf(language) ==
              Languages.baseOf(ref.read(targetLanguageProvider));
    } catch (e) {
      AppLogger().w('Could not work out the language of ${book.id}: $e');
    }
    if (readAsIs || sameLanguage) {
      await _db.booksDao.setReadAsIs(book.id, true);
    }
    return (await _db.booksDao.getBook(book.id)) ?? book;
  }

  /// Reads a book that still needs its file from the file's new place.
  Future<void> locate(Book book, String path) async {
    await _library.locate(
      book,
      path,
      inputStyle: InputStyleRegistry.findForFile(path)?.id,
    );
    try {
      await ref.read(bookStructureProvider).takeFromFile(book.id);
    } finally {
      final updated = await _db.booksDao.getBook(book.id);
      if (updated != null && _isOpen(book)) await openBook(updated);
    }
  }

  /// Sets [book]'s English title by hand; empty shows the original again.
  Future<void> setBookTitle(Book book, String title) =>
      _db.booksDao.setTranslatedTitle(book.id, title);

  Future<void> deleteBook(Book book) async {
    final wasOpen = _isOpen(book);
    await _library.deleteBook(book.id);
    if (wasOpen) await _closeBook();
  }

  /// Moves a book to another project; from then on it is translated and
  /// checked with that project's glossary.
  Future<void> moveBook(Book book, int projectId) async {
    final wasOpen = _isOpen(book);
    await _library.moveBook(book, projectId);
    if (wasOpen) await _closeBook();
  }

  /// Moves a book into a series of its own, with a copy of its old
  /// series' glossary.
  Future<void> moveToNewSeries(Book book, String name) async {
    final wasOpen = _isOpen(book);
    await _library.moveToNewSeries(book, name);
    if (wasOpen) await _closeBook();
  }

  /// Gives each book of a series but the first a series of its own. The
  /// open book, if it moved, stays open in its new series.
  Future<int> splitSeries(int projectId) async {
    final moved = await _library.splitSeries(projectId);
    for (final book in moved) {
      if (_isOpen(book)) await showBook(book.id);
    }
    return moved.length;
  }

  bool _isOpen(Book book) {
    final path = ref.read(epubPathProvider);
    return path != null && bookIdForPath(path) == book.id;
  }

  Future<void> _closeBook() async {
    await ref.read(settingsServiceProvider).clearEpubPath();
    ref.read(epubPathProvider.notifier).state = null;
    ref.read(epubPathValidProvider.notifier).state = true;
  }
}
