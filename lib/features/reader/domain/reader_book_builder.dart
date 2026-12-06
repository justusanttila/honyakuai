import 'package:path/path.dart' as p;

import '../../review/domain/batch_document.dart';
import '../../review/domain/translation_issue.dart';
import '../../translation/domain/services/markdown_converter.dart';
import '../../translation/domain/services/translation_engine.dart';
import 'reader_document.dart';

/// A source chapter as the reader needs it.
class ReaderSourceChapter {
  const ReaderSourceChapter({
    required this.id,
    required this.title,
    required this.translatedTitle,
    required this.sourceHref,
    this.imageRefs = const [],
    this.sourceUrl,
    this.number,
  });

  /// The chapter's page on a web novel site.
  final String? sourceUrl;

  /// The chapter's number in the book, from 1.
  final int? number;

  final int id;
  final String title;
  final String translatedTitle;

  /// The chapter's file inside the EPUB, which its pictures are named
  /// relative to.
  final String sourceHref;

  /// Picture sources by their `{{IMG:N}}` number.
  final List<String> imageRefs;

  String get displayTitle =>
      translatedTitle.trim().isNotEmpty ? translatedTitle.trim() : title.trim();
}

/// A stored batch with the chapters its pages belong to, in page order.
class ReaderSourceBatch {
  const ReaderSourceBatch({
    required this.batchIndex,
    required this.originalPages,
    required this.document,
    required this.chapters,
    this.issues = const [],
    this.legacyPages,
  });

  final int batchIndex;

  /// The original XHTML of each page.
  final List<String> originalPages;
  final BatchDocument document;

  /// One per page when the batch holds several chapters, or the one
  /// chapter all its pages belong to.
  final List<ReaderSourceChapter> chapters;
  final List<TranslationIssue> issues;

  /// The translated XHTML of each page, for batches translated before the
  /// app kept Markdown. Null otherwise.
  final List<String>? legacyPages;

  bool get hasText => !document.isEmpty || legacyPages != null;

  ReaderSourceChapter? chapterForPage(int page) {
    if (chapters.isEmpty) return null;
    return chapters[page < chapters.length ? page : chapters.length - 1];
  }
}

final _imagePlaceholder = RegExp(r'\{\{IMG:(\d+)\}\}');
final _heading = RegExp(r'^(#{1,6})\s+(.*)$');
final _imgTag = RegExp(
  r'''<img\b[^>]*?\bsrc\s*=\s*["']([^"']+)["']''',
  caseSensitive: false,
);
final _svgImage = RegExp(
  r'''<image\b[^>]*?\b(?:xlink:)?href\s*=\s*["']([^"']+)["']''',
  caseSensitive: false,
);

