import '../../../core/language/language_profile.dart';
import '../../../core/language/language_text.dart';
import '../../glossary/data/models/glossary.dart';
import '../../glossary/domain/services/glossary_names.dart';
import '../../paragraphs/domain/chapter_text.dart';
import 'misalignment.dart';
import 'translation_issue.dart';

/// Checks run on every translation, with no model call.
///
/// They catch what would otherwise go through silently: replies cut off at
/// the output limit, source text left in the translation, lost image
/// placeholders, text that is far shorter or longer than its source,
/// glossary terms not used, translations one paragraph off, and characters the provider broke in half while
/// streaming.
abstract final class TranslationChecks {
  /// Raised when a rule changes what is flagged in text already translated:
  /// every book is then checked again once (`UpgradeRecheck`).
  static const rulesVersion = 3;

  static final RegExp _imagePlaceholder = RegExp(r'\{\{IMG:(\d+)\}\}');

  /// Stop reasons that mean the reply hit the output token limit.
  static const truncationStopReasons = {'length', 'max_tokens', 'MAX_TOKENS'};

  /// Source text shorter than this is not length-checked; short pieces
  /// vary too much.
  static const _minCharsForRatio = 150;

  /// English characters per Japanese character outside which a text is
  /// flagged. Japanese packs about two to four times more per character.
  /// Other languages scale these by their expected length ratio
  /// ([LanguagePair.lengthRatio]).
  static const minLengthRatio = 0.9;

  /// Below this a text has lost most of itself: an error, not a warning, so
  /// its thin paragraphs are asked for again.
  static const minLengthRatioError = 0.4;

  /// A paragraph with at least this many source letters, and no more
  /// translated letters than source ones, was left untranslated.
  static const _untranslatedMinChars = 8;
  static const maxLengthRatio = 7.0;

  /// The ratio Japanese into English expects; [minLengthRatio] and the
  /// other bounds are written for it.
  static const _japaneseRatio = 2.5;

