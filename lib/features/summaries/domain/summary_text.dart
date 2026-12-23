import '../../../core/language/language_profile.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/session/batch_sizing.dart';

/// How a model is asked for a chapter's summary, and what is read out of
/// its answer.
///
/// The summary is for finding the place where something happened, not for
/// reading instead of the text: each line names its paragraph.
abstract final class SummaryText {
  /// Tokens of translation for each line.
  static const _tokensPerLine = 1000;

  /// A line longer than this is no summary.
  static const _maxCharacters = 400;

  /// The lines wanted for [tokens] tokens of translation.
  static int linesFor(int tokens) {
    final lines = (tokens / _tokensPerLine).round();
    return lines < 1 ? 1 : lines;
  }

  /// The tokens the translation of [paragraphs] is expected to take,
  /// counted from the original as a run counts its batches.
  static int tokensOf(
    Iterable<ChapterParagraph> paragraphs,
    LanguagePair languages,
  ) {
    var characters = 0;
    var count = 0;
    for (final p in paragraphs) {
      if (p.isPicture) continue;
      characters += p.source.length;
      count++;
    }
    return BatchMeasure(
      maxAnswerTokens: 0,
      languages: languages,
    ).answerTokens(characters: characters, paragraphs: count);
  }

  /// How many lines suit a chapter, as the assistant is told.
  static String lengthOf(
    Iterable<ChapterParagraph> paragraphs,
    LanguagePair languages,
  ) {
    final lines = linesFor(tokensOf(paragraphs, languages));
    return 'about $lines line${lines == 1 ? '' : 's'}';
  }

  /// What a line is, as the model is told.
  static String instructions(LanguagePair languages) =>
      'Each line is one sentence in ${languages.target.name}, with the number '
      'of the paragraph where it happens. Pick what later '
      'chapters may refer back to: events, promises, debts, reveals, who '
      'knows what. Say who did what to whom by name, as the glossary has the '
      'names; where the text leaves it open write "unclear who" and never '
      'guess. No mood, no small talk.';

  /// The lines as a model gives them: each an item of its own, so nothing
  /// has to be split again.
  static Map<String, dynamic> schema(String description) => {
    'type': 'array',
    'description': description,
    'items': {
      'type': 'object',
      'properties': {
        'chapter': {'type': 'integer', 'description': 'Chapter number.'},
        'paragraph': {
          'type': 'integer',
          'description': 'Number of the paragraph where it happens.',
        },
        'line': {'type': 'string', 'description': 'One sentence.'},
      },
      'required': ['chapter', 'paragraph', 'line'],
      'additionalProperties': false,
    },
  };

  /// [schema] as written out for a model that calls no tools.
  static const example =
      '"summaries": [{"chapter": <number>, "paragraph": <number>, '
      '"line": "..."}]';

  static final _line = RegExp(
    r'^[\s\-•*–]*(?:[⟦\[(]\s*)?(\d+)(?:\s*[⟧\])])?\s*[.:)–-]?\s+(.+)$',
  );
  static final _breaks = RegExp(r'[\r\n\u2028\u2029]+');

  /// The bullet of a line, with the number of its paragraph if it has one.
  static final _marker = RegExp(r'^\s*[-•*–]\s*(?:\d+\s+)?');

  /// The start of text that goes on with a sentence begun before it: a
  /// closing quotation mark, a comma or a small letter.
  static final _goesOn = RegExp(
    r'^\s*(?:["”’]\s|["”’]?[,.;:!?]|\p{Ll})',
    unicode: true,
  );
  static final _sentenceEnd = RegExp(r'[.!?…]["”’)\]]*\s*$');
  static final _startsLine = RegExp(r'^\s*[-•*–⟦\[(]*\s*\d+\D');

  /// Quotation marks and brackets a provider left around a list it could
  /// not read.
  static final _before = RegExp(r"^[\s\[]*['`]+(?=\s*[-•*–]\s*\d)");
  static final _after = RegExp(r"(?<=[.!?…][”’]?)['`]+[\s\]]*$");

