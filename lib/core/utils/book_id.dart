import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// The id a book is stored under.
///
/// A book's id names the book itself, not where its file happens to be, so
/// the same book gets the same id on every device:
///
/// - a web novel is its site and code: `syosetu-n9669bk`,
///   `kakuyomu-16816452220000000000` ([webNovelBookId]);
/// - a book file is a hash of its bytes: `file-<32 hex digits>`
///   ([fileBookId]), so the same EPUB added twice is one book.
///
/// Books stored before this had a hash of their path (digits only,
/// [isLegacyBookId]); `upgradeBookIds` gives them ids of the new kinds.
///
/// [BookPaths] remembers which file each stored book was added from, so
/// the book open by its path ([bookIdForPath]) is found without reading
/// the file again.
///
/// A path standing in for a missing file names its book itself, so the book
/// stays the open one after its file is downloaded and [BookPaths] holds
/// the real path instead.
String bookIdForPath(String path) =>
    BookPaths.idFor(path) ??
    (isMissingFilePath(path) ? path.substring(_missingFile.length) : null) ??
    webNovelBookIdOfPath(path) ??
    hashedBookId(path);

/// The id for a file about to be added as a book: what [BookPaths] already
/// knows, a web novel's id, or a hash of the file's bytes.
Future<String> newBookIdForPath(String path) async {
  final known = BookPaths.idFor(path) ?? webNovelBookIdOfPath(path);
  if (known != null) return known;
  final file = File(path);
  if (await file.exists()) return fileBookId(file);
  return randomBookId();
}

/// A web novel's id from its key (`n9669bk`, or
/// `kakuyomu-<work id>` as `SyosetuNovelRef.fileKey` gives it).
String webNovelBookId(String fileKey) =>
    fileKey.startsWith('kakuyomu-') ? fileKey : 'syosetu-$fileKey';

/// Whether [bookId] names a web novel rather than a book file.
bool isWebNovelId(String bookId) =>
    bookId.startsWith('syosetu-') || bookId.startsWith('kakuyomu-');

final _narouKey = RegExp(r'^n\d+[a-z]+$');
final _kakuyomuKey = RegExp(r'^kakuyomu-\d+$');

/// The id of the web novel an older version kept at [path]: a
/// `<ncode>.html` or `kakuyomu-<id>.html` in a `syosetu` folder, as the
/// web novel import wrote them. Null for any other file.
String? webNovelBookIdOfPath(String path) {
  final parts = p.split(path.replaceAll('\\', '/'));
  if (parts.length < 2) return null;
  if (parts[parts.length - 2].toLowerCase() != 'syosetu') return null;
  final name = parts.last.toLowerCase();
  if (!name.endsWith('.html')) return null;
  final key = name.substring(0, name.length - '.html'.length);
  if (_narouKey.hasMatch(key) || _kakuyomuKey.hasMatch(key)) {
    return webNovelBookId(key);
  }
  return null;
}

/// A book file's id: the first 128 bits of the SHA-256 of its bytes.
Future<String> fileBookId(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return 'file-${digest.toString().substring(0, 32)}';
}

/// An id for a book whose file is gone, so nothing can be hashed.
String randomBookId() {
  final random = Random.secure();
  final hex = [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return 'file-$hex';
}

/// Whether [id] is a hash of a path, as books were stored before ids named
/// the book.
bool isLegacyBookId(String id) => RegExp(r'^\d+$').hasMatch(id);

/// The old id of a file at [path]: a hash of its path. Only books stored
/// before ids named the book have one; [bookIdForPath] still falls back to
/// it for a path no book is known by.
String hashedBookId(String path) {
  final normalizedPath = path.toLowerCase();
  var hash = 5381;
  for (var i = 0; i < normalizedPath.length; i++) {
    hash = ((hash << 5) + hash) + normalizedPath.codeUnitAt(i); // hash * 33 + c
  }
  return hash.abs().toString();
}

/// Stands in for the path of a book whose file the app has no record of
/// (stored before paths were kept, or kept on another device), so the book
/// can still be opened.
String missingFilePath(String bookId) => '$_missingFile$bookId';

bool isMissingFilePath(String path) => path.startsWith(_missingFile);

const _missingFile = 'missing-file:';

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
