import '../../glossary/data/models/glossary.dart';
import '../../translation/domain/services/constants.dart';
import 'batch_document.dart';
import 'translation_issue.dart';

/// Checks run on every translated batch, with no model call.
///
/// They catch what the old pipeline let through silently: pages the model
/// left out, replies cut off at the output limit, Japanese left in the
/// English, lost image placeholders, merged or split paragraphs, text that
/// is far shorter or longer than its source, glossary terms not used, and
/// characters the provider broke in half while streaming.
abstract final class TranslationChecks {
  static final RegExp _japanese = RegExp(japaneseRegexPattern);
  static final RegExp _imagePlaceholder = RegExp(r'\{\{IMG:(\d+)\}\}');

  /// Stop reasons that mean the reply hit the output token limit.
  static const truncationStopReasons = {'length', 'max_tokens', 'MAX_TOKENS'};

  /// Source pages shorter than this are not length-checked; short pages
  /// vary too much.
  static const _minCharsForRatio = 150;

  /// English characters per Japanese character outside which a page is
  /// flagged. Japanese packs about two to four times more per character.
  static const minLengthRatio = 0.9;

  /// Below this a page has lost most of its text: an error, not a warning,
  /// so the batch is asked for again.
  static const minLengthRatioError = 0.4;

  /// A paragraph with at least this many Japanese letters, and no more
  /// English letters than Japanese ones, was left untranslated.
  static const _untranslatedMinChars = 8;
  static const maxLengthRatio = 7.0;

  static List<TranslationIssue> run(
    BatchDocument doc, {
    List<GlossaryEntry> glossary = const [],
    String? stopReason,
  }) {
    final issues = <TranslationIssue>[];

    if (stopReason != null && truncationStopReasons.contains(stopReason)) {
      issues.add(
        const TranslationIssue(
          code: 'truncated',
          severity: IssueSeverity.error,
          message:
              'The reply stopped at the output token limit, so the end of the batch is missing.',
        ),
      );
    }

    final paragraphs = doc.paragraphs;
    for (var page = 0; page < doc.sourcePages.length; page++) {
      if (doc.isPreserved(page)) continue;
      final source = doc.sourcePages[page];
      final translated = page < doc.translatedPages.length
          ? doc.translatedPages[page] ?? ''
          : '';
      final pageParagraphs = paragraphs.where((p) => p.page == page).toList();
      final firstAlias = pageParagraphs.isEmpty
          ? null
          : pageParagraphs.first.alias;

      if (source.trim().isNotEmpty && translated.trim().isEmpty) {
        issues.add(
          TranslationIssue(
            code: 'missing_page',
            severity: IssueSeverity.error,
            alias: firstAlias,
            message: 'Page ${page + 1} of the batch has no translation.',
          ),
        );
        continue;
      }

      final sourceImages = _imagePlaceholder
          .allMatches(source)
          .map((m) => m.group(0)!)
          .toSet();
      final translatedImages = _imagePlaceholder
          .allMatches(translated)
          .map((m) => m.group(0)!)
          .toSet();
      final lostImages = sourceImages.difference(translatedImages);
      if (lostImages.isNotEmpty) {
        issues.add(
          TranslationIssue(
            code: 'image_placeholder',
            severity: IssueSeverity.error,
            alias: firstAlias,
            message:
                'Page ${page + 1} lost image placeholder(s) ${lostImages.join(', ')}.',
          ),
        );
      }

      final sourceCount = BatchDocument.contentLines(source).length;
      final translatedCount = BatchDocument.contentLines(translated).length;
      if (sourceCount != translatedCount) {
        final firstOff = pageParagraphs.firstWhere(
          (p) => p.translation == null || p.source.isEmpty,
          orElse: () => pageParagraphs.last,
        );
        issues.add(
          TranslationIssue(
            code: 'paragraph_count',
            severity: IssueSeverity.warning,
            alias: firstOff.alias,
            message:
                'Page ${page + 1} has $sourceCount source paragraphs but '
                '$translatedCount translated ones, so from here on the '
                'translations may sit next to the wrong source paragraph. '
                'Translate the batch again to line them up.',
          ),
        );
      }

      final sourceChars = _japaneseChars(source);
      if (sourceChars >= _minCharsForRatio) {
        final ratio = _letters(translated) / sourceChars;
        if (ratio < minLengthRatio) {
          final lost = ratio < minLengthRatioError;
          issues.add(
            TranslationIssue(
              code: 'too_short',
              severity: lost ? IssueSeverity.error : IssueSeverity.warning,
              alias: firstAlias,
              message: lost
                  ? 'Page ${page + 1} is far shorter than its source (ratio ${ratio.toStringAsFixed(1)}); most of its text is missing.'
                  : 'Page ${page + 1} is much shorter than its source (ratio ${ratio.toStringAsFixed(1)}); text may be missing.',
            ),
          );
        } else if (ratio > maxLengthRatio) {
          issues.add(
            TranslationIssue(
              code: 'too_long',
              severity: IssueSeverity.warning,
              alias: firstAlias,
              message:
                  'Page ${page + 1} is much longer than its source (ratio ${ratio.toStringAsFixed(1)}); text may have been added.',
            ),
          );
        }
      }
    }

    for (final p in paragraphs) {
      final translation = p.translation;
      if (translation == null) continue;
      final spans = _japanese
          .allMatches(translation)
          .map((m) => m.group(0)!)
          // Lone punctuation such as 「 is fixed elsewhere; flag words.
          .where((span) => span.runes.any(_isJapaneseLetter))
          .toList();
      if (spans.isNotEmpty) {
        final japanese = _japaneseChars(translation);
        final untranslated = japanese >= _untranslatedMinChars &&
            japanese >= _letters(translation);
        issues.add(
          TranslationIssue(
            code: 'leftover_japanese',
            severity: untranslated ? IssueSeverity.error : IssueSeverity.warning,
            alias: p.alias,
            quote: spans.join(' '),
            message: untranslated
                ? 'This paragraph was left in Japanese.'
                : 'Japanese left in the translation.',
          ),
        );
      }
    }

    for (final p in paragraphs) {
      final translation = p.translation;
      if (translation == null) continue;
      final at = translation.indexOf(brokenCharacter);
      if (at < 0) continue;
      issues.add(
        TranslationIssue(
          code: 'broken_character',
          severity: IssueSeverity.warning,
          alias: p.alias,
          quote: _around(translation, at),
          message:
              'The model sent a broken character ($brokenCharacter) here. '
              'It was most likely a dash, a quote mark or an ellipsis. '
              'Translate the passage again or fix it by hand.',
        ),
      );
    }

    issues.addAll(_glossaryIssues(doc, paragraphs, glossary));
    return issues;
  }

