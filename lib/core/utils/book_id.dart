/// The id a book is stored under.
///
/// A book gets its id from the path of the file it was first added from (a
/// deterministic hash, lowercased for case-insensitive file systems). When
/// the file is moved and pointed out again, the book keeps its id: the new
/// path is remembered in [BookPaths] and wins over the hash.
String bookIdForPath(String path) =>
    BookPaths.idFor(path) ?? hashedBookId(path);

/// The id a file at [path] gets when it is added as a new book.
String hashedBookId(String path) {
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

/// Stands in for the path of a book whose file the app has no record of
/// (stored before paths were kept), so the book can still be opened for
/// review until its file is pointed out.
String missingFilePath(String bookId) => 'missing-file:$bookId';

bool isMissingFilePath(String path) => path.startsWith('missing-file:');

/// Where each stored book's file is now, so a book whose file moved is
/// still found under the id it was stored with. Filled from the books table
/// when the app starts and kept up as books are added and located.
class BookPaths {
  static final Map<String, String> _ids = {};

  static String? idFor(String path) => _ids[path.toLowerCase()];

  static void remember(String path, String bookId) {
    _ids.removeWhere((_, id) => id == bookId);
    _ids[path.toLowerCase()] = bookId;
  }

  static void forget(String bookId) =>
      _ids.removeWhere((_, id) => id == bookId);

  static void clear() => _ids.clear();
}
