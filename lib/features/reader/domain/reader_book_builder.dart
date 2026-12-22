import 'package:path/path.dart' as p;

import '../../paragraphs/domain/chapter_text.dart';
import 'reader_document.dart';

/// A source chapter as the reader needs it.
class ReaderSourceChapter {
  const ReaderSourceChapter({
    required this.id,
    required this.title,
    required this.translatedTitle,
    required this.sourceHref,
    this.paragraphs = const [],
    this.flagged = const {},
    this.imageRefs = const [],
    this.sourceUrl,
    this.number,
    this.suggestedTitle,
  });

  /// The chapter's page on a web novel site.
  final String? sourceUrl;

  /// The chapter's number in the book, from 1.
  final int? number;

  /// A better title the model suggests.
  final String? suggestedTitle;

  /// The text, with what to show as each paragraph's translation.
  final List<ChapterParagraph> paragraphs;

  /// The aliases of the paragraphs flagged while reading.
  final Set<String> flagged;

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

final _imagePlaceholder = RegExp(r'\{\{IMG:(\d+)\}\}');
final _heading = RegExp(r'^(#{1,6})\s+(.*)$');

/// Builds the book the reader shows from its chapters, in order.
///
/// Chapters in a row with nothing translated share one page that says so
/// ([ReaderChapter.missing]); without any translation at all the book is
/// empty. In the others, a paragraph without a translation shows its
/// original. An
/// [original] book (read as is) comes with the original text in place of a
/// translation (see `originalText`).
ReaderBook buildReaderBook({
  required String title,
  required List<ReaderSourceChapter> chapters,
  bool original = false,
}) {
  final result = <ReaderChapter>[];
  var missing = <MissingChapter>[];
  void addMissing() {
    if (missing.isNotEmpty) result.add(ReaderChapter.missing(missing));
    missing = [];
  }

  for (final chapter in chapters) {
    final blocks = _chapterBlocks(chapter);
    if (blocks.isEmpty) {
      // A cover or an empty page is nothing to miss.
      if (!original && chapter.paragraphs.any((p) => !p.isPicture)) {
        missing.add(
          MissingChapter(
            id: chapter.id,
            chapterIndex: chapter.paragraphs.first.chapterIndex,
            title: chapter.displayTitle,
          ),
        );
      }
      continue;
    }
    addMissing();
    final displayTitle = chapter.displayTitle;
    result.add(
      ReaderChapter(
        key: 'c${chapter.id}',
        title: displayTitle.isNotEmpty || !original
            ? displayTitle
            : _firstHeading(blocks),
        blocks: [
          if (displayTitle.isNotEmpty)
            ReaderTextBlock(
              StyledText.plain(displayTitle),
              kind: TextBlockKind.chapterTitle,
            ),
          ...blocks,
        ],
        sourceUrl: chapter.sourceUrl,
        number: chapter.number,
        suggestedTitle: chapter.suggestedTitle,
      ),
    );
  }
  if (result.isEmpty) missing = [];
  addMissing();
  return ReaderBook(
    title: title,
    chapters: result.every((c) => c.isMissing) ? const [] : result,
    original: original,
  );
}

/// What of [chapter] there is to read; empty when nothing is translated.
List<ReaderBlock> _chapterBlocks(ReaderSourceChapter chapter) {
  if (!ChapterText.anyTranslated(chapter.paragraphs)) return const [];
  final blocks = <ReaderBlock>[];
  // A page of the book that is only a picture fills a page here too.
  final onlyPictures = chapter.paragraphs.every((p) => p.isPicture);

  // A break between scenes the source marks with blank lines only, before
  // translated line [next]. Left out at the start of a chapter and next
  // to a break the text writes itself (`◇◇◇`, `* * *`).
  void addSceneBreak(String next) {
    if (blocks.isEmpty) return;
    final last = blocks.last;
    if (last is ReaderSceneGap) return;
    if (last is ReaderTextBlock && last.kind == TextBlockKind.centered) return;
    if (isSceneBreak(StyledText.parse(next.trim()).plain)) return;
    blocks.add(const ReaderSceneGap());
  }

  for (final paragraph in chapter.paragraphs) {
    final lines = [
      for (final line in (paragraph.translation ?? paragraph.source).split(
        '\n',
      ))
        if (line.trim().isNotEmpty) line,
    ];
    if (lines.isEmpty) continue;
    if (paragraph.gapBefore) addSceneBreak(lines.first);
    final ref = ParagraphRef(paragraph.chapterIndex, paragraph.number);
    for (final line in lines) {
      blocks.addAll(
        _lineBlocks(
          line,
          chapter,
          ref,
          flagged: chapter.flagged.contains(ref.alias),
          untranslated: !paragraph.isTranslated,
          fullPage: onlyPictures,
        ),
      );
    }
  }
  return blocks;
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
  ReaderSourceChapter chapter,
  ParagraphRef ref, {
  required bool flagged,
  required bool untranslated,
  required bool fullPage,
}) {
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
        untranslated: untranslated,
      ),
    );
  }

  var last = 0;
  for (final match in _imagePlaceholder.allMatches(rest)) {
    addText(rest.substring(last, match.start));
    final index = int.parse(match.group(1)!);
    final refs = chapter.imageRefs;
    if (index < refs.length) {
      final image = _resolveImage(chapter, refs[index]);
      if (image != null) {
        result.add(ReaderImageBlock(image, fullPage: fullPage));
      }
    }
    last = match.end;
  }
  addText(rest.substring(last));
  return result;
}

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

ReaderImageRef? _resolveImage(ReaderSourceChapter chapter, String src) {
  final value = src.trim();
  if (value.isEmpty) return null;
  final lower = value.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return ReaderImageRef.url(value);
  }
  if (value.startsWith('//')) return ReaderImageRef.url('https:$value');
  if (lower.startsWith('data:')) return ReaderImageRef.url(value);
  final base = p.posix.dirname(chapter.sourceHref);
  final decoded = Uri.decodeFull(value.split('#').first);
  final joined = p.posix.normalize(
    base.isEmpty || base == '.' ? decoded : p.posix.join(base, decoded),
  );
  // A path climbing above the package folder: keep its last parts, which
  // the loader matches against the archive's files.
  final cleaned = joined.replaceAll(RegExp(r'^(\.\./)+'), '');
  return ReaderImageRef.archive(cleaned);
}
