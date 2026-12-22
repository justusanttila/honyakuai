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

  /// What a line is, as the model is told.
  static String instructions(LanguagePair languages) =>
      'Each line is "- 12 " and one sentence in ${languages.target.name}, '
      '12 being the number of the paragraph where it happens. Pick what later '
      'chapters may refer back to: events, promises, debts, reveals, who '
      'knows what. Say who did what to whom by name, as the glossary has the '
      'names; where the text leaves it open write "unclear who" and never '
      'guess. No mood, no small talk.';

  static final _line = RegExp(
    r'^[\s\-•*–]*(?:[⟦\[(]\s*)?(\d+)(?:\s*[⟧\])])?\s*[.:)–-]?\s+(.+)$',
  );
  static final _bullet = RegExp(r'^[\s\-•*–]+');

  /// The lines in [answer] by paragraph row. [rows] gives the row for each
  /// number the model saw. A line with a number that was not there goes to
  /// the paragraph of the line before it, or the first. Anything that
  /// isn't text brings nothing, and more than twice the [wanted] lines are
  /// cut off.
  static Map<int, String> parse(
    Object? answer, {
    required Map<int, int> rows,
    required int wanted,
  }) {
    final given = switch (answer) {
      final String text => text.replaceAll(r'\n', '\n').split('\n'),
      final List list => [
        for (final item in list)
          if (item is String) item,
      ],
      _ => const <String>[],
    };
    if (rows.isEmpty) return const {};
    final result = <int, String>{};
    var at = rows.values.first;
    var count = 0;
    for (final raw in given) {
      if (count >= wanted * 2) break;
      final match = _line.firstMatch(raw);
      final row = match == null ? null : rows[int.parse(match.group(1)!)];
      final text =
          (row == null ? raw.replaceFirst(_bullet, '') : match!.group(2)!)
              .trim();
      if (text.isEmpty || text.length > _maxCharacters) continue;
      at = row ?? at;
      result[at] = result.containsKey(at) ? '${result[at]}\n$text' : text;
      count++;
    }
    return result;
  }
}
