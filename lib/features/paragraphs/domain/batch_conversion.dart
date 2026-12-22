import 'dart:convert';

import '../../../core/text/furigana.dart';
import '../../epub/domain/services/epub_parser.dart';
import '../../review/domain/translation_issue.dart';
import '../../translation/domain/services/html_debris.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import 'source_lines.dart';

/// The comment that stood between the pages of a batch, also as a model
/// may have garbled it.
final _pageSeparator = RegExp(
  r'\n*[ \t]*(?:<!--\s*)?PAGE_SEPARATOR\s*-->[ \t]*\n*',
);

/// A book's text as versions before 27 stored it: in batches, each one
/// request to the model holding a few chapters or part of one.
class StoredBatch {
  const StoredBatch({
    required this.batchIndex,
    required this.chapters,
    required this.originalText,
    required this.translatedText,
    required this.isTranslated,
    required this.sourceMarkdown,
    required this.translatedMarkdown,
    required this.issues,
  });

  final int batchIndex;

  /// The chapters in the batch, one for each page of its text, with the
  /// part of the chapter it is where a long one was cut.
  final List<({int chapterId, int part})> chapters;
  final String originalText;
  final String translatedText;
  final bool isTranslated;
  final String sourceMarkdown;
  final String translatedMarkdown;
  final String issues;
}

class StoredChapter {
  const StoredChapter({
    required this.id,
    required this.imageRefs,
    this.translatedHtml,
  });

  final int id;
  final List<String> imageRefs;

  /// The oldest versions kept a chapter's translation here.
  final String? translatedHtml;
}

/// A paragraph row made from a batch.
class ConvertedLine {
  ConvertedLine(
    this.source, {
    this.gapBefore = false,
    this.joined = false,
    this.translation = '',
  });

  final String source;
  final bool gapBefore;
  final bool joined;
  String translation;
  final List<TranslationIssue> notes = [];
}

class ConvertedChapter {
  ConvertedChapter(this.id, this.lines, this.imageRefs, this.paragraphCount);

  final int id;
  final List<ConvertedLine> lines;
  final List<String> imageRefs;

  /// Null when none of the original is here; more than [lines] when part
  /// of it isn't.
  final int? paragraphCount;
}

/// Turns a book's batches into the rows of its chapters: each line of the
/// original with its translation, its readings taken from the stored HTML,
/// lines joined by hand or by the model as they were, and the notes on
/// their paragraphs.
List<ConvertedChapter> convertBatches(
  List<StoredChapter> chapters,
  List<StoredBatch> batches,
) {
  final refs = {
    for (final c in chapters) c.id: [...c.imageRefs],
  };
  final parts = <int, List<(int, int, _Page)>>{};
  for (final batch in batches) {
    final pages = _pagesOf(batch, refs);
    for (final (k, page) in pages.indexed) {
      if (batch.chapters.isEmpty) break;
      final at = batch.chapters[k.clamp(0, batch.chapters.length - 1)];
      (parts[at.chapterId] ??= []).add((at.part, batch.batchIndex, page));
    }
  }
  return [
    for (final chapter in chapters)
      _chapterOf(
        chapter,
        (parts[chapter.id] ?? [])..sort((a, b) {
          final byPart = a.$1.compareTo(b.$1);
          return byPart != 0 ? byPart : a.$2.compareTo(b.$2);
        }),
        refs[chapter.id]!,
      ),
  ];
}

ConvertedChapter _chapterOf(
  StoredChapter chapter,
  List<(int, int, _Page)> parts,
  List<String> refs,
) {
  final lines = [for (final (_, _, page) in parts) ...page.lines];
  if (lines.isEmpty && (chapter.translatedHtml?.trim().isNotEmpty ?? false)) {
    return ConvertedChapter(
      chapter.id,
      [
        for (final line in sourceLinesOf(chapter.translatedHtml!))
          ConvertedLine(
            line.text,
            gapBefore: line.gapBefore,
            translation: line.text,
          ),
      ],
      refs,
      null,
    );
  }
  final missing = parts.where((p) => p.$3.missing).length;
  return ConvertedChapter(
    chapter.id,
    lines,
    refs,
    // How long a missing part is isn't known, only that there is more.
    missing == 0 && parts.isNotEmpty
        ? lines.length
        : lines.isEmpty
        ? null
        : lines.length + missing,
  );
}