/// Builds the book the reader shows from the stored batches, in order.
///
/// Chapters with nothing translated are left out and counted. An
/// [original] book (read as is) comes with batches whose documents hold the
/// original text in place of a translation (see `originalDocument`).
ReaderBook buildReaderBook({
  required String title,
  required List<ReaderSourceBatch> batches,
  bool original = false,
}) {
  final chapters = <ReaderChapter>[];
  var skipped = 0;

  // The chapter being filled.
  ReaderSourceChapter? current;
  var blocks = <ReaderBlock>[];
  var hasContent = false;

  void close() {
    final chapter = current;
    if (chapter == null) return;
    if (hasContent) {
      chapters.add(
        ReaderChapter(
          key: 'c${chapter.id}',
          title: chapter.displayTitle.isNotEmpty || !original
              ? chapter.displayTitle
              : _firstHeading(blocks),
          blocks: blocks,
          sourceUrl: chapter.sourceUrl,
          number: chapter.number,
        ),
      );
    } else {
      skipped++;
    }
    current = null;
    blocks = [];
    hasContent = false;
  }

  void enter(ReaderSourceChapter chapter) {
    if (current?.id == chapter.id) return;
    close();
    current = chapter;
    if (chapter.displayTitle.isNotEmpty) {
      blocks.add(
        ReaderTextBlock(
          StyledText.plain(chapter.displayTitle),
          kind: TextBlockKind.chapterTitle,
        ),
      );
    }
  }

  void add(ReaderBlock block) {
    blocks.add(block);
    hasContent = true;
  }

  // A break between scenes the source marks with blank lines only, before
  // translated line [next]. Left out at the start of a chapter and next
  // to a break the text writes itself (`◇◇◇`, `* * *`).
  void addSceneBreak(String next) {
    if (!hasContent || blocks.isEmpty) return;
    final last = blocks.last;
    if (last is ReaderTextBlock &&
        (last.kind == TextBlockKind.centered ||
            last.kind == TextBlockKind.chapterTitle)) {
      return;
    }
    if (isSceneBreak(StyledText.parse(next.trim()).plain)) return;
    blocks.add(
      ReaderTextBlock(
        StyledText.plain(sceneBreakText),
        kind: TextBlockKind.centered,
      ),
    );
  }

  for (final batch in batches) {
    final flagged = {
      for (final issue in batch.issues)
        if (issue.code == readerFlagCode && issue.alias != null) issue.alias!,
    };
    final pageCount =
        batch.legacyPages?.length ?? batch.document.sourcePages.length;
    if (!batch.hasText || pageCount == 0) {
      for (final chapter in batch.chapters) {
        enter(chapter);
      }
      continue;
    }

    final paragraphsByPage = <int, List<BatchParagraph>>{};
    if (batch.legacyPages == null) {
      for (final paragraph in batch.document.paragraphs) {
        paragraphsByPage.putIfAbsent(paragraph.page, () => []).add(paragraph);
      }
    }

    for (var page = 0; page < pageCount; page++) {
      final chapter = batch.chapterForPage(page);
      if (chapter != null) enter(chapter);
      ReaderImageRef? image(String src) => _resolveImage(chapter, src);

      final legacy = batch.legacyPages;
      if (legacy != null) {
        if (_isImageOnly(legacy[page])) {
          for (final src in _imagesInHtml(legacy[page], chapter)) {
            final ref = image(src);
            if (ref != null) add(ReaderImageBlock(ref, fullPage: true));
          }
          continue;
        }
        final markdown = MarkdownConverter.htmlToMarkdown(legacy[page]);
        for (final line in BatchDocument.contentLines(markdown)) {
          for (final block in _lineBlocks(line, chapter, null, false)) {
            add(block);
          }
        }
        continue;
      }

      if (batch.document.isPreserved(page)) {
        final original = page < batch.originalPages.length
            ? batch.originalPages[page]
            : '';
        for (final src in _imagesInHtml(original, chapter)) {
          final ref = image(src);
          if (ref != null) add(ReaderImageBlock(ref, fullPage: true));
        }
        continue;
      }

      for (final paragraph
          in paragraphsByPage[page] ?? const <BatchParagraph>[]) {
        final line = paragraph.translation;
        if (line == null || line.trim().isEmpty) continue;
        if (paragraph.gapBefore) addSceneBreak(line);
        final ref = ParagraphRef(batch.batchIndex, paragraph.number);
        for (final block in _lineBlocks(
          line,
          chapter,
          ref,
          flagged.contains(ref.alias),
        )) {
          add(block);
        }
      }
    }
  }
  close();

  return ReaderBook(
    title: title,
    chapters: chapters,
    untranslatedChapters: skipped,
    original: original,
  );
}

/// The text of the first heading in [blocks], for an original chapter
/// stored without a title (a book file's chapters get theirs when
/// translated).
String _firstHeading(List<ReaderBlock> blocks) {
  for (final block in blocks) {
    if (block is ReaderTextBlock && block.kind == TextBlockKind.heading) {
      return block.text.plain.trim();
    }
  }
  return '';
}

