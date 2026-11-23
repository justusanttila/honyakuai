import 'dart:convert';

import '../../translation/domain/services/markdown_converter.dart';

/// One paragraph of a batch: a source line and its translation, which the
/// prompt asks the model to keep line for line.
class BatchParagraph {
  /// Stable name used by people and tools: `b<batch>.<n>`, counted from 1
  /// across the batch's pages.
  final String alias;
  final int number;
  final int page;
  final String source;

  /// Null when the translation has fewer lines than the source here.
  final String? translation;

  /// Whether the source has a break between scenes right before this
  /// paragraph (two or more blank lines, see [MarkdownConverter.sceneGap]).
  final bool gapBefore;

  const BatchParagraph({
    required this.alias,
    required this.number,
    required this.page,
    required this.source,
    required this.translation,
    this.gapBefore = false,
  });
}

/// A translated batch seen as aligned paragraphs.
///
/// Pages are Markdown in which every non-empty line is a paragraph (that is
/// how the converter writes novel text), so the n-th non-empty source line
/// pairs with the n-th non-empty translated line of the same page. A null
/// translated page is one kept as the original, such as an image page.
class BatchDocument {
  final int batchIndex;
  final List<String> sourcePages;
  final List<String?> translatedPages;

  BatchDocument({
    required this.batchIndex,
    required List<String> sourcePages,
    required List<String?> translatedPages,
  }) : sourcePages = List.unmodifiable(sourcePages),
       translatedPages = List.unmodifiable(translatedPages);

  factory BatchDocument.decode({
    required int batchIndex,
    required String sourceJson,
    required String translatedJson,
  }) {
    return BatchDocument(
      batchIndex: batchIndex,
      sourcePages: [for (final p in _decodePages(sourceJson)) p ?? ''],
      translatedPages: _decodePages(translatedJson),
    );
  }

