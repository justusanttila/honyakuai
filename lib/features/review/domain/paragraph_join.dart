import '../../translation/domain/services/constants.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'batch_document.dart';
import 'translation_issue.dart';

/// A translated batch with two of its paragraphs made one, or a joined one
/// split again.
class JoinedBatch {
  const JoinedBatch({
    required this.originalText,
    required this.document,
    required this.issues,
    required this.alias,
    this.count = 1,
  });

  /// The batch's stored HTML, remembering the join so that translating
  /// the batch again keeps it.
  final String originalText;
  final BatchDocument document;

  /// The batch's issues moved to the new paragraph numbers. Check issues
  /// are left out: they are worked out again from the new text.
  final List<TranslationIssue> issues;

  /// The joined paragraph, or the first one of a split.
  final String alias;

  /// How many paragraphs stand there now.
  final int count;
}

/// Joins paragraph [number] of a translated batch with the one after it:
/// the two Japanese lines become one line, and so do their English lines.
///
/// Throws [ArgumentError] when there is no next paragraph on the same page
/// (a chapter's last paragraph is not joined with the next chapter).
JoinedBatch joinWithNext({
  required String originalText,
  required BatchDocument document,
  required List<TranslationIssue> issues,
  required int number,
}) {
  final all = document.paragraphs;
  if (number < 1 || number >= all.length) {
    throw ArgumentError(
      'There is no paragraph after ${BatchDocument.aliasFor(document.batchIndex, number)} to join it with.',
    );
  }
  final p = all[number - 1];
  final q = all[number];
  if (p.page != q.page) {
    throw ArgumentError(
      '${p.alias} is the last paragraph of its chapter, so it cannot be '
      'joined with the next one.',
    );
  }
  final page = p.page;
  final firstOnPage = all.firstWhere((x) => x.page == page).number;
  final row = p.number - firstOnPage;
  final sourcePage = document.sourcePages[page];
  if (BatchDocument.contentLines(sourcePage).length < row + 2) {
    throw ArgumentError('${q.alias} has no Japanese to join.');
  }

  final sourcePages = List<String>.from(document.sourcePages);
  sourcePages[page] = _joinLines(sourcePage, row, ParagraphJoins.joinSource);
  final translatedPages = List<String?>.from(document.translatedPages);
  if (page < translatedPages.length && translatedPages[page] != null) {
    translatedPages[page] = _joinLines(
      translatedPages[page]!,
      row,
      (a, b) => ParagraphJoins.joinTranslation(a, b),
    );
  }

  return JoinedBatch(
    originalText: _rememberJoin(originalText, sourcePage, page, row),
    document: BatchDocument(
      batchIndex: document.batchIndex,
      sourcePages: sourcePages,
      translatedPages: translatedPages,
    ),
    issues: [
      for (final issue in issues)
        if (issue.origin != IssueOrigin.check)
          _moved(issue, document.batchIndex, number),
    ],
    alias: p.alias,
  );
}

/// [page] with its content line [row] and the next one made one line.
/// The blank lines between them go; a page with no line after [row] is
/// returned as it is.
String _joinLines(String page, int row, String Function(String, String) join) {
  final lines = page.split('\n');
  final content = <int>[
    for (var i = 0; i < lines.length; i++)
      if (lines[i].trim().isNotEmpty) i,
  ];
  if (row + 1 >= content.length) return page;
  final at = content[row];
  final next = content[row + 1];
  lines[at] = join(lines[at], lines[next]);
  lines.removeRange(at + 1, next + 1);
  return lines.join('\n');
}

/// [issue] with its paragraph renumbered when it comes after paragraph
/// [number], which took in the one after it or was split ([by] more).
TranslationIssue _moved(
  TranslationIssue issue,
  int batchIndex,
  int number, {
  int by = -1,
}) {
  final parsed = issue.alias == null
      ? null
      : BatchDocument.parseAlias(issue.alias!);
  if (parsed == null || parsed.$1 != batchIndex || parsed.$2 <= number) {
    return issue;
  }
  return TranslationIssue(
    code: issue.code,
    severity: issue.severity,
    origin: issue.origin,
    message: issue.message,
    alias: BatchDocument.aliasFor(batchIndex, parsed.$2 + by),
    quote: issue.quote,
    suggestion: issue.suggestion,
  );
}

