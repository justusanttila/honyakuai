import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:epubx/epubx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../services/app_logger.dart';

final bookImageStoreProvider = Provider<BookImageStore>(
  (ref) => BookImageStore(ref.watch(databaseProvider)),
);

/// Keeps the pictures of books, copied out of their files at import, so a
/// book reads and exports without its file.
///
/// Each picture is a row in `book_images` (which book, its path in the
/// book, a hash) and a file in [directory] named by the hash, so a picture
/// two books share is kept once, and a later sync can send the rows with
/// the book and the bytes on their own.
class BookImageStore {
  BookImageStore(this.db, {Future<Directory> Function()? directory})
    : _directory = directory ?? defaultDirectory;

  final AppDatabase db;
  final Future<Directory> Function() _directory;

  static Future<Directory> defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'book_images'));
  }

  /// Copies the pictures of the EPUB at [epubPath] into the store for
  /// [bookId], and notes on the book that they are stored. Returns how
  /// many pictures it holds.
  Future<int> storeFromEpub(String bookId, String epubPath) async {
    final book = await EpubReader.readBook(await File(epubPath).readAsBytes());
    return storeFromBook(bookId, book);
  }

  /// [storeFromEpub] for an EPUB already read.
  Future<int> storeFromBook(String bookId, EpubBook book) async {
    final images = <String, List<int>>{
      for (final MapEntry(:key, :value) in (book.Content?.Images ?? {}).entries)
        if (value.Content != null) key: value.Content!,
    };
    final dir = await _directory();
    await dir.create(recursive: true);
    final rows = <BookImagesCompanion>[];
    for (final MapEntry(key: path, value: bytes) in images.entries) {
      final hash = sha256.convert(bytes).toString();
      final file = File(p.join(dir.path, hash));
      if (!await file.exists() || await file.length() != bytes.length) {
        // Written beside and renamed, so a file under a hash is whole.
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
      }
      rows.add(
        BookImagesCompanion.insert(
          bookId: bookId,
          path: path,
          sha256: hash,
          mediaType: mediaTypeOf(path),
          byteSize: bytes.length,
        ),
      );
    }
    await db.transaction(() async {
      await db.batch((b) {
        for (final row in rows) {
          b.insert(
            db.bookImages,
            row,
            onConflict: DoUpdate(
              (_) => row,
              target: [db.bookImages.bookId, db.bookImages.path],
            ),
          );
        }
      });
      await (db.update(db.books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(imagesStoredAt: Value(DateTime.now())),
      );
    });
    return rows.length;
  }

  /// Copies the pictures of a book stored before pictures were kept, the
  /// first time they are wanted, while its EPUB is still where it was.
  /// Does nothing for a book that has them, isn't an EPUB, or whose file
  /// is gone.
  Future<void> ensureStored(String bookId) async {
    final book = await db.booksDao.getBook(bookId);
    final path = book?.epubPath;
    if (book == null || book.imagesStoredAt != null || path == null) return;
    if (!path.toLowerCase().endsWith('.epub')) return;
    if (!await File(path).exists()) return;
    try {
      await storeFromEpub(bookId, path);
    } catch (e) {
      AppLogger().w('Could not keep the pictures of $path: $e');
    }
  }

  /// The picture of [bookId] that a chapter refers to as [wanted], or null.
  /// A reference may be relative to the chapter (`../Images/a.jpg`), so it
  /// matches the stored path whole, by its end, or by its file name.
  Future<Uint8List?> find(String bookId, String wanted) async {
    final rows = await (db.select(
      db.bookImages,
    )..where((i) => i.bookId.equals(bookId))).get();
    final row = matchPath(rows, wanted, (r) => r.path);
    if (row == null) return null;
    final file = File(p.join((await _directory()).path, row.sha256));
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  /// Every picture of [bookId] by its path, for an export.
  Future<Map<String, Uint8List>> allOf(String bookId) async {
    final rows = await (db.select(
      db.bookImages,
    )..where((i) => i.bookId.equals(bookId))).get();
    final dir = await _directory();
    final result = <String, Uint8List>{};
    for (final row in rows) {
      final file = File(p.join(dir.path, row.sha256));
      if (await file.exists()) result[row.path] = await file.readAsBytes();
    }
    return result;
  }

  /// Removes picture files no book refers to any more, after books were
  /// deleted.
  Future<void> removeUnused() async {
    final dir = await _directory();
    if (!await dir.exists()) return;
    final used = {
      for (final row in await db.select(db.bookImages).get()) row.sha256,
    };
    await for (final entity in dir.list()) {
      if (entity is File && !used.contains(p.basename(entity.path))) {
        try {
          await entity.delete();
        } catch (_) {
          // Tried again after the next delete.
        }
      }
    }
  }

  /// The item of [items] whose path [pathOf] gives matches [wanted].
  static T? matchPath<T>(
    Iterable<T> items,
    String wanted,
    String Function(T) pathOf,
  ) {
    final want = _clean(wanted);
    if (want.isEmpty) return null;
    for (final item in items) {
      if (_clean(pathOf(item)) == want) return item;
    }
    for (final item in items) {
      final have = _clean(pathOf(item));
      if (have.endsWith('/$want') || want.endsWith('/$have')) return item;
    }
    final base = p.posix.basename(want);
    for (final item in items) {
      if (p.posix.basename(_clean(pathOf(item))) == base) return item;
    }
    return null;
  }

  static String _clean(String path) {
    var s = path.replaceAll('\\', '/').toLowerCase();
    while (s.startsWith('../')) {
      s = s.substring(3);
    }
    while (s.startsWith('./') || s.startsWith('/')) {
      s = s.substring(s.startsWith('./') ? 2 : 1);
    }
    return s;
  }

  static String mediaTypeOf(String path) =>
      switch (p.extension(path).toLowerCase()) {
        '.jpg' || '.jpeg' => 'image/jpeg',
        '.png' => 'image/png',
        '.gif' => 'image/gif',
        '.webp' => 'image/webp',
        '.svg' => 'image/svg+xml',
        '.bmp' => 'image/bmp',
        _ => 'application/octet-stream',
      };
}
