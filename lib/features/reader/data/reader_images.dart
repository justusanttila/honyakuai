import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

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
/// ([stored], [storedWeb]), else from the web for a web novel whose pictures
/// were not downloaded yet, keeping them with the book ([keepWeb]) so they
/// load once.
class ReaderImageLoader {
  ReaderImageLoader({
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

  /// The picture the app kept under a path in the book, or null.
  final Future<Uint8List?> Function(String path)? stored;

  /// Where the reader kept web pictures before they were stored with the
  /// book; read only.
  final Future<Directory?> Function() cacheDirectory;

  Dio? _dio;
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

  Future<Uint8List?> _fromBook(String path) async => await stored?.call(path);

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
}
