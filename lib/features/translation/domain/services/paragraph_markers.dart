import '../../../review/domain/batch_document.dart';
import '../../../review/domain/translation_issue.dart';
import 'paragraph_joins.dart';

/// Numbered paragraph markers that pin each translated paragraph to its
/// source paragraph.
///
/// Every non-empty source line (a paragraph, see [BatchDocument]) goes to
/// the model as `⟦n⟧ text`, numbered as in the batch's paragraph aliases
/// (`b<batch>.<n>`). The model keeps the markers, and the answer is put
/// back together by marker rather than by counting lines, so a paragraph
/// the model splits in two stays with its source instead of pushing every
/// later translation down by one.
///
/// When a source line stops mid-sentence and the next line goes on with
/// the same sentence (the novel broke the line by mistake), the model may
/// translate the two as one under a joined marker, `⟦12+13⟧`. The source
/// lines are then joined too, so the sentence is one paragraph.
abstract final class ParagraphMarkers {
  static String marker(int number) => '⟦$number⟧';

  /// The most paragraphs one joined marker may take in.
  static const maxJoined = 4;

  /// `⟦12⟧` or `⟦12+13⟧`, also tolerating `[[12]]` from models that
  /// cannot write ⟦⟧.
  static final RegExp _marker = RegExp(
    r'⟦\s*(\d+(?:\s*\+\s*\d+)*)\s*⟧|\[\[\s*(\d+(?:\s*\+\s*\d+)*)\s*\]\]',
  );

  static List<int> _numbers(RegExpMatch m) => [
    for (final part in (m.group(1) ?? m.group(2)!).split('+'))
      int.parse(part.trim()),
  ];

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
        return AlignedPage(
          _rebuild(sourceLines, [for (final l in lines) l.trim()]),
          const [],
        );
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
    final last = first + count - 1;
    final all = _marker.allMatches(answer).toList();
    // A model that writes the page twice, or copies the batch before it
    // and then translates this one, starts counting again: only the last
    // whole run through the paragraphs is the answer.
    final matches = _lastWholeRun(all, first, last) ?? all;
    var before = identical(matches, all)
        ? answer.substring(0, matches.first.start).trim()
        : '';
    // Paragraphs the model joined to the one before them.
    final joined = <int>{};
    // Paragraphs given again, with other text, after later ones.
    final repeated = <int>{};
    int? previous;
    for (final m in matches) {
      final numbers = _numbers(m);
      final number = numbers.first;
      if (_validJoin(numbers, first, last)) joined.addAll(numbers.skip(1));
      final next = all.where((other) => other.start >= m.end).firstOrNull;
      final text = _oneLine(answer.substring(m.end, next?.start));
      if (!texts.containsKey(number)) order.add(number);
      // A number given twice in a row is one paragraph the model split,
      // unless the text is the same again: then the model repeated its
      // answer. Coming back to a number later is no split: that text
      // belongs somewhere else.
      final parts = texts[number] ??= [];
      if (!parts.contains(text)) {
        if (parts.isNotEmpty && number != previous) {
          repeated.add(number);
          parts.clear();
        }
        parts.add(text);
      }
      previous = number;
    }

    final issues = <TranslationIssue>[];
    if (before.isNotEmpty) {
      before = _oneLine(before);
      if ((texts[first] ?? const []).every((t) => t.isEmpty)) {
        // The model left out the first marker.
        texts[first] = [before];
      } else {
        // Text with no marker while every marker has its own: the end of
        // the batch before, or a remark. It is no paragraph's translation.
        issues.add(
          TranslationIssue(
            code: 'extra_text',
            severity: IssueSeverity.warning,
            alias: BatchDocument.aliasFor(batchIndex, first),
            quote: before.length > 80 ? '${before.substring(0, 80)}…' : before,
            message:
                'The answer had text before this paragraph that belongs to '
                'no paragraph, so it was left out.',
          ),
        );
      }
    }
    if (repeated.isNotEmpty) {
      issues.add(
        TranslationIssue(
          code: 'paragraph_alignment',
          severity: IssueSeverity.error,
          alias: BatchDocument.aliasFor(batchIndex, repeated.first),
          message:
              'Page ${page + 1} gives ${repeated.map(marker).join(', ')} more '
              'than once with different text. Each paragraph must come once, '
              'with only its own translation.',
        ),
      );
    }

    // A joined paragraph also given text of its own was not really joined.
    joined.removeWhere(texts.containsKey);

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
      if (joined.contains(number)) {
        translated.add('');
        continue;
      }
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
    if (joined.isEmpty) {
      return AlignedPage(_rebuild(sourceLines, translated), issues);
    }
    final (newSource, newTranslated) = _rebuildJoined(sourceLines, translated, {
      for (final n in joined) n - first,
    });
    return AlignedPage(
      newTranslated,
      issues,
      source: newSource,
      joined: joined,
    );
  }

  /// The last stretch of [matches] that counts up through every paragraph
  /// from [first] to [last], when the numbers start over at least once;
  /// null when they don't, or that stretch does not have them all.
  static List<RegExpMatch>? _lastWholeRun(
    List<RegExpMatch> matches,
    int first,
    int last,
  ) {
    final runs = <List<RegExpMatch>>[];
    var highest = 0;
    for (final m in matches) {
      final numbers = _numbers(m);
      if (runs.isEmpty || numbers.first < highest) runs.add([]);
      runs.last.add(m);
      highest = numbers.last;
    }
    if (runs.length < 2) return null;
    final given = {for (final m in runs.last) ..._numbers(m)};
    for (var n = first; n <= last; n++) {
      if (!given.contains(n)) return null;
    }
    return runs.last;
  }

  /// Whether [numbers] from one marker name paragraphs that follow each
  /// other on this page, few enough to be one broken sentence.
  static bool _validJoin(List<int> numbers, int first, int last) {
    if (numbers.length < 2 || numbers.length > maxJoined) return false;
    if (numbers.first < first || numbers.last > last) return false;
    for (var i = 1; i < numbers.length; i++) {
      if (numbers[i] != numbers[i - 1] + 1) return false;
    }
    return true;
  }

  /// The source page and its translation with the rows in [joinedRows]
  /// (counted from 0 among the lines with text) made part of the row
  /// before them.
  static (String, String) _rebuildJoined(
    List<String> sourceLines,
    List<String> paragraphs,
    Set<int> joinedRows,
  ) {
    final source = <String>[];
    final translated = <String>[];
    final blanks = <String>[];
    var k = 0;
    for (final line in sourceLines) {
      if (line.trim().isEmpty) {
        blanks.add(line);
        continue;
      }
      final row = k++;
      if (joinedRows.contains(row) && source.isNotEmpty) {
        blanks.clear();
        source[source.length - 1] = ParagraphJoins.joinSource(
          source.last,
          line,
        );
        continue;
      }
      source.addAll(blanks);
      translated.addAll([for (final _ in blanks) '']);
      blanks.clear();
      source.add(line);
      translated.add(paragraphs[row]);
    }
    source.addAll(blanks);
    return (source.join('\n'), translated.join('\n').trim());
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

  /// The source page with the paragraphs the model joined made one, or
  /// null when it joined none.
  final String? source;

  /// The paragraphs the model joined to the one before them, by number.
  final Set<int> joined;

  const AlignedPage(
    this.text,
    this.issues, {
    this.source,
    this.joined = const {},
  });
}
