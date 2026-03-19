import 'dart:io';
import 'package:epubx/epubx.dart';
import '../../epub/domain/services/epub_pipeline_refactored.dart';
import 'book_input_parser.dart';

/// [BookInputParser] implementation for the standard EPUB format.
///
/// Delegates all work to [EpubPipelineRefactored] and [EpubParser].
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
    final book = await EpubReader.readBook(bytes);

    final pipeline = EpubPipelineRefactored(book: book);
    final chapters = await pipeline.extractChapters();

    return BookParseResult(
      title: book.Title ?? 'Unknown Title',
      author: book.Author ?? 'Unknown Author',
      chapters: chapters,
    );
  }
}
