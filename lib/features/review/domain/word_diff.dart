/// Word-level differences between an old and a new version of a paragraph,
/// for the assistant's edit proposal cards.
library;

enum DiffOp { same, removed, added }

class DiffPart {
  const DiffPart(this.op, this.text);

  final DiffOp op;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is DiffPart && other.op == op && other.text == text;

  @override
  int get hashCode => Object.hash(op, text);

  @override
  String toString() => '${op.name}(${text.replaceAll('\n', r'\n')})';
}

/// Splits text into words, whitespace runs and single other characters.
///
/// Latin words (with inner apostrophes and hyphens, as in "don't" or
/// "well-known") and numbers stay whole. Japanese and Chinese characters,
/// punctuation and symbols are one token each, since Japanese has no spaces
/// to split words on.
List<String> diffTokens(String text) {
  final tokens = <String>[];
  for (final m in _token.allMatches(text)) {
    tokens.add(m[0]!);
  }
  return tokens;
}

final _token = RegExp(
  r"\s+|[\p{L}\p{N}](?:[\p{L}\p{N}]|['’\-](?=[\p{L}\p{N}]))*|.",
  unicode: true,
  dotAll: true,
);

final _cjk = RegExp(
  r'[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}ー]',
  unicode: true,
);

/// The word-level diff from [before] to [after], or null when so much changed
/// that showing the old and new text whole is easier to read.
///
/// Runs of changes are joined across the spaces between them, so a changed
/// phrase reads as one struck-through phrase followed by its replacement
/// instead of alternating word by word.
List<DiffPart>? wordDiff(String before, String after, {double minKept = 0.4}) {
  final a = _split(before);
  final b = _split(after);
  // Very long paragraphs: avoid a huge table and show them whole.
  if (a.length * b.length > 4000000) return null;

  final parts = _lcsDiff(a, b);

  // How much of the text survives unchanged, ignoring spaces.
  var kept = 0;
  for (final p in parts) {
    if (p.op == DiffOp.same) kept += _visible(p.text);
  }
  final longest = [
    _visible(before),
    _visible(after),
  ].reduce((x, y) => x > y ? x : y);
  if (longest == 0) return parts;
  if (kept / longest < minKept) return null;
  return _group(parts);
}

List<String> _split(String text) {
  final out = <String>[];
  for (final t in diffTokens(text)) {
    // A run of Japanese letters is matched as one word by \p{L}; diff it by
    // character instead.
    if (t.length > 1 && _cjk.hasMatch(t)) {
      out.addAll(_splitCjk(t));
    } else {
      out.add(t);
    }
  }
  return out;
}

Iterable<String> _splitCjk(String word) sync* {
  final buffer = StringBuffer();
  for (final rune in word.runes) {
    final ch = String.fromCharCode(rune);
    if (_cjk.hasMatch(ch)) {
      if (buffer.isNotEmpty) {
        yield buffer.toString();
        buffer.clear();
      }
      yield ch;
    } else {
      buffer.write(ch);
    }
  }
  if (buffer.isNotEmpty) yield buffer.toString();
}

int _visible(String text) => text.replaceAll(RegExp(r'\s'), '').length;

List<DiffPart> _lcsDiff(List<String> a, List<String> b) {
  // Trim the common start and end first; most edits touch a few words.
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }

  final n = endA - start, m = endB - start;
  final table = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      table[i][j] = a[start + i] == b[start + j]
          ? table[i + 1][j + 1] + 1
          : (table[i + 1][j] >= table[i][j + 1]
                ? table[i + 1][j]
                : table[i][j + 1]);
    }
  }

  final parts = <DiffPart>[];
  void push(DiffOp op, String text) {
    if (parts.isNotEmpty && parts.last.op == op) {
      parts[parts.length - 1] = DiffPart(op, parts.last.text + text);
    } else {
      parts.add(DiffPart(op, text));
    }
  }

  for (var k = 0; k < start; k++) {
    push(DiffOp.same, a[k]);
  }
  var i = 0, j = 0;
  while (i < n || j < m) {
    if (i < n && j < m && a[start + i] == b[start + j]) {
      push(DiffOp.same, a[start + i]);
      i++;
      j++;
    } else if (j < m && (i == n || table[i][j + 1] > table[i + 1][j])) {
      push(DiffOp.added, b[start + j]);
      j++;
    } else {
      push(DiffOp.removed, a[start + i]);
      i++;
    }
  }
  for (var k = endA; k < a.length; k++) {
    push(DiffOp.same, a[k]);
  }
  return parts;
}

/// Joins changes separated only by spaces into one removed + one added run.
List<DiffPart> _group(List<DiffPart> parts) {
  final out = <DiffPart>[];
  var i = 0;
  while (i < parts.length) {
    if (parts[i].op == DiffOp.same) {
      out.add(parts[i]);
      i++;
      continue;
    }
    final removed = StringBuffer(), added = StringBuffer();
    while (i < parts.length) {
      final p = parts[i];
      if (p.op == DiffOp.removed) {
        removed.write(p.text);
        i++;
      } else if (p.op == DiffOp.added) {
        added.write(p.text);
        i++;
      } else if (i + 1 < parts.length &&
          p.text.trim().isEmpty &&
          parts[i + 1].op != DiffOp.same) {
        // Only spaces between two changes: fold them into both sides.
        removed.write(p.text);
        added.write(p.text);
        i++;
      } else {
        break;
      }
    }
    var r = removed.toString(), a = added.toString();
    // Folded spaces alone are not a change on that side.
    if (r.trim().isEmpty) r = '';
    if (a.trim().isEmpty) a = '';
    // Spaces both sides end with go after the change, so the struck text and
    // its replacement don't run into the next word.
    var tail = '';
    if (r.isNotEmpty && a.isNotEmpty) {
      final rt = _trailingSpace.firstMatch(r)![0]!;
      final at = _trailingSpace.firstMatch(a)![0]!;
      if (rt.isNotEmpty && rt == at) {
        tail = rt;
        r = r.substring(0, r.length - rt.length);
        a = a.substring(0, a.length - at.length);
      }
    }
    if (r.isNotEmpty) out.add(DiffPart(DiffOp.removed, r));
    if (a.isNotEmpty) out.add(DiffPart(DiffOp.added, a));
    if (tail.isNotEmpty) {
      if (i < parts.length && parts[i].op == DiffOp.same) {
        parts[i] = DiffPart(DiffOp.same, tail + parts[i].text);
      } else {
        out.add(DiffPart(DiffOp.same, tail));
      }
    }
  }
  return out;
}

final _trailingSpace = RegExp(r'\s*$');