/// Splits one translated line into text and pictures.
List<ReaderBlock> _lineBlocks(
  String line,
  ReaderSourceChapter? chapter,
  ParagraphRef? ref,
  bool flagged,
) {
  final result = <ReaderBlock>[];
  var rest = line.trim();

  final heading = _heading.firstMatch(rest);
  var level = 0;
  if (heading != null) {
    level = heading.group(1)!.length;
    rest = heading.group(2)!.trim();
  }

  void addText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final styled = StyledText.parse(trimmed);
    if (styled.plain.trim().isEmpty) return;
    result.add(
      ReaderTextBlock(
        styled,
        kind: level > 0
            ? TextBlockKind.heading
            : isSceneBreak(styled.plain)
            ? TextBlockKind.centered
            : TextBlockKind.paragraph,
        headingLevel: level,
        ref: ref,
        flagged: flagged,
      ),
    );
  }

  var last = 0;
  for (final match in _imagePlaceholder.allMatches(rest)) {
    addText(rest.substring(last, match.start));
    final index = int.parse(match.group(1)!);
    final refs = chapter?.imageRefs ?? const <String>[];
    if (index < refs.length) {
      final image = _resolveImage(chapter, refs[index]);
      if (image != null) result.add(ReaderImageBlock(image));
    }
    last = match.end;
  }
  addText(rest.substring(last));
  return result;
}

/// What the reader shows for a break between scenes that the source marks
/// only with blank lines.
const sceneBreakText = '* * *';

/// Lines such as `* * *` or `◇◇◇` that separate scenes.
///
/// Silent lines of dialogue or thought (`"……"`, `「……」`, `……`, `...!?`)
/// have no letters either, but they are part of the text and keep the
/// paragraph's alignment.
bool isSceneBreak(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 24) return false;
  if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t)) return false;
  if (RegExp(
    '[\\p{Pi}\\p{Pf}\\p{Ps}\\p{Pe}"\'＂＇]',
    unicode: true,
  ).hasMatch(t)) {
    return false;
  }
  // Only dots, ellipses and ?! marks: a pause, not a break.
  if (RegExp(r'^[.．。・･…‥?？!！\s]+$').hasMatch(t)) return false;
  return true;
}

bool _isImageOnly(String html) => html
    .replaceAll(RegExp(r'<[^>]*>'), '')
    .replaceAll(_imagePlaceholder, '')
    .trim()
    .isEmpty;

/// Picture sources in a page of the original, in order: placeholders,
/// `<img>` tags and SVG `<image>` elements (common in Japanese EPUBs).
List<String> _imagesInHtml(String html, ReaderSourceChapter? chapter) {
  final found = <(int, String)>[];
  final refs = chapter?.imageRefs ?? const <String>[];
  for (final m in _imagePlaceholder.allMatches(html)) {
    final index = int.parse(m.group(1)!);
    if (index < refs.length) found.add((m.start, refs[index]));
  }
  for (final m in _imgTag.allMatches(html)) {
    found.add((m.start, m.group(1)!));
  }
  for (final m in _svgImage.allMatches(html)) {
    found.add((m.start, m.group(1)!));
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final f in found) f.$2];
}

ReaderImageRef? _resolveImage(ReaderSourceChapter? chapter, String src) {
  final value = src.trim();
  if (value.isEmpty) return null;
  final lower = value.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return ReaderImageRef.url(value);
  }
  if (value.startsWith('//')) return ReaderImageRef.url('https:$value');
  if (lower.startsWith('data:')) return ReaderImageRef.url(value);
  final base = chapter == null ? '' : p.posix.dirname(chapter.sourceHref);
  final decoded = Uri.decodeFull(value.split('#').first);
  final joined = p.posix.normalize(
    base.isEmpty || base == '.' ? decoded : p.posix.join(base, decoded),
  );
  // A path climbing above the package folder: keep its last parts, which
  // the loader matches against the archive's files.
  final cleaned = joined.replaceAll(RegExp(r'^(\.\./)+'), '');
  return ReaderImageRef.archive(cleaned);
}

/// Splits a stored batch text into its pages.
List<String> splitStoredPages(String text) =>
    PreparedBatch.splitBatchPages(text);
