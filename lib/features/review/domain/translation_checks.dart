import '../../glossary/data/models/glossary.dart';
import '../../translation/domain/services/constants.dart';
import 'batch_document.dart';
import 'translation_issue.dart';

/// Checks run on every translated batch, with no model call.
///
/// They catch what the old pipeline let through silently: pages the model
/// left out, replies cut off at the output limit, Japanese left in the
/// English, lost image placeholders, merged or split paragraphs, text that
/// is far shorter or longer than its source, and glossary terms not used.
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
          issues.add(
            TranslationIssue(
              code: 'too_short',
              severity: IssueSeverity.warning,
              alias: firstAlias,
              message:
                  'Page ${page + 1} is much shorter than its source (ratio ${ratio.toStringAsFixed(1)}); text may be missing.',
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
        issues.add(
          TranslationIssue(
            code: 'leftover_japanese',
            severity: IssueSeverity.warning,
            alias: p.alias,
            quote: spans.join(' '),
            message: 'Japanese left in the translation.',
          ),
        );
      }
    }

    issues.addAll(_glossaryIssues(doc, paragraphs, glossary));
    return issues;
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
            source: BatchDocument.contentLines(doc.sourcePages[page]).join('\n'),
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
        final full = p.source.contains(term) ||
            (parts.length > 1 && p.source.contains(parts.join()));
        final partial = !full && parts.length > 1 &&
            parts.any((part) => part.length > 1 && p.source.contains(part));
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
              message: 'Glossary says "$term" is "$english", but it is not in the translation.',
            ),
          );
        }
      }
    }
    return issues;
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
  /// replaces the check issues with [fresh].
  static List<TranslationIssue> merge(
    List<TranslationIssue> existing,
    List<TranslationIssue> fresh,
  ) => [
    ...fresh,
    ...existing.where((issue) => issue.origin != IssueOrigin.check),
  ];
}
