import '../../translation/data/models/translatable_chapter.dart';
import '../../translation_file/domain/translation_file.dart';

/// Result of parsing an input file into a translatable book.
class BookParseResult {
  final String title;
  final String author;
  final List<TranslatableChapter> chapters;

  /// The book's page on a web novel site, when it came from one.
  final String? sourceUrl;

  /// The pictures its chapters show, by the paths they name them with, and
  /// its cover. An EPUB's are read from its file instead.
  final List<FilePicture> pictures;

  /// The path of the one of [pictures] that is the cover.
  final String? cover;

  const BookParseResult({
    required this.title,
    required this.author,
    required this.chapters,
    this.sourceUrl,
    this.pictures = const [],
    this.cover,
  });
}

/// Thrown when a file holds no book the app could read, with a reason the
/// user can do something with.
class UnreadableBookException implements Exception {
  UnreadableBookException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Abstract base class for all input format parsers.
///
/// Implement this to support a new source format (e.g. EPUB, Syosetu HTML,
/// plain-text). Register the implementation in [InputStyleRegistry].
abstract class BookInputParser {
  /// Stable, machine-readable identifier (e.g. `'epub'`, `'syosetu_html'`).
  String get id;

  /// Human-readable label shown in the UI.
  String get displayName;

  /// File extensions this parser accepts, lower-case including the dot
  /// (e.g. `['.epub']`, `['.txt', '.md']`).
  List<String> get supportedExtensions;

  /// Returns `true` when this parser can handle the given [filePath].
  bool canParse(String filePath) {
    final lower = filePath.toLowerCase();
    return supportedExtensions.any((ext) => lower.endsWith(ext));
  }

  /// Parse the file at [filePath] into a [BookParseResult].
  Future<BookParseResult> parse(String filePath);
}
