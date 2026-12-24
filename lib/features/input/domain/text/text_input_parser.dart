import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../book_input_parser.dart';
import '../syosetu_html_parser.dart';
import 'aozora_text.dart';
import 'markdown_lines.dart';
import 'plain_text_lines.dart';
import 'text_book.dart';
import 'text_decoding.dart';

/// [BookInputParser] for books in a text file: plain text in whatever
/// encoding, the texts of Aozora Bunko, and Markdown.
class TextInputParser extends BookInputParser {
  @override
  String get id => 'text';

  @override
  String get displayName => 'Text';

  @override
  List<String> get supportedExtensions => const ['.txt', '.md', '.markdown'];

  @override
  Future<BookParseResult> parse(String filePath) => Isolate.run(() async {
    final text = decodeText(await File(filePath).readAsBytes());
    return parseText(
      text,
      name: p.basenameWithoutExtension(filePath),
      isMarkdown: p.extension(filePath).toLowerCase() != '.txt',
    );
  });

  /// Parses [text], from a file called [name].
  static BookParseResult parseText(
    String text, {
    required String name,
    bool isMarkdown = false,
  }) {
    // Older versions kept web novels' pages in text files too.
    if (!isMarkdown && text.contains('p-novel__body')) {
      return SyosetuHtmlParser().parseContent(text);
    }
    text = _tidy(text);
    final BookParseResult book;
    if (isMarkdown) {
      final read = markdownLines(text);
      book = bookOfLines(
        read.lines,
        fallbackTitle: name,
        title: read.title,
        author: read.author,
      );
    } else if (AozoraText.isOne(text)) {
      final read = AozoraText.read(text);
      book = bookOfLines(
        read.lines,
        fallbackTitle: name,
        title: read.title,
        author: read.author,
      );
    } else {
      final head = _head(text);
      book = bookOfLines(
        plainTextLines(_withoutLicense(text)),
        fallbackTitle: name,
        title: head.title,
        author: head.author,
      );
    }
    if (book.chapters.isEmpty) {
      throw UnreadableBookException('There is no text in this file.');
    }
    return book;
  }

  static String _tidy(String text) => text
      .replaceAll(RegExp(r'\r\n?|[\u2028\u2029\u0085\f\v]'), '\n')
      .replaceAll(RegExp(r'[\u0000-\u0008\u000e-\u001f\ufeff\u200b]'), '')
      .replaceAll('\u00a0', ' ');

  static final _titleField = RegExp(
    r'^(?:title|タイトル|作品名|書名|书名|書名|제목)\s*[:：]\s*(\S.*)$',
    caseSensitive: false,
  );
  static final _authorField = RegExp(
    r'^(?:author|作者|著者|저자|지은이)\s*[:：]\s*(\S.*)$',
    caseSensitive: false,
  );

  /// The title and author a file names in its first lines.
  static ({String? title, String? author}) _head(String text) {
    String? title;
    String? author;
    for (final row in text.split('\n').take(40)) {
      title ??= _titleField.firstMatch(row.trim())?.group(1);
      author ??= _authorField.firstMatch(row.trim())?.group(1);
    }
    return (title: title, author: author);
  }

  /// [text] without what Project Gutenberg writes before and after its
  /// books.
  static String _withoutLicense(String text) {
    final start = RegExp(
      r'^\*\*\* ?START OF .*PROJECT GUTENBERG.*$',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(text);
    if (start == null) return text;
    final body = text.substring(start.end);
    final end = RegExp(
      r'^\*\*\* ?END OF .*PROJECT GUTENBERG.*$',
      multiLine: true,
      caseSensitive: false,
    ).firstMatch(body);
    return end == null ? body : body.substring(0, end.start);
  }
}
