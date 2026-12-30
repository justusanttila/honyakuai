import 'package:path/path.dart' as p;

import '../../../core/database/daos/paragraphs_dao.dart' show ChapterListing;
import '../../../core/text/furigana.dart';
import '../../../core/utils/escaped_path.dart';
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

/// A chapter as the book lists it: what of it there is to read is known
/// without its text.
typedef ReaderListing = ({
  int id,
  int chapterIndex,

  /// The title to show, which may be empty.
  String title,
  String? suggestedTitle,
  String? sourceUrl,

  /// Whether it has anything to read, and otherwise whether something is
  /// missing: a cover or an empty page is nothing to miss.
  bool readable,
  bool missing,

  /// Whether its lines are not here yet, in a book that is downloading.
  bool downloading,

  /// How many of its paragraphs are flagged while reading.
  int flags,
});

/// [chapter] as the reader lists it. An [original] book is read as is: under
/// its own titles, or for a chapter without one its first heading (a book
/// file's chapters get theirs when translated).
ReaderListing readerListing(
  ChapterListing chapter, {
  required bool original,
  bool downloading = false,
}) {
  final translated = original ? '' : chapter.translatedTitle.trim();
  final heading = original
      ? _heading.firstMatch(Furigana.strip(chapter.heading ?? '').trim())
      : null;
  final own = chapter.title.trim();
  return (
    id: chapter.id,
    chapterIndex: chapter.chapterIndex,
    title: translated.isNotEmpty
        ? translated
        : own.isEmpty && heading != null
        ? StyledText.parse(heading.group(2)!.trim()).plain.trim()
        : own,
    suggestedTitle: original ? null : chapter.suggestedTitle,
    sourceUrl: chapter.sourceUrl,
    // A picture counts only in a chapter that is nothing but pictures.
    readable: original
        ? chapter.hasText || chapter.hasPicture
        : chapter.hasText
        ? chapter.hasTranslation
        : chapter.hasDonePicture,
    missing: chapter.hasText,
    downloading: downloading && chapter.lacksLines,
    flags: original ? 0 : chapter.flags,
  );
}

/// Builds the book the reader shows from the [listings] of its chapters, in
/// order.
///
/// Chapters in a row with nothing translated share one page that says so
/// ([ReaderChapter.missing]), which is all there is of a book without any
/// translation. An [original] book is read as is, so nothing in it is missing.
/// A chapter still downloading has a page to itself, so opening it from
/// Contents opens that one.
ReaderBook buildReaderBook({
  required String title,
  required Iterable<ReaderListing> listings,
  bool original = false,
}) {
  final result = <ReaderChapter>[];
  int? lastIndex;
  var missing = <MissingChapter>[];
  void addMissing() {
    if (missing.isNotEmpty) result.add(ReaderChapter.missing(missing));
    missing = [];
  }

  for (final chapter in listings) {
    lastIndex = chapter.chapterIndex;
    if (chapter.downloading) {
      addMissing();
      result.add(
        ReaderChapter.missing([
          MissingChapter(
            id: chapter.id,
            chapterIndex: chapter.chapterIndex,
            title: chapter.title,
            downloading: true,
          ),
        ]),
      );
      continue;
    }
    if (!chapter.readable) {
      if (!original && chapter.missing) {
        missing.add(
          MissingChapter(
            id: chapter.id,
            chapterIndex: chapter.chapterIndex,
            title: chapter.title,
          ),
        );
      }
      continue;
    }
    addMissing();
    result.add(
      ReaderChapter.unread(
        key: 'c${chapter.id}',
        title: chapter.title,
        sourceUrl: chapter.sourceUrl,
        number: chapter.chapterIndex + 1,
        suggestedTitle: chapter.suggestedTitle,
        flags: chapter.flags,
      ),
    );
  }
  addMissing();
  return ReaderBook(
    title: title,
    chapters: result,
    original: original,
    lastIndex: lastIndex,
  );
}

/// [chapter] with its text as the reader shows it.
///
/// A paragraph without a translation shows its original. A book read as is
/// comes with the original text in place of a translation (see
/// `originalText`).
ReaderChapter buildReaderChapter(ReaderSourceChapter chapter) {
  final blocks = _chapterBlocks(chapter);
  final title = chapter.displayTitle;
  return ReaderChapter(
    key: 'c${chapter.id}',
    title: title,
    blocks: [
      if (title.isNotEmpty && blocks.isNotEmpty)
        ReaderTextBlock(
          StyledText.plain(title),
          kind: TextBlockKind.chapterTitle,
        ),
      ...blocks,
    ],
    sourceUrl: chapter.sourceUrl,
    number: chapter.number,
    suggestedTitle: chapter.suggestedTitle,
  );
}

/// The texts of [paragraph] as the reader's pages have them, without
/// Markdown and pictures: what a search looks in.
Iterable<String> readerTexts(ChapterParagraph paragraph) => [
  for (final line in (paragraph.translation ?? paragraph.source).split('\n'))
    if (line.trim().isNotEmpty)
      for (final block in _lineBlocks(
        line,
        const ReaderSourceChapter(
          id: 0,
          title: '',
          translatedTitle: '',
          sourceHref: '',
        ),
        ParagraphRef(paragraph.chapterIndex, paragraph.number),
        flagged: false,
        untranslated: false,
        fullPage: false,
      ))
        if (block is ReaderTextBlock) block.text.plain,
];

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
  final decoded = unescapedPath(value.split('#').first);
  final joined = p.posix.normalize(
    base.isEmpty || base == '.' ? decoded : p.posix.join(base, decoded),
  );
  // A path climbing above the package folder: keep its last parts, which
  // the loader matches against the archive's files.
  final cleaned = joined.replaceAll(RegExp(r'^(\.\./)+'), '');
  return ReaderImageRef.archive(cleaned);
}
