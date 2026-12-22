import '../../paragraphs/domain/chapter_text.dart';
import 'review_chapter.dart';

/// A paragraph with notes: a check warning, an assistant flag or a flag
/// made while reading.
class NoteStop {
  const NoteStop(this.chapterIndex, this.alias);

  final int chapterIndex;
  final String alias;

  @override
  bool operator ==(Object other) =>
      other is NoteStop &&
      other.chapterIndex == chapterIndex &&
      other.alias == alias;

  @override
  int get hashCode => Object.hash(chapterIndex, alias);

  @override
  String toString() => 'NoteStop($chapterIndex, $alias)';
}

int _numberOf(String alias) => ChapterText.parseAlias(alias)?.number ?? 0;

/// The aliases of [chapter]'s paragraphs that have visible notes, in the
/// order the paragraphs are shown.
List<String> notedAliases(ReviewChapter chapter) =>
    {for (final issue in chapter.issues) ?issue.alias}.toList()
      ..sort((a, b) => _numberOf(a).compareTo(_numberOf(b)));

/// The next (or previous, when [forward] is false) noted paragraph after
/// [alias] in the chapter at [chapterIndex], moving on to the following
/// chapters once this one has no more. With no [alias] it starts before the
/// chapter's first paragraph (forward) or after its last (backward). Null
/// at the ends of the book.
NoteStop? nextNote(
  List<ReviewChapter> chapters,
  int chapterIndex,
  String? alias, {
  bool forward = true,
}) {
  final at = chapters.indexWhere((c) => c.chapterIndex == chapterIndex);
  if (at < 0) return null;

  final aliases = notedAliases(chapters[at]);
  final position = alias == null ? null : _numberOf(alias);
  final inChapter = forward
      ? aliases
            .where((a) => position == null || _numberOf(a) > position)
            .firstOrNull
      : aliases.reversed
            .where((a) => position == null || _numberOf(a) < position)
            .firstOrNull;
  if (inChapter != null) return NoteStop(chapterIndex, inChapter);

  final step = forward ? 1 : -1;
  for (var i = at + step; i >= 0 && i < chapters.length; i += step) {
    final noted = notedAliases(chapters[i]);
    if (noted.isEmpty) continue;
    return NoteStop(
      chapters[i].chapterIndex,
      forward ? noted.first : noted.last,
    );
  }
  return null;
}