/// [originalText] with the join of [row] and the next line of page [page]
/// remembered in the page's HTML, or unchanged when the stored lines no
/// longer match the HTML.
String _rememberJoin(
  String originalText,
  String storedSource,
  int page,
  int row,
) {
  final pages = PreparedBatch.splitBatchPages(originalText);
  if (page >= pages.length) return originalText;
  final html = pages[page];
  final raw = BatchDocument.contentLines(PreparedBatch.rawMarkdown(html));
  final stored = BatchDocument.contentLines(storedSource);
  final end = _lastRawLine(raw, stored, row);
  if (end == null || end + 1 >= raw.length) return originalText;
  pages[page] = ParagraphJoins.write(html, {...ParagraphJoins.read(html), end});
  return pages.length == 1 ? pages.first : pages.join(batchPageSeparator);
}

/// The last of the page's own lines [raw] that make up stored line [row].
int? _lastRawLine(List<String> raw, List<String> stored, int row) {
  final ranges = _rawRanges(raw, stored);
  return row < ranges.length ? ranges[row].$2 : null;
}

/// The first and last of the page's own lines [raw] that make up each
/// [stored] line: one line of the page, or several joined. Ends at the
/// first stored line that does not match the page.
List<(int, int)> _rawRanges(List<String> raw, List<String> stored) {
  final ranges = <(int, int)>[];
  var next = 0;
  for (final line in stored) {
    if (next >= raw.length) break;
    final start = next;
    final want = _bare(line);
    var have = _bare(raw[next++]);
    while (have != want && next < raw.length && want.startsWith(have)) {
      have += _bare(raw[next++]);
    }
    if (have != want) break;
    ranges.add((start, next - 1));
  }
  return ranges;
}

String _bare(String s) => s.replaceAll(RegExp(r'[\s　]'), '');

/// The numbers of [document]'s paragraphs that are several lines of the
/// page joined, by hand or by the model, so they can be split again.
Set<int> joinedParagraphs({
  required String originalText,
  required BatchDocument document,
}) {
  final pages = PreparedBatch.splitBatchPages(originalText);
  final result = <int>{};
  var number = 1;
  for (var page = 0; page < document.sourcePages.length; page++) {
    if (document.isPreserved(page)) continue;
    final rows = document.paragraphs.where((p) => p.page == page).length;
    if (page < pages.length) {
      final ranges = _rawRanges(
        BatchDocument.contentLines(PreparedBatch.rawMarkdown(pages[page])),
        BatchDocument.contentLines(document.sourcePages[page]),
      );
      for (var row = 0; row < ranges.length; row++) {
        if (ranges[row].$2 > ranges[row].$1) result.add(number + row);
      }
    }
    number += rows;
  }
  return result;
}

/// The two halves of a join just made, to split it back exactly.
class JoinedHalves {
  JoinedHalves.of(BatchParagraph first, BatchParagraph second)
    : sources = [first.source, second.source],
      translations = [first.translation ?? '', second.translation ?? ''];

  final List<String> sources;
  final List<String> translations;

  /// Whether [paragraph] still reads as the join left it.
  bool match(BatchParagraph paragraph) =>
      translations.every((t) => t.trim().isNotEmpty) &&
      paragraph.source.trim() ==
          ParagraphJoins.joinSource(sources.first, sources.last).trim() &&
      paragraph.translation?.trim() ==
          ParagraphJoins.joinTranslation(translations.first, translations.last);
}

