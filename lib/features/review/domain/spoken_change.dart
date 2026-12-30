import 'package:read_aloud/read_aloud.dart' show splitSentences;

import 'editor_tools.dart';
import 'word_diff.dart';

/// Something a proposed change does to the text, small enough to be decided
/// on by ear: a sentence or two that become others, come or go.
class SpokenChange {
  const SpokenChange(this.before, this.after);

  /// The sentences as they are and as they would be. One of them is empty
  /// when they are only added or taken out.
  final String before;
  final String after;

  /// What the voice reads: the sentence as it would be and not the whole
  /// paragraph, after the words that change in it when they are few.
  String get spoken {
    if (before.isEmpty) return 'This is added:\n$after';
    if (after.isEmpty) return 'This is taken out:\n$before';
    return switch (_words) {
      (final was, final becomes) => '“$was” becomes “$becomes”:\n$after',
      null => 'The line becomes:\n$after',
    };
  }

  /// The few words that are replaced, when that is all that changes.
  (String, String)? get _words {
    // A sentence that was made two isn't told by a word.
    if (splitSentences(before).length != splitSentences(after).length) {
      return null;
    }
    final parts = wordDiff(before, after);
    if (parts == null) return null;
    final changed = parts.where((part) => part.op != DiffOp.same).toList();
    if (changed.length != 2 ||
        changed.first.op != DiffOp.removed ||
        changed.last.op != DiffOp.added) {
      return null;
    }
    final [was, becomes] = [
      for (final part in changed) part.text.replaceAll(_outerMarks, ''),
    ];
    bool few(String text) =>
        text.isNotEmpty && text.split(RegExp(r'\s+')).length <= 4;
    return few(was) && few(becomes) ? (was, becomes) : null;
  }

  /// More of them than this are easier to look at than to keep in mind.
  static const most = 3;

  /// The longest one, in letters: about a quarter of a minute to listen to.
  static const _longest = 240;

  /// What the voice reads for each of [previews], or null when they are
  /// better looked at: too many or too long, further away than the paragraphs
  /// [near] by, not of the text itself, or nothing one could hear.
  static List<String>? read(
    List<EditPreview> previews, {
    required Set<String> near,
  }) {
    final read = <String>[];
    var count = 0;
    for (final preview in previews) {
      if (preview.error != null) return null;
      final changes = <SpokenChange>[];
      var summary = false;
      for (final row in preview.rows) {
        if (row.before == row.after) continue;
        // Goes along with a change of who does what. It isn't the book.
        if (row.alias.startsWith(summaryRowPrefix)) {
          summary = true;
          continue;
        }
        if (!near.contains(row.alias)) return null;
        final found = _between(_plain(row.before), _plain(row.after));
        if (found == null) return null;
        changes.addAll(found);
      }
      if (changes.isEmpty) return null;
      count += changes.length;
      read.add(
        [
          for (final change in changes) change.spoken,
          if (summary) 'The summary changes to match.',
        ].join('\n'),
      );
    }
    return count == 0 || count > most ? null : read;
  }

  static List<SpokenChange>? _between(String before, String after) {
    if (before.isEmpty || after.isEmpty) return null;
    final was = _sentences(before);
    final becomes = _sentences(after);
    final changes = <SpokenChange>[];
    var i = 0;
    var j = 0;
    while (i < was.length || j < becomes.length) {
      if (i < was.length && j < becomes.length && was[i] == becomes[j]) {
        i++;
        j++;
        continue;
      }
      final (nextI, nextJ) = _nextSame(was, becomes, i, j);
      final old = was.sublist(i, nextI);
      final now = becomes.sublist(j, nextJ);
      if (old.length == now.length) {
        for (final (k, sentence) in old.indexed) {
          changes.add(SpokenChange(sentence, now[k]));
        }
      } else {
        if (old.length > 2 || now.length > 2) return null;
        changes.add(SpokenChange(old.join(' '), now.join(' ')));
      }
      i = nextI;
      j = nextJ;
    }
    for (final change in changes) {
      if (change.before.length > _longest || change.after.length > _longest) {
        return null;
      }
      // Only a comma or a capital: that has to be seen.
      if (_sound(change.before) == _sound(change.after)) return null;
    }
    return changes;
  }

  /// Where [was] from [i] and [becomes] from [j] have the same sentence
  /// again, or the ends of both.
  static (int, int) _nextSame(
    List<String> was,
    List<String> becomes,
    int i,
    int j,
  ) {
    final left = (was.length - i) + (becomes.length - j);
    for (var skipped = 1; skipped < left; skipped++) {
      for (var a = i; a <= i + skipped && a < was.length; a++) {
        final b = j + skipped - (a - i);
        if (b < becomes.length && was[a] == becomes[b]) return (a, b);
      }
    }
    return (was.length, becomes.length);
  }

  static List<String> _sentences(String text) => [
    for (final sentence in splitSentences(text))
      if (sentence.of(text).trim() case final words when words.isNotEmpty)
        words,
  ];

  static String _plain(String text) => text
      .replaceAll(RegExp(r'\{\{[^}]*\}\}|⟦[^⟧]*⟧|\*+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static String _sound(String text) => text.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]', unicode: true),
    '',
  );

  static final _outerMarks = RegExp(
    r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
    unicode: true,
  );
}