class _Page {
  const _Page(this.lines, {this.missing = false});

  final List<ConvertedLine> lines;

  /// Whether the page's original is not on this device.
  final bool missing;
}

List<String?> _decode(String json) {
  try {
    final pages = jsonDecode(json);
    return pages is List
        ? [for (final page in pages) page is String ? page : null]
        : const [];
  } on FormatException {
    return const [];
  }
}

List<_Page> _pagesOf(StoredBatch batch, Map<int, List<String>> refs) {
  final htmls = batch.originalText.split(_pageSeparator);
  final sources = _decode(batch.sourceMarkdown);
  final translations = _decode(batch.translatedMarkdown);
  final hasMarkdown = batch.isTranslated && sources.isNotEmpty;
  // Translated before the text was kept as Markdown.
  final oldPages = batch.isTranslated && !hasMarkdown
      ? _oldPages(batch.translatedText, batch.chapters.length)
      : const <String>[];
  final count = hasMarkdown ? sources.length : htmls.length;
  final pages = <_Page>[];
  // The lines the batch's aliases (`b12.3`) count, in order.
  final numbered = <ConvertedLine>[];
  for (var k = 0; k < count; k++) {
    var html = k < htmls.length ? htmls[k] : '';
    if (batch.chapters.isNotEmpty) {
      final at = batch.chapters[k.clamp(0, batch.chapters.length - 1)];
      html = EpubParser.placeImages(html, refs[at.chapterId] ?? []);
    }
    final raw = sourceLinesOf(html);
    if (hasMarkdown) {
      final translated = k < translations.length ? translations[k] : '';
      // A page kept as the original, such as one that is a picture.
      final kept = k < translations.length && translated == null;
      final stored = linesOfMarkdown(sources[k] ?? '');
      final (lines, starts) = _alignSource(raw, stored);
      if (kept) {
        for (final line in lines) {
          if (!line.joined) line.translation = line.source;
        }
        pages.add(_Page(lines));
        continue;
      }
      final text = linesOfMarkdown(translated ?? '');
      for (final (i, line) in text.indexed) {
        final words = HtmlDebris.stripLine(line.text);
        if (i < starts.length) {
          starts[i].translation = words;
        } else if (starts.isNotEmpty) {
          starts.last.translation = '${starts.last.translation}\n$words';
        } else {
          final only = ConvertedLine(words, translation: words);
          lines.add(only);
          starts.add(only);
        }
      }
      numbered.addAll(starts);
      // The aliases of lines the translation had more of than the source.
      for (var i = starts.length; i < text.length; i++) {
        numbered.add(starts.last);
      }
      pages.add(_Page(lines));
      continue;
    }

    final joins = ParagraphJoins.read(html);
    final lines = [
      for (final (i, line) in raw.indexed)
        ConvertedLine(
          line.text,
          gapBefore: line.gapBefore,
          joined: i > 0 && joins.contains(i - 1),
        ),
    ];
    if (k < oldPages.length) _pairOld(lines, oldPages[k]);
    pages.add(
      _Page(
        lines,
        missing: lines.isEmpty && html.trim().isEmpty && !batch.isTranslated,
      ),
    );
    numbered.addAll(lines.where((l) => !l.joined));
  }
  if (batch.isTranslated) _placeNotes(batch, numbered, pages);
  return pages;
}

List<String> _oldPages(String html, int pages) {
  if (pages <= 1) return [html];
  final marked = html.split(_pageSeparator);
  if (marked.length >= pages) return marked;
  final spaced = html.split('\n\n\n');
  return spaced.length >= pages ? spaced : [html];
}

