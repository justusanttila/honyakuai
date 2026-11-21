/// Lines of a page that belong to one paragraph.
///
/// Web novels sometimes break a sentence over two lines, so that a line
/// stops in the middle of a sentence ("…隣の皆女の") and the next line goes
/// on with it ("子とは友人みたいだ。"). Every line is a paragraph to the
/// model, so such a sentence used to be translated in two halves. Before a
/// page goes to the model its lines are put back together here: lines that
/// plainly go on in the next line ([continues]) and lines a person joined
/// by hand in Review, which are remembered in the page's HTML ([read],
/// [write]) so that translating the batch again keeps them joined.
abstract final class ParagraphJoins {
  static final RegExp _comment = RegExp(
    r'\s*<!--\s*honyakuai-join:\s*([\d,\s]*)-->',
  );

  /// The line breaks joined by hand in page [html]: each number is the
  /// line (counted from 0 among the page's lines with text, as converted,
  /// before any joining) that runs on into the next one.
  static Set<int> read(String html) {
    final match = _comment.firstMatch(html);
    if (match == null) return const {};
    return {
      for (final part in match.group(1)!.split(','))
        if (int.tryParse(part.trim()) case final n?) n,
    };
  }

  /// [html] remembering [joins] (see [read]) in a comment at its end,
  /// which the reader and exports ignore.
  static String write(String html, Set<int> joins) {
    final without = html.replaceAll(_comment, '');
    if (joins.isEmpty) return without;
    final sorted = joins.toList()..sort();
    return '$without<!-- honyakuai-join:${sorted.join(',')} -->';
  }

  static const _openers = {
    '「': '」',
    '『': '』',
    '（': '）',
    '(': ')',
    '【': '】',
    '〈': '〉',
    '《': '》',
    '“': '”',
    '<': '>',
  };

  /// Endings after which a Japanese sentence cannot stop: case particles
  /// and the comma.
  static const _midSentenceEnds = {
    'の',
    'が',
    'を',
    'に',
    'へ',
    'で',
    'と',
    'は',
    'も',
    'や',
    '、',
    '，',
  };

  /// A line has to be at least this long to be taken for half a sentence:
  /// short lines that end on a particle are usually meant that way.
  static const minBrokenLength = 12;

  /// Kana, kanji, iteration and prolonged-sound marks, Latin letters and
  /// digits: how running text starts.
  static final RegExp _textStart = RegExp(
    r'^[ぁ-ゟ゠-ヿ㐀-䶿一-鿿豈-﫿'
    r'０-９Ａ-Ｚａ-ｚｦ-ﾟー々〆A-Za-z0-9]',
  );

  static String _trim(String s) => s.replaceAll(RegExp(r'^[\s　]+|[\s　]+$'), '');

  static bool _isSpecial(String line) =>
      line.startsWith('#') ||
      line.startsWith('{{IMG:') ||
      line.startsWith('---') ||
      line.startsWith('***');

  /// Whether line [a] stops in the middle of a sentence that line [b] goes
  /// on with.
  static bool continues(String a, String b) {
    final x = _trim(a);
    final y = _trim(b);
    if (x.isEmpty || y.isEmpty) return false;
    if (_isSpecial(x) || _isSpecial(y)) return false;
    if (_openers.containsKey(y[0])) return false;

    // A quote opened in [a] and closed in [b].
    for (final MapEntry(key: open, value: close) in _openers.entries) {
      if (open == close) continue;
      final balance = open.allMatches(x).length - close.allMatches(x).length;
      if (balance <= 0) continue;
      final closeAt = y.indexOf(close);
      final reopenAt = y.indexOf(open);
      if (closeAt >= 0 && (reopenAt < 0 || reopenAt > closeAt)) return true;
    }

    if (x.runes.length < minBrokenLength) return false;
    if (!_midSentenceEnds.contains(x[x.length - 1])) return false;
    return _textStart.hasMatch(y);
  }

  /// [a] and [b] as one line of Japanese.
  static String joinSource(String a, String b) {
    final x = a.trimRight();
    final y = _trim(b);
    final space =
        RegExp(r'[A-Za-z0-9.,!?]$').hasMatch(x) &&
        RegExp(r'^[A-Za-z0-9]').hasMatch(y);
    return space ? '$x $y' : '$x$y';
  }

  /// [a] and [b] as one line of English.
  static String joinTranslation(String? a, String? b) {
    final x = a?.trim() ?? '';
    final y = b?.trim() ?? '';
    if (x.isEmpty) return y;
    if (y.isEmpty) return x;
    return '$x $y';
  }

  /// Which of [markdown]'s lines with text make up each paragraph once
  /// lines are joined: by their number among the lines with text. Lines
  /// right after each other (no blank line between) are joined when
  /// [continues] says so and [auto] is on; the lines in [manual] are
  /// joined with the next one whatever is between them.
  static List<List<int>> groups(
    String markdown, {
    Set<int> manual = const {},
    bool auto = true,
  }) {
    final lines = markdown.split('\n');
    final result = <List<int>>[];
    var content = -1;
    var blankBefore = false;
    String? current;
    for (final line in lines) {
      if (line.trim().isEmpty) {
        blankBefore = true;
        continue;
      }
      content++;
      final join =
          current != null &&
          (manual.contains(content - 1) ||
              (auto && !blankBefore && continues(current, line)));
      if (join) {
        result.last.add(content);
        current = joinSource(current, line);
      } else {
        result.add([content]);
        current = line;
      }
      blankBefore = false;
    }
    return result;
  }

  /// [markdown] with the lines of each paragraph (see [groups]) joined
  /// into one. Blank lines between paragraphs are kept.
  static String apply(
    String markdown, {
    Set<int> manual = const {},
    bool auto = true,
  }) {
    final grouped = groups(markdown, manual: manual, auto: auto);
    if (grouped.every((g) => g.length == 1)) return markdown;
    final lines = markdown.split('\n');
    final joined = {for (final g in grouped) ...g.skip(1)};
    final out = <String>[];
    var content = -1;
    // Blank lines seen since the last line with text.
    final pendingBlank = <String>[];
    String? merged;
    for (final line in lines) {
      if (line.trim().isEmpty) {
        pendingBlank.add(line);
        continue;
      }
      content++;
      if (joined.contains(content)) {
        // Part of the paragraph before: the blank lines between go.
        pendingBlank.clear();
        merged = joinSource(merged!, line);
        out[out.length - 1] = merged;
        continue;
      }
      out.addAll(pendingBlank);
      pendingBlank.clear();
      merged = line;
      out.add(line);
    }
    out.addAll(pendingBlank);
    return out.join('\n');
  }
}
