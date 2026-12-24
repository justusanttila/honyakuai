import 'book_input_parser.dart';
import 'epub_input_parser.dart';
import 'pdf/pdf_input_parser.dart';
import 'syosetu_html_parser.dart';
import 'text/text_input_parser.dart';

/// Registry of all available [BookInputParser] implementations.
///
/// Add a new entry here to make a new input format available throughout the
/// application without changing any other code.
class InputStyleRegistry {
  InputStyleRegistry._();

  static final List<BookInputParser> _parsers = [
    EpubInputParser(),
    TextInputParser(),
    PdfInputParser(),
    SyosetuHtmlParser(),
  ];

  /// The formats a new book can be imported from. Web novels come from
  /// their link; [SyosetuHtmlParser] only reads the files older versions
  /// kept of them.
  static final List<BookInputParser> _importable = [
    for (final p in _parsers)
      if (p is! SyosetuHtmlParser) p,
  ];

  /// The extensions of book files that can be imported.
  static List<String> get importExtensions => [
    for (final p in _importable) ...p.supportedExtensions,
  ];

  /// The book files that can be imported, as the Import screen names them.
  static const importable =
      'an EPUB, a PDF, a text file (.txt or .md) or a '
      'translation file (.honyaku)';

  /// Whether the file at [filePath] can be imported as a new book.
  static bool canImport(String filePath) =>
      _importable.any((p) => p.canParse(filePath));

  /// All registered parsers.
  static List<BookInputParser> get all => List.unmodifiable(_parsers);

  /// Display names, keyed by parser [BookInputParser.id].
  static Map<String, String> get displayNames => {
    for (final p in _parsers) p.id: p.displayName,
  };

  /// Find a parser by its unique [id].  Returns `null` when unknown.
  static BookInputParser? findById(String id) {
    for (final p in _parsers) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Find the best parser for [filePath] based on file extension.
  ///
  /// Returns the first matching parser, or `null` if none supports the
  /// extension.
  static BookInputParser? findForFile(String filePath) {
    for (final p in _parsers) {
      if (p.canParse(filePath)) return p;
    }
    return null;
  }
}
