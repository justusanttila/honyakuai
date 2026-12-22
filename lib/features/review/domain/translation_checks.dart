import '../../../core/language/language_profile.dart';
import '../../../core/language/language_text.dart';
import '../../glossary/data/models/glossary.dart';
import 'batch_document.dart';
import 'translation_issue.dart';

/// Checks run on every translated batch, with no model call.
///
/// They catch what the old pipeline let through silently: pages the model
/// left out, replies cut off at the output limit, source text left in the
/// translation, lost image placeholders, merged or split paragraphs, text that
/// is far shorter or longer than its source, glossary terms not used, and
/// characters the provider broke in half while streaming.
abstract final class TranslationChecks {
  static final RegExp _imagePlaceholder = RegExp(r'\{\{IMG:(\d+)\}\}');

  /// Stop reasons that mean the reply hit the output token limit.
  static const truncationStopReasons = {'length', 'max_tokens', 'MAX_TOKENS'};

  /// Source pages shorter than this are not length-checked; short pages
  /// vary too much.
  static const _minCharsForRatio = 150;

  /// English characters per Japanese character outside which a page is
  /// flagged. Japanese packs about two to four times more per character.
  /// Other languages scale these by their expected length ratio
  /// ([LanguagePair.lengthRatio]).
  static const minLengthRatio = 0.9;

  /// Below this a page has lost most of its text: an error, not a warning,
  /// so the batch is asked for again.
  static const minLengthRatioError = 0.4;

  /// A paragraph with at least this many source letters, and no more
  /// translated letters than source ones, was left untranslated.
  static const _untranslatedMinChars = 8;
  static const maxLengthRatio = 7.0;

  /// The ratio Japanese into English expects; [minLengthRatio] and the
  /// other bounds are written for it.
  static const _japaneseRatio = 2.5;

  /// Runs the checks on a batch translated between [languages].
  ///
  /// The issue for text left in the source language keeps the code
  /// `leftover_japanese` whatever the language, since stored reviews and
  /// reading flags already use it.
  static List<TranslationIssue> run(
    BatchDocument doc, {
    List<GlossaryEntry> glossary = const [],
    String? stopReason,
    LanguagePair languages = LanguagePair.japaneseToEnglish,
  }) {
    final issues = <TranslationIssue>[];
    final scale = languages.lengthRatio / _japaneseRatio;
    final sourceName = languages.source.name;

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

      final sourceChars = LanguageText.sourceLetters(languages.source, source);
      if (sourceChars >= _minCharsForRatio) {
        final measured =
            LanguageText.translatedLetters(languages, translated) / sourceChars;
        // Shown on the Japanese scale, so the numbers in messages mean the
        // same whatever the languages.
        final ratio = measured / scale;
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
      final spans = LanguageText.leftoverSpans(languages, translation);
      if (spans.isNotEmpty) {
        final left = LanguageText.sourceLetters(languages.source, translation);
        final untranslated = left >= _untranslatedMinChars &&
            left >= LanguageText.translatedLetters(languages, translation);
        issues.add(
          TranslationIssue(
            code: 'leftover_japanese',
            severity: untranslated ? IssueSeverity.error : IssueSeverity.warning,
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

    issues.addAll(
      _glossaryIssues(doc, paragraphs, glossary, languages.source),
    );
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
    LanguageProfile language,
  ) {
    bool containsTerm(String text, String term) =>
        LanguageText.containsTerm(language, text, term);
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
    final ownTerms = {
      for (final entry in glossary)
        if (!entry.isSystem) entry.term.trim(),
    };
    final familyEntries = <GlossaryEntry>[];
    for (final entry in glossary) {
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

  /// Paragraphs of [document] whose translation holds one of [previous],
  /// the batch before it, though their source is another: the model copied
  /// text it had in front of it. One can be chance and is only noted; more
  /// send the batch back.
  static List<TranslationIssue> repeatedFrom(
    BatchDocument previous,
    BatchDocument document,
  ) {
    const minLength = 40;
    final earlier = [
      for (final p in previous.paragraphs)
        if ((p.translation?.trim().length ?? 0) >= minLength) p,
    ];
    if (earlier.isEmpty) return const [];
    final found = <(String, String)>[];
    for (final p in document.paragraphs) {
      final translation = p.translation;
      if (translation == null || translation.length < minLength) continue;
      final copied = earlier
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
              'This paragraph repeats the translation of $copied from the '
              'batch before, but its source says something else.',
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

