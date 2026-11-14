import '../../review/domain/review_repository.dart';
import '../../review/domain/translation_issue.dart';
import 'reader_document.dart';

export '../../review/domain/translation_issue.dart' show readerFlagCode;

/// A piece of text on a page and the paragraph it belongs to.
class PageTextPiece {
  const PageTextPiece(this.ref, this.text);

  final ParagraphRef? ref;
  final String text;
}

/// The part of one paragraph that a selection covers.
class SelectedPassage {
  const SelectedPassage(this.ref, this.quote);

  final ParagraphRef ref;
  final String quote;

  @override
  bool operator ==(Object other) =>
      other is SelectedPassage && other.ref == ref && other.quote == quote;

  @override
  int get hashCode => Object.hash(ref, quote);

  @override
  String toString() => '$ref: $quote';
}

/// Finds which paragraphs on a page [selected] text covers, and the words
/// of each it covers.
///
/// The selection's text joins the page's pieces in its own way (with or
/// without line breaks), so it is matched with all spacing left out.
List<SelectedPassage> passagesForSelection(
  List<PageTextPiece> pieces,
  String selected,
) {
  final want = selected.replaceAll(RegExp(r'\s+'), '');
  if (want.isEmpty) return const [];

  // Every non-space character of the page, with where it came from.
  final compact = StringBuffer();
  final owners = <(int, int)>[];
  for (var p = 0; p < pieces.length; p++) {
    final text = pieces[p].text;
    for (var i = 0; i < text.length; i++) {
      if (text[i].trim().isEmpty) continue;
      compact.write(text[i]);
      owners.add((p, i));
    }
  }
  final page = compact.toString();
  var start = page.indexOf(want);
  var length = want.length;
  if (start < 0) {
    // Fall back to where the selection begins.
    final head = want.substring(0, want.length < 12 ? want.length : 12);
    start = page.indexOf(head);
    length = head.length;
    if (start < 0) return const [];
  }

  final ranges = <int, (int, int)>{};
  for (var k = start; k < start + length; k++) {
    final (piece, offset) = owners[k];
    final range = ranges[piece];
    ranges[piece] = range == null ? (offset, offset) : (range.$1, offset);
  }

  final result = <SelectedPassage>[];
  for (final entry in ranges.entries) {
    final piece = pieces[entry.key];
    final ref = piece.ref;
    if (ref == null) continue;
    final quote = piece.text
        .substring(entry.value.$1, entry.value.$2 + 1)
        .trim();
    final existing = result.indexWhere((r) => r.ref == ref);
    if (existing >= 0) {
      // One paragraph split over two pieces (it can't be on one page
      // twice, but stay safe): join the words.
      result[existing] = SelectedPassage(
        ref,
        '${result[existing].quote} $quote',
      );
    } else {
      result.add(SelectedPassage(ref, quote));
    }
  }
  return result;
}

/// Longest quote kept on a flag.
const _maxQuote = 400;

/// Stores a flag on each passage, for Review & edit and the assistant.
Future<void> flagPassages(
  ReviewRepository repository,
  String bookId,
  List<SelectedPassage> passages, {
  String note = '',
}) async {
  final trimmedNote = note.trim();
  for (final passage in passages) {
    final quote = passage.quote.length > _maxQuote
        ? '${passage.quote.substring(0, _maxQuote)}…'
        : passage.quote;
    await repository.addIssue(
      bookId,
      passage.ref.batchIndex,
      TranslationIssue(
        code: readerFlagCode,
        severity: IssueSeverity.warning,
        origin: IssueOrigin.note,
        message: trimmedNote.isEmpty
            ? 'Flagged while reading'
            : 'Flagged while reading: $trimmedNote',
        alias: passage.ref.alias,
        quote: quote.isEmpty ? null : quote,
      ),
    );
  }
}

/// Removes the reading flags on [refs].
Future<void> clearFlags(
  ReviewRepository repository,
  String bookId,
  Iterable<ParagraphRef> refs,
) async {
  final byBatch = <int, Set<String>>{};
  for (final ref in refs) {
    byBatch.putIfAbsent(ref.batchIndex, () => {}).add(ref.alias);
  }
  for (final entry in byBatch.entries) {
    await repository.dismissIssues(
      bookId,
      entry.key,
      (i) => i.code == readerFlagCode && entry.value.contains(i.alias),
    );
  }
}

/// A flag stored on a batch, for listing.
class ReadingFlag {
  const ReadingFlag(this.batchIndex, this.issue);

  final int batchIndex;
  final TranslationIssue issue;

  String get alias => issue.alias ?? 'b$batchIndex';
  String get note {
    const prefix = 'Flagged while reading';
    final message = issue.message;
    if (!message.startsWith(prefix)) return message;
    return message.substring(prefix.length).replaceFirst(RegExp(r'^:\s*'), '');
  }
}

List<ReadingFlag> readingFlags(Iterable<ReviewBatch> batches) => [
  for (final batch in batches)
    for (final issue in batch.issues)
      if (issue.code == readerFlagCode) ReadingFlag(batch.batchIndex, issue),
];

/// What the editing assistant is asked to do with [flags].
String recheckRequest(List<ReadingFlag> flags) {
  final buffer = StringBuffer(
    'I flagged these passages while reading because they may need a better '
    'translation. For each one, read the paragraph with the Japanese and '
    'some context around it, and if the English is wrong, unclear, '
    'unnatural or incomplete, propose a corrected translation of that '
    'paragraph. If a passage is fine as it is, say so briefly.\n',
  );
  for (final flag in flags) {
    buffer.write('\n- ${flag.alias}');
    if (flag.issue.quote != null) buffer.write(': "${flag.issue.quote}"');
    if (flag.note.isNotEmpty) buffer.write(' (my note: ${flag.note})');
  }
  return buffer.toString();
}
