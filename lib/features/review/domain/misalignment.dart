import 'dart:math' as math;

import '../../../core/language/language_profile.dart';
import '../../../core/language/language_text.dart';
import '../../glossary/data/models/glossary.dart';
import '../../paragraphs/domain/chapter_text.dart';

/// A run of paragraphs whose translations belong to the paragraph beside
/// them, and the move that puts them right.
class Misalignment {
  const Misalignment({
    required this.from,
    required this.to,
    required this.down,
  });

  /// The first and last paragraph of the move, by number, as
  /// `shiftTranslations` takes them. A null [to] is the chapter's end.
  final int from;
  final int? to;

  /// Whether each translation should go one paragraph down or up.
  final bool down;

  /// The runs in [paragraphs], a chapter's or a part of it in order, where
  /// the translations fit the original one paragraph on clearly better than
  /// the one they stand by.
  ///
  /// No single sign proves it, so it adds up what can be seen without
  /// reading the text: quotation marks, question and exclamation marks,
  /// numbers, glossary names and length. A short run or a slim lead says
  /// nothing: a false alarm costs more trust than a missed one.
  static List<Misalignment> find(
    List<ChapterParagraph> paragraphs, {
    List<GlossaryEntry> glossary = const [],
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final found = <Misalignment>[];
    for (final (:run, :toEnd) in _runs(paragraphs)) {
      if (run.length <= _minPairs) continue;
      final signs = _Signs(run, glossary, languages);
      final down = _bestRun(run.length - 1, (i) => signs.lead(i, i + 1));
      final up = _bestRun(run.length - 1, (i) => signs.lead(i + 1, i));
      if (down == null && up == null) continue;
      if (up == null || (down != null && down.lead >= up.lead)) {
        final last = down!.last + 1;
        found.add(
          Misalignment(
            from: run[down.first].number,
            to: toEnd && last == run.length - 1 ? null : run[last].number,
            down: true,
          ),
        );
      } else {
        final last = up.last + 1;
        found.add(
          Misalignment(
            from: run[up.first + 1].number,
            to: toEnd && last == run.length - 1 ? null : run[last].number,
            down: false,
          ),
        );
      }
    }
    return found;
  }

  /// Fewer paragraphs in a row than this are too few to tell.
  static const _minPairs = 5;

  /// How far ahead the paragraph beside must be over the whole run, and on
  /// average for each of its paragraphs.
  static const _minLead = 8.0;
  static const _minAverage = 0.8;

  /// Taken off each paragraph's lead, so a run ends where the signs do.
  static const _drag = 0.3;

  /// Translated paragraphs with none missing in between, pictures aside,
  /// and whether each run goes to the end of [paragraphs].
  static List<({List<ChapterParagraph> run, bool toEnd})> _runs(
    List<ChapterParagraph> paragraphs,
  ) {
    final runs = <({List<ChapterParagraph> run, bool toEnd})>[];
    var run = <ChapterParagraph>[];
    int? expected;
    void close({bool toEnd = false}) {
      if (run.isNotEmpty) runs.add((run: run, toEnd: toEnd));
      run = [];
    }

    for (final p in paragraphs) {
      if (expected != null && p.number != expected) close();
      expected = p.lastNumber + 1;
      if (p.isPicture) continue;
      if (p.isTranslated) {
        run.add(p);
      } else {
        close();
      }
    }
    close(toEnd: true);
    return runs;
  }

  /// The stretch of the [length] paragraphs with the largest [lead] added
  /// up, or null when even that is not clear enough.
  static ({int first, int last, double lead})? _bestRun(
    int length,
    double Function(int index) lead,
  ) {
    var sum = 0.0;
    var first = 0;
    ({int first, int last, double lead})? best;
    for (var i = 0; i < length; i++) {
      if (sum <= 0) {
        sum = 0;
        first = i;
      }
      sum += lead(i) - _drag;
      if (best == null || sum > best.lead) {
        best = (first: first, last: i, lead: sum);
      }
    }
    if (best == null) return null;
    final count = best.last - best.first + 1;
    return count >= _minPairs &&
            best.lead >= _minLead &&
            best.lead / count >= _minAverage
        ? best
        : null;
  }
}

/// What can be seen of each paragraph and each translation of a run.
class _Signs {
  _Signs(
    List<ChapterParagraph> run,
    List<GlossaryEntry> glossary,
    LanguagePair languages,
  ) {
    final names = [
      for (final entry in glossary)
        if (!entry.isSystem &&
            entry.term.trim().isNotEmpty &&
            entry.preferredEnglish.trim().isNotEmpty)
          (
            term: entry.term.trim(),
            words: [
              for (final word in entry.preferredEnglish.toLowerCase().split(
                ' ',
              ))
                if (word.length > 2) word,
            ],
          ),
    ];
    var sourceTotal = 0;
    var translatedTotal = 0;
    for (final p in run) {
      final source = LanguageText.sourceLetters(languages.source, p.source);
      final translated = LanguageText.translatedLetters(
        languages,
        p.translation!,
      );
      sourceTotal += source;
      translatedTotal += translated;
      _sources.add(
        _Look(p.source, source, {
          for (final (i, name) in names.indexed)
            if (LanguageText.containsTerm(
              languages.source,
              p.source,
              name.term,
            ))
              i,
        }),
      );
      final lower = p.translation!.toLowerCase();
      _translations.add(
        _Look(p.translation!, translated, {
          for (final (i, name) in names.indexed)
            if (name.words.any(lower.contains)) i,
        }),
      );
    }
    _ratio = sourceTotal == 0 ? 1 : translatedTotal / sourceTotal;
  }

  final _sources = <_Look>[];
  final _translations = <_Look>[];

  /// Letters of translation for each of the original, over the whole run:
  /// being one off barely changes it.
  late final double _ratio;

  /// How much better the translation at [index] fits the original at
  /// [other] than its own.
  double lead(int index, int other) => _fit(other, index) - _fit(index, index);

  double _fit(int source, int translation) {
    final s = _sources[source];
    final t = _translations[translation];
    var fit = 0.0;
    if (s.spoken != t.spoken) fit -= 1.5;
    if (s.asks != t.asks) fit -= 0.7;
    if (s.exclaims != t.exclaims) fit -= 0.3;
    fit += 1.5 * s.numbers.intersection(t.numbers).length;
    fit += 1.5 * s.names.intersection(t.names).length;
    fit -= 0.7 * s.names.difference(t.names).length;
    // Some letters are added to both, as short lines vary too much.
    final off = math.log((t.letters + 10) / (s.letters * _ratio + 10));
    return fit - 1.5 * math.min(1.0, off.abs());
  }
}

/// The signs of one text.
class _Look {
  _Look(String text, this.letters, this.names)
    : spoken = _opening.hasMatch(text),
      asks = text.contains('?') || text.contains('？'),
      exclaims = text.contains('!') || text.contains('！'),
      numbers = {
        for (final m in _number.allMatches(_plainDigits(text))) m.group(0)!,
      };

  /// Whether it starts as speech does.
  final bool spoken;
  final bool asks;
  final bool exclaims;
  final Set<String> numbers;
  final int letters;

  /// The glossary names in it, by their place in the glossary.
  final Set<int> names;

  static final _opening = RegExp('^\\s*[「『“"‘\'«„]');
  static final _number = RegExp(r'\d+');

  static String _plainDigits(String text) => text.replaceAllMapped(
    RegExp('[０-９]'),
    (m) => String.fromCharCode(m.group(0)!.codeUnitAt(0) - 0xFEE0),
  );
}