/// Gives the lines of a translation from before Markdown to [lines]: one
/// to one where there are as many, else spread evenly over them, so all of
/// it stays readable, with a note to translate the chapter again.
void _pairOld(List<ConvertedLine> lines, String html) {
  final text = sourceLinesOf(html);
  final rows = [
    for (final line in lines)
      if (!line.joined) line,
  ];
  if (text.isEmpty) return;
  if (rows.isEmpty) {
    lines.addAll([
      for (final line in text)
        ConvertedLine(
          line.text,
          gapBefore: line.gapBefore,
          translation: line.text,
        ),
    ]);
    return;
  }
  for (final (i, line) in text.indexed) {
    final row = rows[i * rows.length ~/ text.length];
    row.translation = row.translation.isEmpty
        ? line.text
        : '${row.translation}\n${line.text}';
  }
  if (text.length != rows.length) {
    rows.first.notes.add(
      const TranslationIssue(
        code: 'old_translation',
        severity: IssueSeverity.warning,
        origin: IssueOrigin.note,
        message:
            'An older version translated this chapter, and its paragraphs '
            "can't be matched to the original's. Translate the chapter "
            'again to edit it paragraph by paragraph.',
      ),
    );
  }
}

/// Text to compare lines by: the stored Markdown had no readings and no
/// marks for emphasis dots.
String _bare(String text) => HtmlDebris.stripLine(
  Furigana.strip(text),
).replaceAll(RegExp(r'[\s　*]'), '');

/// The rows of a translated page, and the first row of each of its
/// [stored] lines. The page's own lines [raw] have the readings, and show
/// which stored lines are several joined. A stored line not found among
/// them (the HTML was cut in the middle of a tag) is kept as it is.
(List<ConvertedLine>, List<ConvertedLine>) _alignSource(
  List<SourceLine> raw,
  List<SourceLine> stored,
) {
  final bare = [for (final line in raw) _bare(line.text)];
  // The number of raw lines from [at] that together read [want], or 0.
  int span(int at, String want) {
    var have = '';
    for (var i = at; i < raw.length; i++) {
      have += bare[i];
      if (have == want) return i - at + 1;
      if (!want.startsWith(have)) return 0;
    }
    return 0;
  }

  final lines = <ConvertedLine>[];
  final starts = <ConvertedLine>[];
  var next = 0;
  for (final line in stored) {
    final want = _bare(line.text);
    var at = next;
    var length = 0;
    while (length == 0 && at < raw.length && at <= next + 8) {
      length = span(at, want);
      if (length == 0) at++;
    }
    if (length == 0) {
      final text = line.text.replaceFirst(RegExp(r'^\s*(?:n|p|an)>'), '');
      final row = ConvertedLine(
        HtmlDebris.stripLine(text),
        gapBefore: line.gapBefore,
      );
      lines.add(row);
      starts.add(row);
      continue;
    }
    for (var i = 0; i < length; i++) {
      final row = ConvertedLine(
        raw[at + i].text,
        gapBefore: i == 0
            ? line.gapBefore || raw[at].gapBefore
            : raw[at + i].gapBefore,
        joined: i > 0,
      );
      lines.add(row);
      if (i == 0) starts.add(row);
    }
    next = at + length;
  }
  return (lines, starts);
}

/// Codes of checks about whole batches and lines that count, which the
/// rows have made impossible.
const _goneChecks = {
  'paragraph_count',
  'paragraph_alignment',
  'missing_page',
  'extra_text',
};

void _placeNotes(
  StoredBatch batch,
  List<ConvertedLine> numbered,
  List<_Page> pages,
) {
  if (numbered.isEmpty) return;
  for (final issue in TranslationIssue.decodeList(batch.issues)) {
    if (_goneChecks.contains(issue.code)) continue;
    final alias = issue.alias;
    final match = alias == null
        ? null
        : RegExp(r'^b\d+\.(\d+)$').firstMatch(alias);
    final number = match == null ? 1 : int.parse(match.group(1)!);
    if (number < 1 || number > numbered.length) continue;
    final row = numbered[number - 1];
    if (issue.code == 'paragraph_missing') {
      // The original stood in for a translation that never came.
      row.translation = '';
      row.notes.add(
        const TranslationIssue(
          code: 'paragraph_missing',
          severity: IssueSeverity.error,
          message: 'No translation came back for this paragraph.',
        ),
      );
      continue;
    }
    row.notes.add(issue);
  }
}