  /// The Unicode replacement character. Providers send it when they cut a
  /// multi-byte character such as an em dash in half while streaming; it
  /// never belongs in a translation.
  static const brokenCharacter = '\uFFFD';

  /// A few words of [text] on both sides of [index].
  static String _around(String text, int index) {
    const reach = 24;
    var start = (index - reach).clamp(0, text.length);
    var end = (index + 1 + reach).clamp(0, text.length);
    if (start > 0) {
      final space = text.indexOf(' ', start);
      if (space >= 0 && space < index) start = space + 1;
    }
    if (end < text.length) {
      final space = text.lastIndexOf(' ', end);
      if (space > index) end = space;
    }
    return text.substring(start, end);
  }

  static List<TranslationIssue> _glossaryIssues(
    BatchDocument doc,
    List<BatchParagraph> paragraphs,
    List<GlossaryEntry> glossary,
  ) {
    final issues = <TranslationIssue>[];
    final reported = <String>{};
    // On a page whose paragraphs do not line up, a paragraph's translation
    // may belong to another source paragraph, so terms are checked against
    // the whole page there instead.
    final misaligned = <int>{
      for (var page = 0; page < doc.sourcePages.length; page++)
        if (!doc.isPreserved(page) &&
            BatchDocument.contentLines(doc.sourcePages[page]).length !=
                BatchDocument.contentLines(
                  page < doc.translatedPages.length
                      ? doc.translatedPages[page] ?? ''
                      : '',
                ).length)
          page,
    };
    final checked = [
      for (final p in paragraphs)
        if (!misaligned.contains(p.page)) p,
      for (final page in misaligned)
        if (page < doc.translatedPages.length &&
            (doc.translatedPages[page] ?? '').trim().isNotEmpty)
          BatchParagraph(
            alias: paragraphs.firstWhere((p) => p.page == page).alias,
            number: paragraphs.firstWhere((p) => p.page == page).number,
            page: page,
            source: BatchDocument.contentLines(
              doc.sourcePages[page],
            ).join('\n'),
            translation: doc.translatedPages[page],
          ),
    ];
    for (final entry in glossary) {
      final term = entry.term.trim();
      final english = entry.preferredEnglish.trim();
      if (entry.isSystem || term.isEmpty || english.isEmpty) continue;
      final parts = term
          .split(RegExp(r'[・･·•]'))
          .where((part) => part.isNotEmpty)
          .toList();
      for (final p in checked) {
        final translation = p.translation;
        if (translation == null || p.source.isEmpty) continue;
        final full =
            containsTerm(p.source, term) ||
            (parts.length > 1 && containsTerm(p.source, parts.join()));
        final partial =
            !full &&
            parts.length > 1 &&
            parts.any(
              (part) => part.length > 1 && containsTerm(p.source, part),
            );
        if (!full && !partial) continue;
        final lower = translation.toLowerCase();
        final used = full
            ? lower.contains(english.toLowerCase()) ||
                  // A full name may be shortened after first mention.
                  (english.contains(' ') &&
                      english
                          .toLowerCase()
                          .split(' ')
                          .any((w) => w.length > 1 && lower.contains(w)))
            : english
                  .toLowerCase()
                  .split(RegExp(r'[\s-]+'))
                  .any((w) => w.length > 1 && lower.contains(w));
        if (!used && reported.add('${entry.term}|${p.alias}')) {
          issues.add(
            TranslationIssue(
              code: 'glossary',
              severity: IssueSeverity.warning,
              alias: p.alias,
              quote: term,
              message:
                  'Glossary says "$term" is "$english", but it is not in the translation.',
            ),
          );
        }
      }
    }
    return issues;
  }

