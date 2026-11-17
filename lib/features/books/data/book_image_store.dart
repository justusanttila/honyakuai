import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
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
  BookImageStore(
    this.db, {
    Future<Directory> Function()? directory,
    WebPictureFetch? fetch,
    Future<Directory?> Function()? oldWebCache,
    this.requestDelay = const Duration(milliseconds: 500),
    Future<void> Function(Duration)? sleep,
  }) : _directory = directory ?? defaultDirectory,
       _fetch = fetch,
       _oldWebCache = oldWebCache ?? defaultOldWebCache,
       _sleep = sleep ?? Future.delayed;

  final AppDatabase db;
  final Future<Directory> Function() _directory;

  /// Downloads a web picture; null uses [dioWebPictureFetch].
  WebPictureFetch? _fetch;

  /// Where the reader kept web pictures before they were stored with the
  /// book, so those are moved in rather than downloaded again.
  final Future<Directory?> Function() _oldWebCache;

  /// The pause between two picture downloads, so the sites are asked
  /// politely, one picture at a time.
  final Duration requestDelay;
  final Future<void> Function(Duration) _sleep;

  /// Downloads under way, by book, so two callers share one.
  final _downloading = <String, Future<WebPicturesOutcome>>{};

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
    final rows = <BookImagesCompanion>[];
    for (final MapEntry(key: path, value: bytes) in images.entries) {
      rows.add(await _writeFile(bookId, path, bytes, mediaTypeOf(path)));
    }
    await db.transaction(() async {
      await _insertRows(rows);
      await (db.update(db.books)..where((b) => b.id.equals(bookId))).write(
        BooksCompanion(imagesStoredAt: Value(DateTime.now())),
      );
    });
    return rows.length;
  }

  /// Writes [bytes] under their hash and returns the row naming them.
  Future<BookImagesCompanion> _writeFile(
    String bookId,
    String path,
    List<int> bytes,
    String mediaType,
  ) async {
    final dir = await _directory();
    await dir.create(recursive: true);
    final hash = sha256.convert(bytes).toString();
    final file = File(p.join(dir.path, hash));
    if (!await file.exists() || await file.length() != bytes.length) {
      // Written beside and renamed, so a file under a hash is whole.
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    }
    return BookImagesCompanion.insert(
      bookId: bookId,
      path: path,
      sha256: hash,
      mediaType: mediaType,
      byteSize: bytes.length,
    );
  }

  Future<void> _insertRows(List<BookImagesCompanion> rows) =>
      db.batch((b) {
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

  /// Whether [ref] is a picture on the web rather than in the book.
  static bool isWebRef(String ref) {
    final lower = ref.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  /// The web pictures [bookId]'s chapters show (web novel illustrations),
  /// in reading order.
  Future<List<String>> webRefsOf(String bookId) async {
    final chapters = await db.chaptersDao.getChaptersByBook(bookId);
    final refs = <String>{};
    for (final chapter in chapters) {
      try {
        final decoded = jsonDecode(chapter.imageRefs);
        if (decoded is! List) continue;
        for (final ref in decoded) {
          if (ref is String && isWebRef(ref)) refs.add(ref);
        }
      } catch (_) {
        // A chapter without readable refs shows no pictures.
      }
    }
    return refs.toList();
  }

  /// The web pictures of [bookId] not stored yet.
  Future<List<String>> missingWebRefs(String bookId) async {
    final wanted = await webRefsOf(bookId);
    if (wanted.isEmpty) return const [];
    final dir = await _directory();
    final have = <String>{};
    for (final row in await (db.select(
      db.bookImages,
    )..where((i) => i.bookId.equals(bookId))).get()) {
      if (await File(p.join(dir.path, row.sha256)).exists()) have.add(row.path);
    }
    return [
      for (final ref in wanted)
        if (!have.contains(ref)) ref,
    ];
  }

  /// Downloads the web pictures of [bookId] that are not stored yet and
  /// keeps them with the book, one at a time with [requestDelay] between
  /// downloads, so a web novel reads and exports with its pictures
  /// offline. A picture that fails is tried again next time. Stops
  /// between pictures once [cancelled] says so.
  Future<WebPicturesOutcome> storeFromWeb(
    String bookId, {
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  }) {
    final running = _downloading[bookId];
    if (running != null) return running;
    final future = _storeFromWeb(bookId, onProgress, cancelled);
    _downloading[bookId] = future;
    return future.whenComplete(() => _downloading.remove(bookId));
  }

  Future<WebPicturesOutcome> _storeFromWeb(
    String bookId,
    void Function(int done, int total)? onProgress,
    bool Function()? cancelled,
  ) async {
    final missing = await missingWebRefs(bookId);
    if (missing.isEmpty) return const WebPicturesOutcome(0, 0, 0);
    final oldCache = await _safeOldCache();
    var stored = 0;
    var failed = 0;
    var asked = false;
    onProgress?.call(0, missing.length);
    for (final (i, url) in missing.indexed) {
      if (cancelled?.call() ?? false) break;
      try {
        var bytes = await _fromOldCache(oldCache, url);
        if (bytes == null) {
          if (asked) await _sleep(requestDelay);
          asked = true;
          bytes = await (_fetch ??= dioWebPictureFetch())(Uri.parse(url));
        }
        final type = bytes == null ? null : pictureTypeOf(bytes);
        if (bytes == null || type == null) {
          failed++;
          AppLogger().w('Could not download picture $url for $bookId');
        } else {
          await _keepWeb(bookId, url, bytes, type);
          stored++;
        }
      } catch (e) {
        failed++;
        AppLogger().w('Could not download picture $url: $e');
      }
      onProgress?.call(i + 1, missing.length);
    }
    return WebPicturesOutcome(missing.length, stored, failed);
  }

  Future<void> _keepWeb(
    String bookId,
    String url,
    List<int> bytes,
    String mediaType,
  ) async {
    final row = await _writeFile(bookId, url, bytes, mediaType);
    await _insertRows([row]);
  }

  /// Keeps a web picture the reader downloaded for [bookId], if it is a
  /// picture.
  Future<void> keepWebPicture(String bookId, String url, List<int> bytes) async {
    final type = pictureTypeOf(bytes);
    if (type == null) return;
    try {
      await _keepWeb(bookId, url, bytes, type);
    } catch (e) {
      AppLogger().w('Could not keep picture $url: $e');
    }
  }

  Future<Directory?> _safeOldCache() async {
    try {
      return await _oldWebCache();
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _fromOldCache(Directory? dir, String url) async {
    if (dir == null) return null;
    final file = File(p.join(dir.path, webCacheName(url)));
    try {
      if (await file.exists()) return await file.readAsBytes();
    } catch (_) {}
    return null;
  }

  static Future<Directory?> defaultOldWebCache() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'reader_images'));
  }

  /// The file name the reader kept a web picture under (FNV-1a of its
  /// address, plus a picture extension).
  static String webCacheName(String url) {
    var hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(url)) {
      hash ^= byte;
      hash *= 0x100000001b3;
    }
    final ext = p.extension(Uri.tryParse(url)?.path ?? '').toLowerCase();
    final safeExt = RegExp(r'^\.(jpe?g|png|gif|webp)$').hasMatch(ext)
        ? ext
        : '';
    return '${hash.toUnsigned(64).toRadixString(16)}$safeExt';
  }

  /// The media type of picture [bytes] by their first bytes, or null when
  /// they are not a picture (a site's error page, say).
  static String? pictureTypeOf(List<int> bytes) {
    bool starts(List<int> magic, [int at = 0]) {
      if (bytes.length < at + magic.length) return false;
      for (var i = 0; i < magic.length; i++) {
        if (bytes[at + i] != magic[i]) return false;
      }
      return true;
    }

    if (starts([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (starts([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (starts([0x47, 0x49, 0x46, 0x38])) return 'image/gif';
    if (starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)) {
      return 'image/webp';
    }
    if (starts([0x42, 0x4D])) return 'image/bmp';
    return null;
  }

  /// A file extension for [mediaType], with its dot.
  static String extensionOf(String mediaType) => switch (mediaType) {
    'image/jpeg' => '.jpg',
    'image/png' => '.png',
    'image/gif' => '.gif',
    'image/webp' => '.webp',
    'image/bmp' => '.bmp',
    'image/svg+xml' => '.svg',
    _ => '',
  };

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
    final row = matchPath(
      rows.where((r) => !isWebRef(r.path)),
      wanted,
      (r) => r.path,
    );
    if (row == null) return null;
    final file = File(p.join((await _directory()).path, row.sha256));
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  /// Every picture [bookId] carries (an EPUB's) by its path, for an
  /// export. Web pictures are in [webOf].
  Future<Map<String, Uint8List>> allOf(String bookId) =>
      _readAll(bookId, web: false);

  /// Every web picture kept for [bookId], by its address.
  Future<Map<String, StoredPicture>> webOf(String bookId) async {
    final rows = await (db.select(
      db.bookImages,
    )..where((i) => i.bookId.equals(bookId))).get();
    final dir = await _directory();
    final result = <String, StoredPicture>{};
    for (final row in rows) {
      if (!isWebRef(row.path)) continue;
      final file = File(p.join(dir.path, row.sha256));
      if (await file.exists()) {
        result[row.path] = StoredPicture(
          await file.readAsBytes(),
          row.mediaType,
          row.sha256,
        );
      }
    }
    return result;
  }

  Future<Map<String, Uint8List>> _readAll(
    String bookId, {
    required bool web,
  }) async {
    final rows = await (db.select(
      db.bookImages,
    )..where((i) => i.bookId.equals(bookId))).get();
    final dir = await _directory();
    final result = <String, Uint8List>{};
    for (final row in rows) {
      if (isWebRef(row.path) != web) continue;
      final file = File(p.join(dir.path, row.sha256));
      if (await file.exists()) result[row.path] = await file.readAsBytes();
    }
    return result;
  }

  /// The web picture kept for [bookId] under [url], or null.
  Future<Uint8List?> findWeb(String bookId, String url) async {
    final row =
        await (db.select(db.bookImages)
              ..where((i) => i.bookId.equals(bookId) & i.path.equals(url)))
            .getSingleOrNull();
    if (row == null) return null;
    final file = File(p.join((await _directory()).path, row.sha256));
    if (!await file.exists()) return null;
    return file.readAsBytes();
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

/// A kept picture: its bytes, media type and hash.
class StoredPicture {
  const StoredPicture(this.bytes, this.mediaType, this.sha256);

  final Uint8List bytes;
  final String mediaType;
  final String sha256;
}

/// What [BookImageStore.storeFromWeb] did: how many pictures were missing,
/// how many it stored and how many failed.
class WebPicturesOutcome {
  const WebPicturesOutcome(this.missing, this.stored, this.failed);

  final int missing;
  final int stored;
  final int failed;
}

/// Downloads one web picture; null when the site gave none.
typedef WebPictureFetch = Future<Uint8List?> Function(Uri uri);

/// [WebPictureFetch] over Dio. Picture hosts (Narou's mitemin, Kakuyomu's
/// CDN) want a browser-like request; redirects are followed.
WebPictureFetch dioWebPictureFetch({Dio? dio}) {
  final client =
      dio ??
      Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 60),
          responseType: ResponseType.bytes,
          validateStatus: (s) => s != null && s >= 200 && s < 300,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (compatible; HonyakuAI/0.1; '
                'personal translation tool)',
            'Accept': 'image/*,*/*;q=0.5',
          },
        ),
      );
  return (uri) async {
    final res = await client.getUri<List<int>>(uri);
    final data = res.data;
    return data == null ? null : Uint8List.fromList(data);
  };
}
