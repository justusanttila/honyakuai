import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../book_input_parser.dart';
import '../text/text_book.dart';
import 'pdf_file.dart';
import 'pdf_layout.dart';
import 'pdf_text.dart';

/// [BookInputParser] for PDFs that hold their text. A scanned book is only
/// pictures, and some files don't say which letters they print: those are
/// refused, so no garbled book ends up in the library.
class PdfInputParser extends BookInputParser {
  @override
  String get id => 'pdf';

  @override
  String get displayName => 'PDF';

  @override
  List<String> get supportedExtensions => const ['.pdf'];

  /// The file being read; the next one waits for it (see [readPdf]).
  static Future<void> _reading = Future.value();

  @override
  Future<BookParseResult> parse(String filePath) {
    final parsed = _reading.then(
      (_) => Isolate.run(
        () => parsePdf(
          readPdf(filePath, check: _check),
          name: p.basenameWithoutExtension(filePath),
        ),
      ),
    );
    _reading = parsed.then((_) {}, onError: (_) {});
    return parsed;
  }

  /// Makes a book of [pdf], from a file called [name].
  static BookParseResult parsePdf(PdfText pdf, {required String name}) {
    _check(pdf);
    final book = bookOfLines(
      PdfLayout(pdf).lines(),
      fallbackTitle: name,
      title: _titleOf(pdf.title),
      author: pdf.author,
    );
    if (book.chapters.isEmpty) throw UnreadableBookException(_noText);
    return BookParseResult(
      title: book.title,
      author: book.author,
      chapters: book.chapters,
      cover: pdf.cover?.path,
      pictures: [
        ?pdf.cover,
        for (final page in pdf.pages)
          for (final picture in page.pictures) picture.picture,
      ],
    );
  }

  static const _noText =
      'This PDF holds pictures of its pages, not their text, as scanned '
      'books do. HonyakuAI can only read PDFs whose text can be selected.';

  static void _check(PdfText pdf) {
    var letters = 0;
    var broken = 0;
    for (final page in pdf.pages) {
      for (final char in page.chars) {
        if (char.isSpace) continue;
        letters++;
        // No character, or one only the PDF's own font knows.
        if (char.code < 0x20 && char.code != 2 ||
            char.code == 0xFFFD ||
            char.code >= 0xE000 && char.code <= 0xF8FF) {
          broken++;
        }
      }
    }
    if (letters < pdf.pages.length * 15) throw UnreadableBookException(_noText);
    if (broken > letters * 0.05) {
      throw UnreadableBookException(
        'This PDF doesn\'t say which letters it prints, so its text would '
        'come out garbled. Look for the book as an EPUB or a text file.',
      );
    }
  }

  /// [title] unless it is what a word processor filled in.
  static String? _titleOf(String? title) =>
      title == null ||
          RegExp(
            r'^(?:untitled|microsoft word|document\d*$)|'
            r'\.(?:docx?|odt|rtf|txt|indd|pdf|html?|tex)$|^about:',
            caseSensitive: false,
          ).hasMatch(title.trim())
      ? null
      : title;
}
