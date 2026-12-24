import '../../../core/text/furigana.dart';
import '../../paragraphs/domain/chapter_text.dart';

/// [text] with the paragraphs from [from] to [to] as one, translated as
/// [line]. Throws [ArgumentError] when they can't be one paragraph.
ChapterText joinedInto(
  ChapterText text, {
  required int from,
  required int to,
  required String line,
}) {
  String alias(int number) => ChapterText.aliasFor(text.chapterIndex, number);
  for (final number in [from, to]) {
    if (text.indexOf(number) < 0) {
      throw ArgumentError(
        '${alias(number)} is not a paragraph of chapter ${text.number}.',
      );
    }
  }
  if (to < from) throw ArgumentError('to must come after from.');
  final range = text.range(from, to);
  if (range.length < 2) {
    throw ArgumentError('${range.single.alias} is one paragraph already.');
  }
  if (range.any((p) => p.isPicture)) {
    throw ArgumentError('A picture cannot be joined with text.');
  }
  for (final p in range.skip(1)) {
    if (p.gapBefore) {
      throw ArgumentError(
        'A new scene starts at ${p.alias}, so it cannot be joined with the '
        'paragraph before it.',
      );
    }
  }
  if (line.isEmpty) throw ArgumentError('A paragraph cannot be empty.');
  final one = ChapterParagraph(
    chapterIndex: text.chapterIndex,
    rows: [for (final p in range) ...p.rows],
    translation: line,
  );
  return text.withParagraphs([
    for (final p in text.paragraphs)
      if (p.id == one.id) one else if (!range.contains(p)) p,
  ]);
}

/// [text] with joined paragraph [number] taken apart into the lines of the
/// original, translated as [lines]. Throws [ArgumentError] when it isn't
/// joined or [lines] don't fit; the message then lists the original's.
ChapterText splitInto(
  ChapterText text, {
  required int number,
  required List<String> lines,
}) {
  final alias = ChapterText.aliasFor(text.chapterIndex, number);
  final p = text.paragraph(number);
  if (p == null) {
    throw ArgumentError('$alias is not a paragraph of chapter ${text.number}.');
  }
  if (!p.isJoined) {
    throw ArgumentError(
      '$alias is one line of the original, so it stays one paragraph. To '
      'print it as two, put a line break in its translation with '
      'edit_translation.',
    );
  }
  if (lines.length != p.rows.length) {
    throw ArgumentError(
      '${p.alias} holds ${p.rows.length} lines of the original, so lines '
      'needs exactly ${p.rows.length} entries, one for each; you gave '
      '${lines.length}. They are:\n'
      '${[for (final row in p.rows) '${ChapterText.aliasFor(text.chapterIndex, row.position + 1)}: ${Furigana.strip(row.source)}'].join('\n')}',
    );
  }
  if (lines.any((line) => line.isEmpty)) {
    throw ArgumentError('A paragraph cannot be empty.');
  }
  return text.withParagraphs([
    for (final other in text.paragraphs)
      if (other.id != p.id)
        other
      else
        for (final (i, row) in p.rows.indexed)
          ChapterParagraph(
            chapterIndex: text.chapterIndex,
            rows: [row],
            translation: lines[i],
          ),
  ]);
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
