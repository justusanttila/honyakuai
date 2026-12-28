/// Tells which lines of a plain text are chapter headings.
abstract final class ChapterHeadings {
  /// A heading of a text in Japanese or Chinese: `第一章　旅立ち`, `第12話`.
  /// Nothing but a space or a mark may come after the number, as sentences
  /// speak of chapters too (`第三章では`).
  static final _cjk = RegExp(
    r'^(?:【|\[|［|■|●|◆|◇|○|□|☆|★)?\s*'
    '(?:第\\s*[$_digits]+\\s*[話章回節部巻編幕集话节卷编夜]|'
    '[$_digits]+\\s*[話章话])'
    r'(?:$|[\s:：\-－―—–「『【】\]］(（.．·・~～].*$)',
  );

  static const _digits = '0-9０-９一二三四五六七八九十百千〇零両两壱弐参';

  static final _cjkNamed = RegExp(
    '^(?:プロローグ|エピローグ|序章|終章|序幕|終幕|幕間|間章|断章|閑話|外伝|番外編?|'
    'あとがき|後書き|まえがき|前書き|はじめに|おわりに|楔子|引子|序言|前言|尾声|尾聲|'
    '后记|後記|番外|프롤로그|에필로그|외전|작가의 말)'
    r'(?:$|[\s:：\-－―—–「『(（.．·・~～0-9０-９一二三四五六七八九十].*$)',
  );

  static final _korean = RegExp(r'^(?:제\s*)?\d+\s*[화장부권편](?:$|[\s:：.\-–—].*$)');

  static const _chapterWords =
      'chapter|chapitre|kapitel|cap[ií]tulo|cap[ií]tol|capitolo|глава|розділ|'
      'hoofdstuk|rozdzia[łl]|kapitola|b[öo]l[üu]m|luku|fejezet|bab|chương|'
      'part|partie|teil|parte|часть|частина|osa|część|book|livre|buch|libro|'
      'volume|volumen|tome|band|том|книга|episode|épisode|episodio';

  static final _western = RegExp(
    '^(?:$_chapterWords)'
    r'\s*[№#]?\s*(?:\d+|[ivxlc]+|\p{L}+)(?:$|[\s.:\-–—].*$)',
    caseSensitive: false,
    unicode: true,
  );

  /// `1. Kapitel`, `Erstes Kapitel`, `Birinci Bölüm`.
  static final _westernAfter = RegExp(
    r'^(?:\d+\.?|\p{L}+)\s+'
    '(?:kapitel|teil|luku|osa|fejezet|b[öo]l[üu]m|rozdział|kapitola)'
    r'(?:$|\s*[.:\-–—].*$)',
    caseSensitive: false,
    unicode: true,
  );

  static final _westernNamed = RegExp(
    '^(?:prologue|epilogue|foreword|preface|introduction|afterword|interlude|'
    'pr[oó]logo|ep[ií]logo|prolog|epilog|épilogue|avant-propos|préface|'
    'vorwort|nachwort|zwischenspiel|interludio|прол[оo]г|эпилог|предисловие|'
    'послесловие|prologi|epilogi|esipuhe|voorwoord)'
    r'(?:$|\s*[.:\-–—].{0,60}$)',
    caseSensitive: false,
  );

  /// `=== Title ===`, as a text export of this app writes chapters.
  static final marked = RegExp(r'^={2,}\s*(\S.*?)\s*={2,}$');

  /// Whether [line] can only be a heading, wherever it stands.
  static bool isCertain(String line) =>
      marked.hasMatch(line) ||
      line.length <= 45 &&
          !_endsSentence(line) &&
          (_cjk.hasMatch(line) || _korean.hasMatch(line));

  /// Whether [line] is a heading if it stands on its own.
  static bool isLikely(String line) =>
      isCertain(line) ||
      line.length <= 80 &&
          (_cjkNamed.hasMatch(line) && !_endsSentence(line) ||
              _westernNamed.hasMatch(line) ||
              (_western.hasMatch(line) || _westernAfter.hasMatch(line)) &&
                  !(_endsSentence(line) &&
                      line.split(RegExp(r'\s+')).length > 6));

  static final _bareNumber = RegExp(
    '^(?:第\\s*[$_digits]+\\s*[^\\s\\d]|[$_digits]+\\s*[話章话]|'
    '제?\\s*\\d+\\s*[화장부권편]|(?:$_chapterWords)\\s+[\\p{L}\\d]+)[.:：]?\$',
    caseSensitive: false,
    unicode: true,
  );

  /// Whether heading [line] is only a number, whose name may be on the
  /// next line.
  static bool isBareNumber(String line) => _bareNumber.hasMatch(line);

  static bool _endsSentence(String line) =>
      RegExp(r'[。、，,;；.!?！？]$').hasMatch(line) &&
      !RegExp(r'\d\.$').hasMatch(line);

  /// Whether [line] could not be a title or a name: it is long, or ends as
  /// a sentence does.
  static bool looksLikeText(String line) =>
      line.length > 70 || RegExp(r'[。、，,;；.」』”"]$').hasMatch(line);

  static final _numbered = RegExp(
    r'^([0-9０-９]{1,4}|[一二三四五六七八九十百]{1,5}|[IVXLC]{1,7})'
    r'(?:[.．、:：\s　]\s*(\S.{0,60}))?[.．、]?$',
  );

  /// The number that is all of [line], or that a title comes after.
  static ({int number, bool bare})? numberOf(String line) {
    final match = _numbered.firstMatch(line);
    if (match == null) return null;
    final number = _valueOf(match.group(1)!);
    if (number == null) return null;
    return (number: number, bare: match.group(2) == null);
  }

  static int? _valueOf(String text) {
    // Digits come in two widths, sometimes both in one number.
    final digits = String.fromCharCodes([
      for (final c in text.codeUnits)
        c >= 0xFF10 && c <= 0xFF19 ? c - 0xFEE0 : c,
    ]);
    if (digits.codeUnitAt(0) >= 0x30 && digits.codeUnitAt(0) <= 0x39) {
      return int.tryParse(digits);
    }
    const kanji = '一二三四五六七八九';
    if (kanji.contains(text[0]) || '十百'.contains(text[0])) {
      var total = 0;
      var digit = 0;
      for (final c in text.split('')) {
        final value = kanji.indexOf(c) + 1;
        if (value > 0) {
          digit = value;
        } else {
          total += (digit == 0 ? 1 : digit) * (c == '十' ? 10 : 100);
          digit = 0;
        }
      }
      return total + digit;
    }
    const roman = {'I': 1, 'V': 5, 'X': 10, 'L': 50, 'C': 100};
    var total = 0;
    for (var i = 0; i < text.length; i++) {
      final value = roman[text[i]]!;
      final next = i + 1 < text.length ? roman[text[i + 1]]! : 0;
      total += value < next ? -value : value;
    }
    return total;
  }
}
