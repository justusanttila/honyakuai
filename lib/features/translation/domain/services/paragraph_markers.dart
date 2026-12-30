/// Numbered paragraph markers that pin each translated paragraph to its
/// source paragraph.
///
/// Every paragraph goes to the model as `⟦n⟧ text`. The model keeps the
/// markers, and its answer is read by marker rather than by counting lines,
/// so a paragraph the model splits in two stays with its source instead of
/// pushing every later translation down by one.
///
/// When a source line stops mid-sentence and the next line goes on with
/// the same sentence (the novel broke the line by mistake), the model may
/// translate the two as one under a joined marker, `⟦12+13⟧`. The two
/// lines then become one paragraph.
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

  static final RegExp _markerAtEnd = RegExp('(?:${_marker.pattern})\$');

  /// The numbers of the marker [text] ends with, or null when it ends with
  /// none.
  static List<int>? numbersAtEnd(String text) {
    final match = _markerAtEnd.firstMatch(text);
    return match == null ? null : _numbers(match);
  }

  /// Reads the translations in [answer], one page of it, by their markers.
  ///
  /// [asked] are the numbers the page was asked for, in order, and [known]
  /// those the page could have (a model asked for a few paragraphs may send
  /// them all again; the others are passed over). [follows] are the numbers
  /// that come right after another in the original, so may be joined to it.
  ///
  /// Text the model broke over several lines is put back into one
  /// paragraph. An answer without markers is used line for line only when
  /// it has exactly one line per paragraph, or the page is one paragraph. When the numbers cannot be
  /// trusted, nothing of the page is used ([AlignedAnswer.refused]).
  static AlignedAnswer align({
    required String answer,
    required List<int> asked,
    Set<int>? known,
    Set<int> follows = const {},
  }) {
    if (asked.isEmpty) return const AlignedAnswer({});
    final numbers = known ?? asked.toSet();

    if (!hasMarkers(answer)) {
      final lines = [
        for (final line in answer.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ];
      if (lines.length == asked.length) {
        return AlignedAnswer({
          for (final (i, number) in asked.indexed) number: lines[i],
        });
      }
      if (lines.isEmpty) return const AlignedAnswer({});
      if (numbers.length == 1) {
        // The page has one paragraph, so all of it is that one's.
        return AlignedAnswer({asked.single: lines.join(' ')});
      }
      return AlignedAnswer(
        const {},
        refused:
            'came back with ${lines.length} paragraphs for ${asked.length} '
            'source paragraphs and without its ⟦n⟧ markers, so the '
            'translations cannot be matched to their source',
      );
    }

    final texts = <int, List<String>>{};
    final all = _marker.allMatches(answer).toList();
    // A model that writes the page twice, or copies earlier text and then
    // translates this one, starts counting again: only the last whole run
    // through the paragraphs is the answer.
    final matches = _lastWholeRun(all, asked) ?? all;
    final before = identical(matches, all)
        ? _oneLine(answer.substring(0, matches.first.start))
        : '';
    // Paragraphs the model joined to others, by the first one's number.
    final joins = <int, List<int>>{};
    // Paragraphs given again, with other text, after later ones.
    final repeated = <int>{};
    int? previous;
    for (final m in matches) {
      final given = _numbers(m);
      final number = given.first;
      if (_validJoin(given, numbers, follows)) joins[number] = given.sublist(1);
      final next = all.where((other) => other.start >= m.end).firstOrNull;
      final text = _oneLine(answer.substring(m.end, next?.start));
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

    String? extra;
    if (before.isNotEmpty) {
      if ((texts[asked.first] ?? const []).every((t) => t.isEmpty)) {
        // The model left out the first marker.
        texts[asked.first] = [before];
      } else {
        // Text with no marker while every marker has its own: the end of
        // earlier text, or a remark. It is no paragraph's translation.
        extra = before;
      }
    }
    if (repeated.isNotEmpty) {
      return AlignedAnswer(
        const {},
        refused:
            'gives ${repeated.map(marker).join(', ')} more than once with '
            'different text; each paragraph must come once, with only its own '
            'translation',
      );
    }
    final unexpected = texts.keys.where((n) => !numbers.contains(n)).toList();
    if (unexpected.isNotEmpty) {
      return AlignedAnswer(
        const {},
        refused:
            'has the paragraphs ${asked.map(marker).join(' ')}, but the '
            'answer for it also has ${unexpected.map(marker).join(', ')}',
      );
    }

    // A joined paragraph also given text of its own was not really joined.
    final joined = {
      for (final MapEntry(key: number, value: others) in joins.entries)
        if (!others.any(texts.containsKey)) number: others,
    };
    final wanted = asked.toSet();
    return AlignedAnswer(
      {
        for (final MapEntry(key: number, value: parts) in texts.entries)
          if ((wanted.contains(number) ||
                  (joined[number]?.any(wanted.contains) ?? false)) &&
              parts.any((t) => t.isNotEmpty))
            number: parts.where((t) => t.isNotEmpty).join(' '),
      },
      joined: joined,
      extra: extra,
    );
  }

  /// The last stretch of [matches] that counts up through every number of
  /// [asked], when the numbers start over at least once; null when they
  /// don't, or that stretch does not have them all.
  static List<RegExpMatch>? _lastWholeRun(
    List<RegExpMatch> matches,
    List<int> asked,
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
    return given.containsAll(asked) ? runs.last : null;
  }

  /// Whether the [given] numbers of one marker name paragraphs that follow
  /// each other, few enough to be one broken sentence.
  static bool _validJoin(List<int> given, Set<int> known, Set<int> follows) {
    if (given.length < 2 || given.length > maxJoined) return false;
    if (!known.contains(given.first)) return false;
    for (var i = 1; i < given.length; i++) {
      if (given[i] != given[i - 1] + 1 || !follows.contains(given[i])) {
        return false;
      }
    }
    return true;
  }

  static String _oneLine(String text) => [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ].join(' ');
}

/// One page of an answer read by its markers.
class AlignedAnswer {
  const AlignedAnswer(
    this.texts, {
    this.joined = const {},
    this.refused,
    this.extra,
  });

  /// The translations by paragraph number. A number asked for and not here
  /// had none.
  final Map<int, String> texts;

  /// The paragraphs the model joined to the one keying them.
  final Map<int, List<int>> joined;

  /// Why nothing of the page is used, worded to go after "Page p0".
  final String? refused;

  /// Text before the first marker that is no paragraph's translation.
  final String? extra;
}
