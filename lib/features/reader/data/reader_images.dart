import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive_io.dart';
import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../../services/app_logger.dart';
import '../domain/reader_document.dart';

/// A picture ready to lay out: its bytes and size in pixels.
class ReaderImage {
  const ReaderImage(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

/// Loads the pictures of one book: the ones the app kept from its EPUB
/// ([stored]), else from the EPUB itself, or from the web (Syosetu
/// illustrations), keeping web pictures on disk so they load once.
class ReaderImageLoader {
  ReaderImageLoader({
    required this.sourcePath,
    required this.cacheDirectory,
    this.stored,
    Dio? dio,
  }) : _dio = dio;

  /// The book's input file, for a book whose pictures were not kept.
  final String? sourcePath;

  /// The picture the app kept under a path in the book, or null.
  final Future<Uint8List?> Function(String path)? stored;

  /// Where web pictures are kept. Null keeps them in memory only.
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
      final bytes = ref.archivePath != null
          ? await stored?.call(ref.archivePath!) ??
                _fromArchive(ref.archivePath!)
          : await _fromUrl(ref.url!);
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
    final dir = await cacheDirectory();
    final file = dir == null ? null : File(p.join(dir.path, _cacheName(url)));
    if (file != null && await file.exists()) return file.readAsBytes();

    final dio = _dio ??= Dio();
    final response = await dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        // Syosetu's picture host wants a browser-like request.
        headers: {'User-Agent': 'Mozilla/5.0 (HonyakuAI reader)'},
      ),
    );
    final data = response.data;
    if (data == null) return null;
    final bytes = Uint8List.fromList(data);
    if (file != null) {
      try {
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes);
      } catch (_) {
        // Keeping a copy is only a convenience.
      }
    }
    return bytes;
  }

  /// A stable file name for a web address (FNV-1a of its bytes).
  static String _cacheName(String url) {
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

  void dispose() {
    try {
      _input?.close();
    } catch (_) {}
    _input = null;
    _archive = null;
  }
}
