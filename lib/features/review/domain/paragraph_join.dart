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