  /// Kanji that follow a name without making it a different word:
  /// honorifics, plurals, family and title suffixes.
  static const _nameSuffixKanji = '様殿君氏達家嬢姫卿王妃兄姉公隊組';

  /// Whether [term] appears in [text] as a word of its own, not as part of
  /// a longer word: a katakana term must not have katakana right before or
  /// after it (リン is not in リンゴ), and a kanji term must not have kanji
  /// around it, except for suffixes such as 様 or 達. Hiragana and other
  /// edges are not checked, since hiragana particles follow names.
  ///
  /// This misses a name written right after another kanji word (山田太郎
  /// for a term 太郎), which is the price of not flagging every compound.
  static bool containsTerm(String text, String term) {
    if (term.isEmpty) return false;
    final first = _scriptOf(term.runes.first);
    final last = _scriptOf(term.runes.last);
    var from = 0;
    while (true) {
      final at = text.indexOf(term, from);
      if (at < 0) return false;
      from = at + 1;
      final before = at == 0 ? null : _runeBefore(text, at);
      final end = at + term.length;
      final after = end >= text.length ? null : _runeAt(text, end);
      final joinedBefore =
          before != null &&
          first != _Script.other &&
          _scriptOf(before) == first;
      final joinedAfter =
          after != null &&
          last != _Script.other &&
          _scriptOf(after) == last &&
          !(last == _Script.kanji &&
              _nameSuffixKanji.contains(String.fromCharCode(after)));
      if (!joinedBefore && !joinedAfter) return true;
    }
  }

  static int _runeBefore(String text, int index) {
    final unit = text.codeUnitAt(index - 1);
    if (index >= 2 && unit >= 0xdc00 && unit <= 0xdfff) {
      return text.substring(index - 2, index).runes.first;
    }
    return unit;
  }

  static int _runeAt(String text, int index) {
    final unit = text.codeUnitAt(index);
    if (unit >= 0xd800 && unit <= 0xdbff && index + 1 < text.length) {
      return text.substring(index, index + 2).runes.first;
    }
    return unit;
  }

  static _Script _scriptOf(int rune) {
    if ((rune >= 0x30a1 && rune <= 0x30fa) ||
        rune == 0x30fc ||
        (rune >= 0xff66 && rune <= 0xff9f) ||
        (rune >= 0x31f0 && rune <= 0x31ff)) {
      return _Script.katakana;
    }
    if ((rune >= 0x4e00 && rune <= 0x9fff) ||
        (rune >= 0x3400 && rune <= 0x4dbf) ||
        (rune >= 0x20000 && rune <= 0x2ffff) ||
        rune == 0x3005) {
      return _Script.kanji;
    }
    return _Script.other;
  }

  static bool _isJapaneseLetter(int rune) =>
      (rune >= 0x3040 && rune <= 0x30ff && rune != 0x30fb && rune != 0x30fc) ||
      (rune >= 0x3400 && rune <= 0x4dbf) ||
      (rune >= 0x4e00 && rune <= 0x9fff) ||
      (rune >= 0xff66 && rune <= 0xff9f);

  static int _japaneseChars(String text) =>
      text.runes.where(_isJapaneseLetter).length;

  static int _letters(String text) =>
      RegExp(r'[A-Za-z]').allMatches(text).length;

  /// Keeps issues that do not come from these checks (AI review, notes) and
  /// replaces the check issues with [fresh], less those the user chose to
  /// ignore (see [TranslationIssue.ignoring]).
  static List<TranslationIssue> merge(
    List<TranslationIssue> existing,
    List<TranslationIssue> fresh,
  ) {
    final ignored = {
      for (final issue in existing)
        if (issue.isIgnoreMarker) issue.ignoreKey,
    };
    return [
      for (final issue in fresh)
        if (!ignored.contains(issue.ignoreKey)) issue,
      ...existing.where((issue) => issue.origin != IssueOrigin.check),
    ];
  }
}

enum _Script { katakana, kanji, other }
