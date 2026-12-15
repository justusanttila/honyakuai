import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../../services/app_logger.dart';
import '../../books/data/book_image_store.dart';
import '../domain/reader_document.dart';

/// A picture ready to lay out: its bytes and size in pixels.
class ReaderImage {
  const ReaderImage(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

/// Loads the pictures of one book: the ones the app kept with the book
/// ([stored], [storedWeb]), else from the EPUB itself, or from the web for
/// a web novel whose pictures were not downloaded yet, keeping them with
/// the book ([keepWeb]) so they load once.
class ReaderImageLoader {
  ReaderImageLoader({
    required this.sourcePath,
    required this.cacheDirectory,
    this.stored,
    this.storedWeb,
    this.keepWeb,
    this.timeout = const Duration(seconds: 30),
    Dio? dio,
  }) : _dio = dio;

  /// The web picture kept with the book under an address, or null.
  final Future<Uint8List?> Function(String url)? storedWeb;

  /// Keeps a web picture downloaded while reading with the book.
  final Future<void> Function(String url, Uint8List bytes)? keepWeb;

  /// How long one picture may take before it counts as failed, so a
  /// picture host that never answers can't hold the reader up.
  final Duration timeout;

  /// The book's input file, for a book whose pictures were not kept.
  final String? sourcePath;

  /// The picture the app kept under a path in the book, or null.
  final Future<Uint8List?> Function(String path)? stored;

  /// Where the reader kept web pictures before they were stored with the
  /// book; read only.
  final Future<Directory?> Function() cacheDirectory;

  Dio? _dio;
  Archive? _archive;
  InputFileStream? _input;
  bool _archiveFailed = false;
  final _loaded = <ReaderImageRef, Future<ReaderImage?>>{};

  /// The picture, or null when it cannot be found or read.
  Future<ReaderImage?> load(ReaderImageRef ref) =>
      _loaded.putIfAbsent(ref, () => _load(ref));

  /// The picture if it already finished loading.
  ReaderImage? peek(ReaderImageRef ref) => _ready[ref];

  /// Whether loading [ref] finished, whether or not it worked.
  bool isDone(ReaderImageRef ref) => _ready.containsKey(ref);
  final _ready = <ReaderImageRef, ReaderImage?>{};

  Future<ReaderImage?> _load(ReaderImageRef ref) async {
    try {
      final bytes =
          await (ref.archivePath != null
                  ? _fromBook(ref.archivePath!)
                  : _fromUrl(ref.url!))
              .timeout(timeout);
      if (bytes == null || bytes.isEmpty) {
        _ready[ref] = null;
        return null;
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      final image = ReaderImage(bytes, descriptor.width, descriptor.height);
      descriptor.dispose();
      buffer.dispose();
      _ready[ref] = image;
      return image;
    } catch (e) {
      AppLogger().w('Reader could not load picture ${ref.key}: $e');
      _ready[ref] = null;
      return null;
    }
  }

  Future<Uint8List?> _fromBook(String path) async =>
      await stored?.call(path) ?? _fromArchive(path);

  Uint8List? _fromArchive(String path) {
    final archive = _openArchive();
    if (archive == null) return null;
    final wanted = path.toLowerCase();
    ArchiveFile? match;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final name = file.name.toLowerCase();
      if (name == wanted || name.endsWith('/$wanted')) {
        match = file;
        break;
      }
    }
    // Paths that climbed out of the package folder: fall back to the
    // file name alone.
    if (match == null) {
      final base = p.posix.basename(wanted);
      for (final file in archive.files) {
        if (file.isFile && p.posix.basename(file.name.toLowerCase()) == base) {
          match = file;
          break;
        }
      }
    }
    if (match == null) return null;
    final content = match.content;
    return content is Uint8List
        ? content
        : Uint8List.fromList(content as List<int>);
  }

  Archive? _openArchive() {
    if (_archive != null || _archiveFailed) return _archive;
    final path = sourcePath;
    if (path == null ||
        !path.toLowerCase().endsWith('.epub') ||
        !File(path).existsSync()) {
      _archiveFailed = true;
      return null;
    }
    try {
      _input = InputFileStream(path);
      _archive = ZipDecoder().decodeBuffer(_input!);
    } catch (e) {
      AppLogger().w('Reader could not open $path for pictures: $e');
      _archiveFailed = true;
    }
    return _archive;
  }

  Future<Uint8List?> _fromUrl(String url) async {
    if (url.startsWith('data:')) {
      return UriData.parse(url).contentAsBytes();
    }
    final kept = await storedWeb?.call(url);
    if (kept != null) return kept;

    Uint8List? bytes;
    final dir = await cacheDirectory();
    final file = dir == null
        ? null
        : File(p.join(dir.path, BookImageStore.webCacheName(url)));
    if (file != null && await file.exists()) {
      bytes = await file.readAsBytes();
    } else {
      final dio = _dio ??= Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 25),
        ),
      );
      final response = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          // Picture hosts want a browser-like request.
          headers: {
            'User-Agent':
                'Mozilla/5.0 (compatible; HonyakuAI/0.1; '
                'personal translation tool)',
            'Accept': 'image/*,*/*;q=0.5',
          },
        ),
      );
      final data = response.data;
      if (data == null) return null;
      bytes = Uint8List.fromList(data);
    }
    // A site's error page is not a picture.
    if (BookImageStore.pictureTypeOf(bytes) == null) return null;
    await keepWeb?.call(url, bytes);
    return bytes;
  }

  void dispose() {
    try {
      _input?.close();
    } catch (e) {
      // The book is closed either way; a file left open goes with the app.
      AppLogger().d('Could not close the book file', error: e);
    }
    _input = null;
    _archive = null;
  }
}