  /// Runs the checks on [paragraphs], translated between [languages]:
  /// a chapter's, or those of one answer. Untranslated ones are passed over.
  ///
  /// The issue for text left in the source language keeps the code
  /// `leftover_japanese` whatever the language, since stored notes and
  /// reading flags already use it.
  static List<TranslationIssue> run(
    List<ChapterParagraph> paragraphs, {
    List<GlossaryEntry> glossary = const [],
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final issues = <TranslationIssue>[];
    final sourceName = languages.source.name;

    for (final p in paragraphs) {
      final translation = p.translation;
      if (translation == null) continue;
      final lost = lostImages(p.source, translation);
      if (lost.isEmpty) continue;
      issues.add(
        TranslationIssue(
          code: 'image_placeholder',
          severity: IssueSeverity.error,
          alias: p.alias,
          message: 'The picture ${lost.join(', ')} was lost here.',
        ),
      );
    }

    final byChapter = <int, List<ChapterParagraph>>{};
    for (final p in paragraphs) {
      if (p.isTranslated && !p.isPicture) {
        (byChapter[p.chapterIndex] ??= []).add(p);
      }
    }
    for (final part in byChapter.values) {
      final issue = _lengthIssue(part, languages);
      if (issue != null) issues.add(issue);
    }
    for (final chapter in byChapter.keys) {
      issues.addAll(
        _misaligned(
          [
            for (final p in paragraphs)
              if (p.chapterIndex == chapter) p,
          ],
          glossary,
          languages,
        ),
      );
    }

    for (final p in paragraphs) {
      final translation = p.translation;
      if (translation == null) continue;
      final spans = LanguageText.leftoverSpans(languages, translation);
      if (spans.isNotEmpty) {
        final left = LanguageText.sourceLetters(languages.source, translation);
        final untranslated =
            left >= _untranslatedMinChars &&
            left >= LanguageText.translatedLetters(languages, translation);
        issues.add(
          TranslationIssue(
            code: 'leftover_japanese',
            severity: untranslated
                ? IssueSeverity.error
                : IssueSeverity.warning,
            alias: p.alias,
            quote: spans.join(' '),
            message: untranslated
                ? 'This paragraph was left in $sourceName.'
                : '$sourceName left in the translation.',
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

    issues.addAll(_glossaryIssues(paragraphs, glossary, languages));
    return issues;
  }

  /// The pictures of [source] that [translation] does not have.
  static Set<String> lostImages(String source, String translation) {
    if (!source.contains('{{IMG:')) return const {};
    Set<String> of(String text) => {
      for (final m in _imagePlaceholder.allMatches(text)) m.group(0)!,
    };
    return of(source).difference(of(translation));
  }

  /// How long the translation of [paragraphs] is against their source, on
  /// the scale of Japanese into English, so that numbers mean the same
  /// whatever the languages. Null when there is too little text to tell.
  static double? lengthRatio(
    List<ChapterParagraph> paragraphs,
    LanguagePair languages, {
    int minSource = _minCharsForRatio,
  }) {
    var source = 0;
    var translated = 0;
    for (final p in paragraphs) {
      source += LanguageText.sourceLetters(languages.source, p.source);
      translated += LanguageText.translatedLetters(
        languages,
        p.translation ?? '',
      );
    }
    if (source < minSource) return null;
    return translated / source / (languages.lengthRatio / _japaneseRatio);
  }

  static TranslationIssue? _lengthIssue(
    List<ChapterParagraph> paragraphs,
    LanguagePair languages,
  ) {
    final ratio = lengthRatio(paragraphs, languages);
    if (ratio == null) return null;
    final shown = ratio.toStringAsFixed(1);
    if (ratio < minLengthRatio) {
      final lost = ratio < minLengthRatioError;
      return TranslationIssue(
        code: 'too_short',
        severity: lost ? IssueSeverity.error : IssueSeverity.warning,
        alias: paragraphs.first.alias,
        message: lost
            ? 'From here on the translation is far shorter than its source '
                  '(ratio $shown); most of the text is missing.'
            : 'From here on the translation is much shorter than its source '
                  '(ratio $shown); text may be missing.',
      );
    }
    if (ratio <= maxLengthRatio) return null;
    return TranslationIssue(
      code: 'too_long',
      severity: IssueSeverity.warning,
      alias: paragraphs.first.alias,
      message:
          'From here on the translation is much longer than its source '
          '(ratio $shown); text may have been added.',
    );
  }

  static Iterable<TranslationIssue> _misaligned(
    List<ChapterParagraph> paragraphs,
    List<GlossaryEntry> glossary,
    LanguagePair languages,
  ) => [
    for (final found in Misalignment.find(
      paragraphs,
      glossary: glossary,
      languages: languages,
    ))
      TranslationIssue(
        code: misalignedCode,
        severity: IssueSeverity.warning,
        alias: ChapterText.aliasFor(paragraphs.first.chapterIndex, found.from),
        message:
            'From here on the translations seem to stand one paragraph too '
            '${found.down ? 'high' : 'low'}. Moving them '
            '${found.down ? 'down' : 'up'} by one would fix it.',
      ),
  ];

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
    List<ChapterParagraph> checked,
    List<GlossaryEntry> glossary,
    LanguagePair languages,
  ) {
    final language = languages.source;
    bool containsTerm(String text, String term) =>
        LanguageText.containsTerm(language, text, term);
    final issues = <TranslationIssue>[];
    final reported = <String>{};
    final ownTerms = {
      for (final entry in glossary)
        if (!entry.isSystem) entry.term.trim(),
    };
    final familyEntries = <GlossaryEntry>[];
    final names = GlossaryNames(glossary, language, target: languages.target);
    for (final entry in [...glossary, ...names.sharedNames]) {
      final term = entry.term.trim();
      final english = entry.preferredEnglish.trim();
      if (term.isEmpty || english.isEmpty) continue;
      if (entry.isSystem) {
        // Only the words for family: さん or 様 is part of a name, whose
        // own entry is checked, and 先生 is often rightly "teacher".
        if (language.isJapanese &&
            _familyTerms.contains(term) &&
            !ownTerms.contains(term)) {
          familyEntries.add(entry);
        }
        continue;
      }
      for (final p in checked) {
        final translation = p.translation;
        if (translation == null) continue;
        final missing = names.isMissing(entry, p.source, translation);
        if (missing && reported.add('${entry.term}|${p.alias}')) {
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
    // The longest first, so お兄さん is not reported as 兄さん as well.
    familyEntries.sort((a, b) => b.term.length.compareTo(a.term.length));
    for (final p in checked) {
      final translation = p.translation;
      if (translation == null) continue;
      var source = p.source;
      final lower = _squeezed(translation);
      for (final entry in familyEntries) {
        final term = entry.term.trim();
        if (!containsTerm(source, term)) continue;
        source = source.replaceAll(term, '\n');
        // "Nii-chan" is as good as "onii-chan", with or without the dash.
        var english = _squeezed(entry.preferredEnglish);
        if (english.startsWith('onii') || english.startsWith('onee')) {
          english = english.substring(1);
        }
        if (lower.contains(english)) continue;
        issues.add(
          TranslationIssue(
            code: 'glossary',
            severity: IssueSeverity.warning,
            alias: p.alias,
            quote: term,
            message:
                'Glossary says "$term" is "${entry.preferredEnglish}", but it '
                'is not in the translation.',
          ),
        );
      }
    }
    return issues;
  }

  /// The built-in glossary's words for brothers and sisters.
  static const _familyTerms = {
    'お兄さん',
    'お姉さん',
    '兄さん',
    '姉さん',
    'にいさん',
    'ねえさん',
    'にいにい',
    '兄ちゃん',
    '姉ちゃん',
    '兄貴',
    'アニキ',
    '姉貴',
    'アネキ',
    'お兄様',
    'お姉様',
    'お兄ちゃん',
    'お姉ちゃん',
    'おにいちゃん',
    'おねえちゃん',
    'にいちゃん',
    'ねえちゃん',
  };

  static String _squeezed(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'[\s\-‐‑–]'), '');

  /// Those of [paragraphs] whose translation holds one of [earlier]'s, the
  /// text translated before them, though their source is another: the model
  /// copied text it had in front of it. One can be chance and is only
  /// noted; more are errors, to be asked for again.
  static List<TranslationIssue> repeatedFrom(
    List<ChapterParagraph> earlier,
    List<ChapterParagraph> paragraphs,
  ) {
    const minLength = 40;
    final long = [
      for (final p in earlier)
        if ((p.translation?.trim().length ?? 0) >= minLength) p,
    ];
    if (long.isEmpty) return const [];
    final found = <(String, String)>[];
    for (final p in paragraphs) {
      final translation = p.translation;
      if (translation == null || translation.length < minLength) continue;
      final copied = long
          .where(
            (e) =>
                translation.contains(e.translation!.trim()) &&
                !p.source.contains(e.source.trim()),
          )
          .firstOrNull;
      if (copied != null) found.add((p.alias, copied.alias));
    }
    return [
      for (final (alias, copied) in found)
        TranslationIssue(
          code: 'repeated_text',
          severity: found.length > 1
              ? IssueSeverity.error
              : IssueSeverity.warning,
          alias: alias,
          message:
              'This paragraph repeats the translation of $copied, but its '
              'source says something else.',
        ),
    ];
  }

  /// Whether [term] appears in [text] as a word of its own (see
  /// [LanguageText.containsTerm]); Japanese unless [language] says else.
  static bool containsTerm(
    String text,
    String term, [
    LanguageProfile language = LanguageProfile.japanese,
  ]) => LanguageText.containsTerm(language, text, term);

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
