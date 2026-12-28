import 'dart:io';
import '../../epub/domain/services/epub_file.dart';
import '../../epub/domain/services/epub_parser.dart';
import 'book_input_parser.dart';

/// [BookInputParser] implementation for the standard EPUB format.
///
/// Its chapters are read by [EpubParser].
class EpubInputParser extends BookInputParser {
  @override
  String get id => 'epub';

  @override
  String get displayName => 'EPUB';

  @override
  List<String> get supportedExtensions => const ['.epub'];

  @override
  Future<BookParseResult> parse(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final book = await readEpub(bytes);

    final chapters = await EpubParser(book: book).extractChapters();

    return BookParseResult(
      title: book.Title ?? 'Unknown Title',
      author: book.Author ?? 'Unknown Author',
      chapters: chapters,
    );
  }
}
