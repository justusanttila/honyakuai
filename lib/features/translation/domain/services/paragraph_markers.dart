import '../../../review/domain/batch_document.dart';
import '../../../review/domain/translation_issue.dart';

/// Numbered paragraph markers that pin each translated paragraph to its
/// source paragraph.
///
/// Every non-empty source line (a paragraph, see [BatchDocument]) goes to
/// the model as `⟦n⟧ text`, numbered as in the batch's paragraph aliases
/// (`b<batch>.<n>`). The model keeps the markers, and the answer is put
/// back together by marker rather than by counting lines, so a paragraph
/// the model splits in two stays with its source instead of pushing every
/// later translation down by one.
abstract final class ParagraphMarkers {
  static String marker(int number) => '⟦$number⟧';

  /// `⟦12⟧`, also tolerating `[[12]]` from models that cannot write ⟦⟧.
  static final RegExp _marker = RegExp(r'⟦\s*(\d+)\s*⟧|\[\[\s*(\d+)\s*\]\]');

  static bool hasMarkers(String text) => _marker.hasMatch(text);

  /// [page] with `⟦n⟧ ` before each paragraph, counting from [first].
  static String mark(String page, int first) {
    var number = first;
    return [
      for (final line in page.split('\n'))
        line.trim().isEmpty ? line : '${marker(number++)} ${line.trim()}',
    ].join('\n');
  }

  /// Rebuilds the translation of page [page] (0-based) from the model's
  /// [answer], keeping the source page's layout.
  ///
  /// Each source paragraph gets the text after its marker; text the model
  /// broke over several lines is joined back into one paragraph. A
  /// paragraph with no text keeps its Japanese so later paragraphs stay in
  /// place, and is reported as an error. An answer without markers is used
  /// line for line only when it has exactly one line per paragraph.
  static AlignedPage align({
    required String source,
    required String answer,
    required int page,
    required int first,
    required int batchIndex,
  }) {
    final sourceLines = source.split('\n');
    final count = BatchDocument.contentLines(source).length;
    if (count == 0) return AlignedPage(answer, const []);

    if (!hasMarkers(answer)) {
      final lines = BatchDocument.contentLines(answer);
      if (lines.length == count) {
        return AlignedPage(_rebuild(sourceLines, [for (final l in lines) l.trim()]), const []);
      }
      return AlignedPage(answer, [
        TranslationIssue(
          code: 'paragraph_alignment',
          severity: IssueSeverity.error,
          alias: BatchDocument.aliasFor(batchIndex, first),
          message:
              'Page ${page + 1} came back with ${lines.length} paragraphs for '
              '$count source paragraphs and without its ⟦n⟧ markers, so the '
              'translations cannot be matched to their source.',
        ),
      ]);
    }

    final texts = <int, List<String>>{};
    final order = <int>[];
    final matches = _marker.allMatches(answer).toList();
    final before = answer.substring(0, matches.first.start).trim();
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final number = int.parse(m.group(1) ?? m.group(2)!);
      final end = i + 1 < matches.length ? matches[i + 1].start : answer.length;
      final text = _oneLine(answer.substring(m.end, end));
      if (!texts.containsKey(number)) order.add(number);
      // A number given twice is one paragraph the model split.
      (texts[number] ??= []).add(text);
    }
    if (before.isNotEmpty) texts[order.first]!.insert(0, _oneLine(before));

    final issues = <TranslationIssue>[];
    final last = first + count - 1;
    final unexpected = order.where((n) => n < first || n > last).toList();
    if (unexpected.isNotEmpty) {
      issues.add(
        TranslationIssue(
          code: 'paragraph_alignment',
          severity: IssueSeverity.error,
          alias: BatchDocument.aliasFor(batchIndex, first),
          message:
              'Page ${page + 1} has paragraphs ${marker(first)} to '
              '${marker(last)}, but the answer for it also has '
              '${unexpected.map(marker).join(', ')}.',
        ),
      );
    }

    final translated = <String>[];
    final sourceContent = BatchDocument.contentLines(source);
    for (var k = 0; k < count; k++) {
      final number = first + k;
      final text = (texts[number] ?? const [])
          .where((t) => t.isNotEmpty)
          .join(' ');
      if (text.isEmpty) {
        translated.add(sourceContent[k].trim());
        issues.add(
          TranslationIssue(
            code: 'paragraph_missing',
            severity: IssueSeverity.error,
            alias: BatchDocument.aliasFor(batchIndex, number),
            message:
                'No translation came back for paragraph ${marker(number)}; '
                'the Japanese is kept in its place.',
          ),
        );
      } else {
        translated.add(text);
      }
    }
    return AlignedPage(_rebuild(sourceLines, translated), issues);
  }

  static String _oneLine(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ].join(' ');

  /// The source page's lines with each paragraph replaced, in order.
  static String _rebuild(List<String> sourceLines, List<String> paragraphs) {
    var k = 0;
    return [
      for (final line in sourceLines)
        line.trim().isEmpty ? '' : paragraphs[k++],
    ].join('\n').trim();
  }
}

/// A translated page put back in source order, and what went wrong.
class AlignedPage {
  final String text;
  final List<TranslationIssue> issues;
  const AlignedPage(this.text, this.issues);
}
