import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/services/paragraph_joins.dart';

/// A chapter with some of its translations moved along its paragraphs.
class ShiftedText {
  const ShiftedText(this.text, this.moves);

  final ChapterText text;

  /// The paragraph each translation went to, by row.
  final Map<int, int> moves;
}

/// Moves the translations of paragraphs [from] to [to] (the chapter's last
/// when null) one paragraph [down] or up. The original stays where it is.
///
/// Down is for a chapter where the model skipped paragraph [from]: that one
/// ends up without a translation, and the last one takes in the text before
/// it when it had its own. Up is for one where the model split a paragraph
/// in two: the text of [from] joins that of the paragraph above, and the
/// last one ends up without. Pictures keep their places.
///
/// Throws [ArgumentError] when nothing can move.
ShiftedText shiftTranslations(
  ChapterText text, {
  required int from,
  int? to,
  required bool down,
}) {
  final units = [
    for (final p in text.paragraphs)
      if (!p.isPicture) p,
  ];
  final alias = ChapterText.aliasFor(text.chapterIndex, from);
  final first = units.indexWhere(
    (p) => p.number <= from && from <= p.lastNumber,
  );
  final last = to == null
      ? units.length - 1
      : units.indexWhere((p) => p.number <= to && to <= p.lastNumber);
  if (first < 0) throw ArgumentError('$alias has no translation to move.');
  if (last < 0) {
    throw ArgumentError(
      '${ChapterText.aliasFor(text.chapterIndex, to!)} has no translation '
      'to move.',
    );
  }
  if (last < first) throw ArgumentError('to must come after from.');
  if (down && last == first) {
    throw ArgumentError('There is no paragraph below $alias to move to.');
  }
  if (!down && first == 0) {
    throw ArgumentError('There is no paragraph above $alias to move to.');
  }

  final result = <int, String?>{};
  final moves = <int, int>{};
  if (down) {
    result[units[first].id] = null;
    for (var i = first; i < last; i++) {
      result[units[i + 1].id] = units[i].translation;
      moves[units[i].id] = units[i + 1].id;
    }
    final own = units[last].translation;
    if (own != null) {
      final before = units[last - 1].translation;
      result[units[last].id] = before == null ? own : '$before\n$own';
    }
  } else {
    final above = units[first - 1].translation;
    for (var i = first; i <= last; i++) {
      result[units[i - 1].id] = units[i].translation;
      moves[units[i].id] = units[i - 1].id;
    }
    result[units[last].id] = null;
    final joined = ParagraphJoins.joinTranslation(
      above,
      units[first].translation,
    );
    result[units[first - 1].id] = joined.isEmpty ? null : joined;
  }
  return ShiftedText(
    text.withParagraphs([
      for (final p in text.paragraphs)
        result.containsKey(p.id) ? p.withTranslation(result[p.id]) : p,
    ]),
    moves,
  );
}
