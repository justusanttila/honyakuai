import 'dart:math' as math;

/// Where in its paragraph a selection lies, for words that come up there
/// more than once: "he" selected at the end of a line is not the one at its
/// start.
class SelectedPlace {
  const SelectedPlace({required this.before, required this.marked});

  /// How many times the same words come up before the selected ones.
  final int before;

  /// The text around the selected words, with them between [open] and
  /// [close].
  final String marked;

  static const open = '⟪';
  static const close = '⟫';

  /// How much of the text shows on either side.
  static const _around = 80;

  /// The place of the words from [start] up to [end] of the paragraph
  /// [text]. Null when they come up only once, which needs no telling.
  static SelectedPlace? of(String text, int start, int end) {
    if (start < 0 || end > text.length) return null;
    // A selection often takes a space along.
    while (start < end && text[start].trim().isEmpty) {
      start++;
    }
    while (end > start && text[end - 1].trim().isEmpty) {
      end--;
    }
    if (start >= end) return null;
    final words = text.substring(start, end);
    var before = 0;
    var more = false;
    for (
      var at = text.indexOf(words);
      at >= 0;
      at = text.indexOf(words, at + 1)
    ) {
      if (at < start) before++;
      if (at != start) more = true;
    }
    if (!more) return null;
    final from = _edge(text, math.max(0, start - _around));
    final to = _edge(text, math.min(text.length, end + _around));
    final around =
        '${from > 0 ? '…' : ''}${text.substring(from, start)}'
        '$open$words$close'
        '${text.substring(end, to)}${to < text.length ? '…' : ''}';
    return SelectedPlace(
      before: before,
      marked: around.replaceAll(RegExp(r'\s+'), ' ').trim(),
    );
  }

  /// [at], or one before it where it would split a character in two.
  static int _edge(String text, int at) =>
      at > 0 && at < text.length && (text.codeUnitAt(at) & 0xfc00) == 0xdc00
      ? at - 1
      : at;

  /// Where the words lie in [text], the same paragraph written a little
  /// differently (with its emphasis marks, say), or -1.
  int indexIn(String text, String words) {
    var at = text.indexOf(words);
    for (var i = 0; i < before && at >= 0; i++) {
      at = text.indexOf(words, at + 1);
    }
    return at;
  }

  /// What the model is told.
  String get told =>
      'These words come up more than once there. The ones meant are between '
      '$open and $close: "$marked"';
}
