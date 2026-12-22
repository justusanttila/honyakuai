import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/settings_provider.dart';
import 'book_details_service.dart';

/// How the library lists its series and books.
enum LibrarySort {
  /// The series read most recently first.
  recent('Recently read'),

  /// By shown title, A to Z.
  title('Title (A–Z)');

  const LibrarySort(this.label);

  final String label;
}

/// The library's sort choice, kept in prefs as `library_sort`.
class LibrarySortNotifier extends StateNotifier<LibrarySort> {
  LibrarySortNotifier(this._prefs) : super(_read(_prefs));

  final SharedPreferences _prefs;

  static const key = 'library_sort';

  static LibrarySort _read(SharedPreferences prefs) =>
      LibrarySort.values.asNameMap()[prefs.getString(key)] ??
      LibrarySort.recent;

  void set(LibrarySort sort) {
    state = sort;
    _prefs.setString(key, sort.name);
  }
}

final librarySortProvider =
    StateNotifierProvider<LibrarySortNotifier, LibrarySort>(
      (ref) => LibrarySortNotifier(ref.watch(sharedPreferencesProvider)),
    );

/// When [book] was last read, or else added. Opening a book to look at it
/// leaves it where it was.
DateTime bookRecency(Book book, Map<String, DateTime> lastRead) =>
    lastRead[book.id] ?? book.createdAt;

/// The name a series shows in the library: a series of one book is shown as
/// that book.
String seriesShownName(Project project, List<Book> books) =>
    books.length == 1 ? books.single.shownTitle : project.name;

/// Orders [projects] for the library. [byProject] holds each series' books.
/// Series without books keep their place at the end, by name.
List<Project> orderSeries(
  List<Project> projects,
  Map<int?, List<Book>> byProject,
  LibrarySort sort,
  Map<String, DateTime> lastRead,
) {
  int byName(Project a, Project b) {
    final na = seriesShownName(a, byProject[a.id] ?? const []).toLowerCase();
    final nb = seriesShownName(b, byProject[b.id] ?? const []).toLowerCase();
    final c = na.compareTo(nb);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  DateTime? recency(Project p) {
    DateTime? latest;
    for (final book in byProject[p.id] ?? const <Book>[]) {
      final at = bookRecency(book, lastRead);
      if (latest == null || at.isAfter(latest)) latest = at;
    }
    return latest;
  }

  final recent = {for (final p in projects) p.id: recency(p)};
  return [...projects]..sort((a, b) {
    final la = recent[a.id];
    final lb = recent[b.id];
    if (la == null || lb == null || sort == LibrarySort.title) {
      if (la == null && lb != null) return 1;
      if (lb == null && la != null) return -1;
      return byName(a, b);
    }
    final c = lb.compareTo(la);
    return c != 0 ? c : byName(a, b);
  });
}

/// The book read most recently. Only when no book has been read yet is it
/// the one opened last: opening a book to check something doesn't take the
/// place of the one being read.
Book? lastReadBook(List<Book> books, Map<String, DateTime> lastRead) {
  Book? best;
  DateTime? bestAt;
  for (final book in books) {
    final at = lastRead[book.id];
    if (at != null && (bestAt == null || at.isAfter(bestAt))) {
      best = book;
      bestAt = at;
    }
  }
  if (best != null) return best;
  for (final book in books) {
    if (best == null || book.lastAccessedAt.isAfter(best.lastAccessedAt)) {
      best = book;
    }
  }
  return best;
}

/// Whether the library shows its books as a grid of covers instead of
/// rows, kept in prefs as `library_covers`.
class LibraryCoversNotifier extends StateNotifier<bool> {
  LibraryCoversNotifier(this._prefs) : super(_prefs.getBool(key) ?? false);

  final SharedPreferences _prefs;

  static const key = 'library_covers';

  void set(bool covers) {
    state = covers;
    _prefs.setBool(key, covers);
  }
}

final libraryCoversProvider =
    StateNotifierProvider<LibraryCoversNotifier, bool>(
      (ref) => LibraryCoversNotifier(ref.watch(sharedPreferencesProvider)),
    );

/// Whether All lists the series under their shelves, kept in prefs as
/// `library_by_shelf`.
class LibraryByShelfNotifier extends StateNotifier<bool> {
  LibraryByShelfNotifier(this._prefs) : super(_prefs.getBool(key) ?? false);

  final SharedPreferences _prefs;

  static const key = 'library_by_shelf';

  void set(bool byShelf) {
    state = byShelf;
    _prefs.setBool(key, byShelf);
  }
}

final libraryByShelfProvider =
    StateNotifierProvider<LibraryByShelfNotifier, bool>(
      (ref) => LibraryByShelfNotifier(ref.watch(sharedPreferencesProvider)),
    );
