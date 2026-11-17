import 'review_repository.dart';

/// A paragraph with notes: a check warning, an assistant flag or a flag
/// made while reading.
class NoteStop {
  const NoteStop(this.batchIndex, this.alias);

  final int batchIndex;
  final String alias;

  @override
  bool operator ==(Object other) =>
      other is NoteStop &&
      other.batchIndex == batchIndex &&
      other.alias == alias;

  @override
  int get hashCode => Object.hash(batchIndex, alias);

  @override
  String toString() => 'NoteStop($batchIndex, $alias)';
}

/// The aliases of [batch]'s paragraphs that have visible notes, in the
/// order the paragraphs are shown.
List<String> notedAliases(ReviewBatch batch) {
  final noted = {
    for (final issue in batch.issues)
      if (issue.alias != null) issue.alias!,
  };
  if (noted.isEmpty) return const [];
  return [
    for (final p in batch.document.paragraphs)
      if (noted.contains(p.alias)) p.alias,
  ];
}

/// The next (or previous, when [forward] is false) noted paragraph after
/// [alias] in batch [batchIndex], moving on to the following batches once
/// this one has no more. With no [alias] it starts before the batch's first
/// paragraph (forward) or after its last (backward). Null at the ends of
/// the book.
NoteStop? nextNote(
  List<ReviewBatch> batches,
  int batchIndex,
  String? alias, {
  bool forward = true,
}) {
  final at = batches.indexWhere((b) => b.batchIndex == batchIndex);
  if (at < 0) return null;

  final here = batches[at];
  final aliases = notedAliases(here);
  final paragraphs = here.document.paragraphs;
  final position = alias == null
      ? (forward ? -1 : paragraphs.length)
      : paragraphs.indexWhere((p) => p.alias == alias);
  final order = {
    for (var i = 0; i < paragraphs.length; i++) paragraphs[i].alias: i,
  };
  final inBatch = forward
      ? aliases.where((a) => order[a]! > position).firstOrNull
      : aliases.reversed.where((a) => order[a]! < position).firstOrNull;
  if (inBatch != null) return NoteStop(here.batchIndex, inBatch);

  final step = forward ? 1 : -1;
  for (var i = at + step; i >= 0 && i < batches.length; i += step) {
    final noted = notedAliases(batches[i]);
    if (noted.isEmpty) continue;
    return NoteStop(batches[i].batchIndex, forward ? noted.first : noted.last);
  }
  return null;
}