  /// [value] as one text. Some providers split text at its commas and pass
  /// the pieces on as a list, so pieces that don't start a line or a
  /// sentence of their own are put back together with the comma.
  static String? _text(Object? value) {
    if (value is String) return value;
    if (value is! List) return null;
    final out = StringBuffer();
    var last = '';
    for (final part in value.whereType<String>()) {
      if (out.isNotEmpty) {
        final apart =
            _startsLine.hasMatch(part) ||
            (_sentenceEnd.hasMatch(last) && !_goesOn.hasMatch(part));
        out.write(
          apart
              ? '\n'
              : part.startsWith(RegExp(r'\s|["”’]\s'))
              ? ','
              : ', ',
        );
      }
      out.write(part);
      last = part;
    }
    return out.toString();
  }

  static List<String> _linesIn(String text) => text
      .replaceAll(r'\n', '\n')
      .replaceFirst(_before, '')
      .replaceFirst(_after, '')
      .split(_breaks);

  static int? _number(Object? value) => switch (value) {
    final int number => number,
    final num number => number.toInt(),
    final String text => int.tryParse(
      RegExp(r'(\d+)\D*$').firstMatch(text)?.group(1) ?? '',
    ),
    _ => null,
  };

  /// The lines of [answer] for chapter [number], each as "- 12 " and its
  /// text. [answer] is a list as in [schema], or the lines under each
  /// chapter's number, which models write too.
  static List<String> linesOf(Object? answer, int number) {
    if (answer is List) {
      return [
        for (final item in answer)
          if (item is Map && _number(item['chapter']) == number)
            if ((_number(item['paragraph']), _text(item['line'])) case (
              final int paragraph,
              final String text,
            ))
              '- $paragraph ${_linesIn(text).join(' ').replaceFirst(_marker, '').trim()}',
      ];
    }
    if (answer is! Map) return const [];
    final text = _text(answer['$number']);
    if (text == null) return const [];
    final lines = _linesIn(text);
    // A string that was ended at a quotation mark inside it leaves its rest
    // behind as keys that are no chapter: the line that was cut is no good.
    final keys = [for (final key in answer.keys) '$key'];
    final next = keys.elementAtOrNull(keys.indexOf('$number') + 1);
    if (next != null && int.tryParse(next) == null) lines.removeLast();
    return lines;
  }

  /// The [lines] by paragraph row. [rows] gives the row for each number the
  /// model saw. A line that names none of them brings nothing, and more
  /// than twice the [wanted] lines are cut off.
  static Map<int, String> parse(
    List<String> lines, {
    required Map<int, int> rows,
    required int wanted,
  }) {
    final result = <int, String>{};
    var count = 0;
    for (final raw in lines) {
      if (count >= wanted * 2) break;
      final match = _line.firstMatch(raw);
      final row = match == null ? null : rows[int.parse(match.group(1)!)];
      if (row == null) continue;
      final text = match!.group(2)!.trim();
      if (text.length > _maxCharacters) continue;
      result[row] = result.containsKey(row) ? '${result[row]}\n$text' : text;
      count++;
    }
    return result;
  }

  /// [text] as the one line of a paragraph, for a line written on its own.
  /// Throws an [ArgumentError] that says what is wrong when it is more than
  /// that.
  static String single(Object? value) {
    final lines = [
      for (final line in _linesIn(_text(value) ?? ''))
        if (line.trim().isNotEmpty) line,
    ];
    if (lines.length > 1) {
      throw ArgumentError(
        'A summary line is one sentence about one paragraph. Give each line '
        'to the paragraph where it happens.',
      );
    }
    if (lines.isEmpty) return '';
    final line = lines.single.replaceFirst(_marker, '').trim();
    if (line.length > _maxCharacters) {
      throw ArgumentError(
        'The summary line is too long: one sentence, at most '
        '$_maxCharacters characters.',
      );
    }
    return line;
  }
}
