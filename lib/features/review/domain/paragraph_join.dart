import '../../translation/domain/services/constants.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'batch_document.dart';
import 'translation_issue.dart';

/// A translated batch with two of its paragraphs made one.
class JoinedBatch {
  const JoinedBatch({
    required this.originalText,
    required this.document,
    required this.issues,
    required this.alias,
  });

  /// The batch's stored HTML, remembering the join so that translating
  /// the batch again keeps it.
  final String originalText;
  final BatchDocument document;

  /// The batch's issues moved to the new paragraph numbers. Check issues
  /// are left out: they are worked out again from the new text.
  final List<TranslationIssue> issues;

  /// The joined paragraph.
  final String alias;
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

/// [issue] with its paragraph renumbered after paragraph [number] took in
/// the one after it.
TranslationIssue _moved(TranslationIssue issue, int batchIndex, int number) {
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
    alias: BatchDocument.aliasFor(batchIndex, parsed.$2 - 1),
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

/// The last of the page's own lines [raw] that make up stored line [row]:
/// a stored line is one line of the page, or several joined.
int? _lastRawLine(List<String> raw, List<String> stored, int row) {
  String bare(String s) => s.replaceAll(RegExp(r'[\s　]'), '');
  var next = 0;
  for (var j = 0; j <= row; j++) {
    if (j >= stored.length || next >= raw.length) return null;
    final want = bare(stored[j]);
    var have = bare(raw[next++]);
    while (have != want && next < raw.length && want.startsWith(have)) {
      have += bare(raw[next++]);
    }
    if (have != want) return null;
  }
  return next - 1;
}