  static List<String?> _decodePages(String json) {
    if (json.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is! List) return const [];
      return [for (final page in decoded) page is String ? page : null];
    } on FormatException {
      return const [];
    }
  }

  static String encodePages(List<String?> pages) => jsonEncode(pages);

  bool get isEmpty => sourcePages.isEmpty;

  static String aliasFor(int batchIndex, int number) => 'b$batchIndex.$number';

  /// Parses `b12.3` into (12, 3).
  static (int, int)? parseAlias(String alias) {
    final match = RegExp(r'^b(\d+)\.(\d+)$').firstMatch(alias.trim());
    if (match == null) return null;
    return (int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  static List<String> contentLines(String page) => [
    for (final line in page.split('\n'))
      if (line.trim().isNotEmpty) line,
  ];

  /// The rows (counted from 0 among the lines with text) of Markdown
  /// [page] that come right after a break between scenes.
  static Set<int> sourceGaps(String page) {
    final lines = page.split('\n');
    final result = <int>{};
    var row = 0;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].trim().isEmpty) continue;
      if (MarkdownConverter.gapBefore(lines, i)) result.add(row);
      row++;
    }
    return result;
  }

  /// Whether page [page] is kept as the original rather than translated.
  bool isPreserved(int page) =>
      page < translatedPages.length && translatedPages[page] == null;

  List<BatchParagraph> get paragraphs {
    final result = <BatchParagraph>[];
    var number = 0;
    for (var page = 0; page < sourcePages.length; page++) {
      if (isPreserved(page)) continue;
      final source = contentLines(sourcePages[page]);
      final gaps = sourceGaps(sourcePages[page]);
      final translated = page < translatedPages.length
          ? contentLines(translatedPages[page] ?? '')
          : const <String>[];
      final rows = source.length > translated.length
          ? source.length
          : translated.length;
      for (var row = 0; row < rows; row++) {
        number++;
        result.add(
          BatchParagraph(
            alias: aliasFor(batchIndex, number),
            number: number,
            page: page,
            source: row < source.length ? source[row] : '',
            translation: row < translated.length ? translated[row] : null,
            gapBefore: gaps.contains(row),
          ),
        );
      }
    }
    return result;
  }

  /// Replaces the translations of paragraphs [from]..[to] (inclusive,
  /// numbers as in [paragraphs]) with [lines], one per paragraph.
  ///
  /// Throws [ArgumentError] when the range is unknown, crosses a page, or
  /// [lines] does not have one line per paragraph: translations must stay
  /// aligned with the source.
  /// Why a range edit with [given] lines was refused: every paragraph of
  /// the range needs its own line, unchanged ones too.
  static String lineCountMessage(int from, int to, int given) {
    final count = to - from + 1;
    final range = count == 1
        ? 'Paragraph $from is 1 paragraph'
        : 'Paragraphs $from–$to are $count paragraphs';
    return '$range, so lines needs exactly $count '
        'entr${count == 1 ? 'y' : 'ies'}, one per paragraph in order; '
        'you gave $given. Copy the paragraphs you do not change as they are, '
        'narrow the range, or make one call per paragraph.';
  }

  BatchDocument replaceParagraphs(int from, int to, List<String> lines) {
    final all = paragraphs;
    if (from < 1 || to < from || to > all.length) {
      throw ArgumentError(
        'Paragraphs $from..$to are outside this batch (1..${all.length}).',
      );
    }
    final range = all.sublist(from - 1, to);
    final page = range.first.page;
    if (range.any((p) => p.page != page)) {
      throw ArgumentError('An edit cannot cross a page boundary.');
    }
    if (lines.length != range.length) {
      throw ArgumentError(lineCountMessage(from, to, lines.length));
    }
    for (final line in lines) {
      if (line.contains('\n')) {
        throw ArgumentError(
          'A paragraph is one line; it cannot contain a line break.',
        );
      }
      if (line.trim().isEmpty) {
        throw ArgumentError('A paragraph cannot be empty.');
      }
    }

    final firstOnPage = all.firstWhere((p) => p.page == page).number;
    final pageLines =
        (translatedPages.length > page ? translatedPages[page] ?? '' : '')
            .split('\n');
    // Index of each content line within the page's raw lines.
    final contentIndex = <int>[];
    for (var i = 0; i < pageLines.length; i++) {
      if (pageLines[i].trim().isNotEmpty) contentIndex.add(i);
    }

    for (var k = 0; k < range.length; k++) {
      final row = range[k].number - firstOnPage;
      if (row < contentIndex.length) {
        pageLines[contentIndex[row]] = lines[k];
      } else {
        // The translation is short here: add the line after the last one,
        // separated the way the page separates its paragraphs.
        final blankSeparated = _usesBlankLines(pageLines);
        if (pageLines.length == 1 && pageLines.first.isEmpty) {
          pageLines[0] = lines[k];
        } else {
          if (blankSeparated) pageLines.add('');
          pageLines.add(lines[k]);
        }
        contentIndex.add(pageLines.length - 1);
      }
    }

    final pages = List<String?>.from(translatedPages);
    while (pages.length <= page) {
      pages.add('');
    }
    pages[page] = pageLines.join('\n');
    return BatchDocument(
      batchIndex: batchIndex,
      sourcePages: sourcePages,
      translatedPages: pages,
    );
  }

  static bool _usesBlankLines(List<String> lines) {
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].trim().isEmpty && lines[i - 1].trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// The batch as the model reads it: one `alias | source | translation`
  /// block per paragraph. [from] and [to] limit it to a range.
  String render({int? from, int? to, bool includeSource = true}) {
    final buffer = StringBuffer();
    for (final p in paragraphs) {
      if (from != null && p.number < from) continue;
      if (to != null && p.number > to) break;
      buffer.writeln(p.alias);
      if (includeSource) buffer.writeln('  JA: ${p.source}');
      buffer.writeln('  EN: ${p.translation ?? '(missing)'}');
    }
    return buffer.toString().trimRight();
  }
}