/// Splits paragraph [number], made of several lines of the page, into
/// those lines again: the opposite of [joinWithNext].
///
/// With [halves] the paragraph goes back to what the join was made from.
/// Otherwise every line of the page becomes a paragraph, and the
/// translation is divided near where the original is ([divideTranslation]),
/// which is a guess the user may have to correct.
///
/// Throws [ArgumentError] when the paragraph is not a joined one.
JoinedBatch splitJoined({
  required String originalText,
  required BatchDocument document,
  required List<TranslationIssue> issues,
  required int number,
  JoinedHalves? halves,
}) {
  final all = document.paragraphs;
  final alias = BatchDocument.aliasFor(document.batchIndex, number);
  final notJoined = ArgumentError('$alias is one line of the original.');
  if (number < 1 || number > all.length) throw notJoined;
  final p = all[number - 1];
  final page = p.page;
  final row = number - all.firstWhere((x) => x.page == page).number;
  final pages = PreparedBatch.splitBatchPages(originalText);
  if (page >= pages.length) throw notJoined;
  final rawPage = PreparedBatch.rawMarkdown(pages[page]);
  final raw = BatchDocument.contentLines(rawPage);
  final ranges = _rawRanges(
    raw,
    BatchDocument.contentLines(document.sourcePages[page]),
  );
  if (row >= ranges.length || ranges[row].$1 == ranges[row].$2) {
    throw notJoined;
  }
  final (start, end) = ranges[row];

  // The last raw line of each new paragraph but the last.
  var cuts = [for (var i = start; i < end; i++) i];
  var sources = raw.sublist(start, end + 1);
  List<String>? translations;
  if (halves != null && halves.match(p)) {
    final cut = _rawRanges(raw.sublist(start, end + 1), halves.sources);
    if (cut.length == 2) {
      cuts = [start + cut.first.$2];
      sources = halves.sources;
      translations = halves.translations;
    }
  }
  translations ??= divideTranslation(p.translation ?? '', sources);

  final gaps = BatchDocument.sourceGaps(rawPage);
  // A break between scenes that the join had taken out comes back.
  final breaks = [for (final cut in cuts) gaps.contains(cut + 1) ? '\n\n' : ''];
  final sourcePages = List<String>.from(document.sourcePages);
  sourcePages[page] = _splitLine(sourcePages[page], row, sources, breaks);
  final translatedPages = List<String?>.from(document.translatedPages);
  if (p.translation != null) {
    translatedPages[page] = _splitLine(
      translatedPages[page]!,
      row,
      translations,
      breaks,
    );
  }
  pages[page] = ParagraphJoins.write(
    pages[page],
    ParagraphJoins.read(pages[page]).difference(cuts.toSet()),
  );

  return JoinedBatch(
    originalText: pages.length == 1
        ? pages.first
        : pages.join(batchPageSeparator),
    document: BatchDocument(
      batchIndex: document.batchIndex,
      sourcePages: sourcePages,
      translatedPages: translatedPages,
    ),
    issues: [
      for (final issue in issues)
        if (issue.origin != IssueOrigin.check)
          _moved(issue, document.batchIndex, number, by: cuts.length),
    ],
    alias: alias,
    count: sources.length,
  );
}

/// [page] with its content line [row] replaced by [parts], a line each,
/// with [breaks] before every part but the first.
String _splitLine(
  String page,
  int row,
  List<String> parts,
  List<String> breaks,
) {
  final lines = page.split('\n');
  var content = -1;
  final at = lines.indexWhere((l) => l.trim().isNotEmpty && ++content == row);
  if (at < 0) return page;
  final out = StringBuffer(parts.first);
  for (var i = 1; i < parts.length; i++) {
    out.write('\n${breaks[i - 1]}${parts[i]}');
  }
  lines[at] = out.toString();
  return lines.join('\n');
}

/// [text] cut into one piece for each of [sources]: at the end of a
/// sentence near the place the original is cut, or else after a comma or
/// between two words there.
List<String> divideTranslation(String text, List<String> sources) {
  final whole = text.trim();
  final wanted = sources.length - 1;
  // Where a piece can start: after a space, or after a sentence in a
  // language written without spaces.
  var starts = [
    for (final m in RegExp(r'\s+(?=\S)|(?<=[。！？、」』])(?=.)').allMatches(whole))
      if (m.end > 0) m.end,
  ];
  if (starts.length < wanted) {
    var at = 0;
    starts = [
      for (final rune in whole.runes) at += String.fromCharCode(rune).length,
    ]..removeLast();
  }
  if (whole.isEmpty || starts.length < wanted) {
    throw ArgumentError('The translation is too short to split.');
  }
  final total = sources.fold(0, (sum, s) => sum + s.trim().length);
  final sentence = RegExp(r'''[.!?…。！？]["'”’」』)]*\s*$''');
  final clause = RegExp(r'''[,;:—、]["'”’」』)]*\s*$''');
  final pieces = <String>[];
  var from = 0;
  var first = 0;
  var seen = 0;
  for (var i = 0; i < wanted; i++) {
    seen += sources[i].trim().length;
    final target = whole.length * seen / total;
    double cost(int at) {
      final before = whole.substring(from, at);
      final kind = sentence.hasMatch(before)
          ? 0.0
          : clause.hasMatch(before)
          ? 0.2
          : 0.3;
      return (at - target).abs() / whole.length + kind;
    }

    // Leaves a place to cut for each piece still to come.
    var best = first;
    for (var k = first; k <= starts.length - (wanted - i); k++) {
      if (cost(starts[k]) < cost(starts[best])) best = k;
    }
    pieces.add(whole.substring(from, starts[best]).trim());
    from = starts[best];
    first = best + 1;
  }
  return pieces..add(whole.substring(from).trim());
}
