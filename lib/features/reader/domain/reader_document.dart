/// The open book as the reader shows it: chapters of headings, paragraphs
/// and pictures, built from the translated paragraphs.
library;

import '../../paragraphs/domain/chapter_text.dart';

/// A stretch of text with one look.
class InlineRun {
  const InlineRun(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.emphasis = false,
    this.superscript = false,
  });

  final String text;
  final bool bold;
  final bool italic;

  /// Japanese emphasis dots (`==text==` in the Markdown).
  final bool emphasis;
  final bool superscript;

  InlineRun withText(String value) => InlineRun(
    value,
    bold: bold,
    italic: italic,
    emphasis: emphasis,
    superscript: superscript,
  );

  @override
  bool operator ==(Object other) =>
      other is InlineRun &&
      other.text == text &&
      other.bold == bold &&
      other.italic == italic &&
      other.emphasis == emphasis &&
      other.superscript == superscript;

  @override
  int get hashCode => Object.hash(text, bold, italic, emphasis, superscript);

  @override
  String toString() => 'InlineRun($text)';
}

/// Text made of [InlineRun]s, addressed by offsets into [plain].
class StyledText {
  StyledText(List<InlineRun> runs)
    : runs = List.unmodifiable(runs.where((r) => r.text.isNotEmpty)),
      plain = runs.map((r) => r.text).join();

  StyledText.plain(String text) : this([InlineRun(text)]);

  final List<InlineRun> runs;
  final String plain;

  int get length => plain.length;

  /// The runs covering [start]..[end] of [plain].
  StyledText slice(int start, int end) {
    if (start <= 0 && end >= length) return this;
    final result = <InlineRun>[];
    var offset = 0;
    for (final run in runs) {
      final runEnd = offset + run.text.length;
      final from = start > offset ? start : offset;
      final to = end < runEnd ? end : runEnd;
      if (from < to) {
        result.add(
          run.withText(run.text.substring(from - offset, to - offset)),
        );
      }
      offset = runEnd;
      if (offset >= end) break;
    }
    return StyledText(result);
  }

  /// Parses one line of the translation Markdown: `**bold**`, `*italic*`,
  /// `==emphasis==`, `^superscript^` and `[text](link)` (shown as text).
  /// Unpaired markers are kept as they are.
  static StyledText parse(String line) {
    final runs = <InlineRun>[];
    var bold = false, italic = false, emphasis = false, superscript = false;
    final buffer = StringBuffer();

    void flush() {
      if (buffer.isEmpty) return;
      runs.add(
        InlineRun(
          buffer.toString(),
          bold: bold,
          italic: italic,
          emphasis: emphasis,
          superscript: superscript,
        ),
      );
      buffer.clear();
    }

    // Links become their text.
    final text = line.replaceAllMapped(
      RegExp(r'\[([^\]]*)\]\([^)]*\)'),
      (m) => m.group(1)!,
    );

    bool closes(String marker, int from) => text.indexOf(marker, from) >= 0;

    var i = 0;
    while (i < text.length) {
      if (text.startsWith('**', i) && (bold || closes('**', i + 2))) {
        flush();
        bold = !bold;
        i += 2;
      } else if (text.startsWith('==', i) &&
          (emphasis || closes('==', i + 2))) {
        flush();
        emphasis = !emphasis;
        i += 2;
      } else if (text[i] == '*' &&
          (italic || _opensItalic(text, i)) &&
          (italic || closes('*', i + 1))) {
        flush();
        italic = !italic;
        i += 1;
      } else if (text[i] == '^' && (superscript || closes('^', i + 1))) {
        flush();
        superscript = !superscript;
        i += 1;
      } else {
        buffer.write(text[i]);
        i += 1;
      }
    }
    flush();
    return StyledText(runs);
  }

  /// A `*` opens italics only when text follows it directly, so a lone
  /// asterisk such as `* * *` stays as written.
  static bool _opensItalic(String text, int i) =>
      i + 1 < text.length &&
      text[i + 1].trim().isNotEmpty &&
      text[i + 1] != '*';
}

/// Which paragraph of which chapter a piece of text came from, so it can be
/// flagged or opened in Review & edit.
class ParagraphRef {
  const ParagraphRef(this.chapterIndex, this.number);

  final int chapterIndex;
  final int number;

  String get alias => ChapterText.aliasFor(chapterIndex, number);

  @override
  bool operator ==(Object other) =>
      other is ParagraphRef &&
      other.chapterIndex == chapterIndex &&
      other.number == number;

  @override
  int get hashCode => Object.hash(chapterIndex, number);

  @override
  String toString() => alias;
}

/// Where a picture comes from.
class ReaderImageRef {
  const ReaderImageRef.archive(String this.archivePath) : url = null;
  const ReaderImageRef.url(String this.url) : archivePath = null;

  /// Path of the file inside the source EPUB, relative to its package
  /// folder (the way the EPUB's own files name each other).
  final String? archivePath;

  /// A picture on the web, such as a Syosetu illustration.
  final String? url;

  String get key => archivePath ?? url!;

  @override
  bool operator ==(Object other) => other is ReaderImageRef && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'ReaderImageRef($key)';
}

sealed class ReaderBlock {
  const ReaderBlock();
}

enum TextBlockKind { paragraph, heading, chapterTitle, notice, centered }

class ReaderTextBlock extends ReaderBlock {
  const ReaderTextBlock(
    this.text, {
    this.kind = TextBlockKind.paragraph,
    this.headingLevel = 0,
    this.ref,
    this.flagged = false,
    this.untranslated = false,
  });

  final StyledText text;
  final TextBlockKind kind;
  final int headingLevel;
  final ParagraphRef? ref;

  /// Marked while reading as needing another look.
  final bool flagged;

  /// The original, shown in gray because there is no translation of it.
  final bool untranslated;
}

/// A break between scenes that the source marks only with blank lines. It
/// shows as a wider gap before what follows, and as nothing at the top of
/// a page.
class ReaderSceneGap extends ReaderBlock {
  const ReaderSceneGap();
}

class ReaderImageBlock extends ReaderBlock {
  const ReaderImageBlock(this.image, {this.fullPage = false});

  final ReaderImageRef image;

  /// A page of the source that held only the picture: it gets a page of
  /// its own.
  final bool fullPage;
}

/// A chapter with nothing translated, or still [downloading] from the
/// account's other devices, which has no pages of its own.
class MissingChapter {
  const MissingChapter({
    required this.id,
    required this.chapterIndex,
    required this.title,
    this.downloading = false,
  }) : awaited = false;

  /// The chapter at [chapterIndex], after the last one here, which is to come
  /// from the novel's site.
  const MissingChapter.awaited({required this.chapterIndex})
    : id = 0,
      title = '',
      downloading = false,
      awaited = true;

  final int id;
  final int chapterIndex;
  final String title;
  final bool downloading;

  /// Whether it isn't in the book yet.
  final bool awaited;

  int get number => chapterIndex + 1;

  /// One that isn't in the book has its place in the key, so that the page
  /// for the chapter after it isn't taken for the same.
  String get key => awaited ? 'after${chapterIndex - 1}' : 'c$id';
}

/// A chapter of the open book. The book lists every chapter without its text
/// ([ReaderChapter.unread]); the text of those around the reader is read as
/// they get there ([ReaderChapter.new]).
class ReaderChapter {
  ReaderChapter({
    required this.key,
    required this.title,
    required List<ReaderBlock> blocks,
    this.sourceUrl,
    this.number,
    this.suggestedTitle,
  }) : blocks = List.unmodifiable(blocks),
       flags = 0,
       missing = const [];

  /// A chapter there is something of to read, before its text is loaded.
  const ReaderChapter.unread({
    required this.key,
    required this.title,
    this.sourceUrl,
    this.number,
    this.suggestedTitle,
    this.flags = 0,
  }) : blocks = const [],
       missing = const [];

  /// The page in the place of [missing] chapters. It goes by the first
  /// one's key, so a reader waiting on it is in that chapter once it is
  /// translated.
  ReaderChapter.missing(List<MissingChapter> missing)
    : missing = List.unmodifiable(missing),
      key = missing.first.key,
      title = '',
      blocks = const [],
      flags = 0,
      sourceUrl = null,
      suggestedTitle = null,
      number = missing.first.number;

  /// Stable name for saving the reading position (`c<chapter id>`).
  final String key;
  final String title;

  /// A better title the model suggests, for Contents to offer.
  final String? suggestedTitle;

  /// The text; empty in the book's list.
  final List<ReaderBlock> blocks;

  /// How many paragraphs are flagged while reading, in the book's list.
  final int flags;

  /// The chapter's page on a web novel site, for opening the original.
  final String? sourceUrl;

  /// The chapter's number in the book, or null when not known.
  final int? number;

  /// The untranslated chapters this page stands for; empty for a chapter
  /// there is something of to read.
  final List<MissingChapter> missing;
  bool get isMissing => missing.isNotEmpty;

  /// Whether the page stands for a chapter still on its way here.
  bool get isDownloading => isMissing && missing.first.downloading;

  /// Whether the page stands for a chapter to be loaded from its site.
  bool get isAwaited => isMissing && missing.first.awaited;

  /// The first block of paragraph [number], or of the nearest one before it
  /// when it isn't here; null in a chapter with no text.
  int? blockOf(int number) {
    int? at;
    ParagraphRef? found;
    for (final (i, block) in blocks.indexed) {
      if (block is! ReaderTextBlock) continue;
      final ref = block.ref;
      if (ref == null || ref == found) continue;
      if (at != null && ref.number > number) break;
      found = ref;
      at = i;
    }
    return at;
  }
}

class ReaderBook {
  ReaderBook({
    required this.title,
    required List<ReaderChapter> chapters,
    this.original = false,
    this.lastIndex,
  }) : chapters = List.unmodifiable(chapters);

  final String title;

  /// Every chapter in order, without its text.
  final List<ReaderChapter> chapters;

  /// The book is read as is: its pages show the original text, which has
  /// no translation to review, flag or discuss.
  final bool original;

  /// The place in the book of its last chapter, from 0, also when there is
  /// nothing in it to read.
  final int? lastIndex;

  bool get isEmpty => chapters.isEmpty;

  /// Whether no chapter has anything to read yet.
  late final bool nothingToRead = chapters.every((c) => c.isMissing);

  /// The book with a page at its end for the chapter at [chapterIndex],
  /// which is to be loaded; the book as it is once it has that chapter.
  ReaderBook awaiting(int chapterIndex) {
    if (isEmpty) return this;
    final last = chapters.last;
    final lastNumber = last.isMissing ? last.missing.last.number : last.number;
    if (lastNumber == null || lastNumber > chapterIndex) return this;
    return ReaderBook(
      title: title,
      original: original,
      lastIndex: lastIndex,
      chapters: [
        ...chapters,
        ReaderChapter.missing([
          MissingChapter.awaited(chapterIndex: chapterIndex),
        ]),
      ],
    );
  }

  /// The chapter named [key], or the page that stands in for it.
  int indexOfKey(String key) => chapters.indexWhere(
    (c) => c.key == key || c.missing.any((m) => m.key == key),
  );

  /// Whether the chapters up to the one at [last] are those of [other], so
  /// that a page among them lies at the same place in both. How many
  /// chapters a page of missing ones stands for makes no difference.
  bool startsLike(ReaderBook other, int last) {
    if (original != other.original) return false;
    for (var i = 0; i <= last; i++) {
      final its = chapters.elementAtOrNull(i);
      final theirs = other.chapters.elementAtOrNull(i);
      if (its?.key != theirs?.key || its?.isMissing != theirs?.isMissing) {
        return false;
      }
    }
    return true;
  }
}

/// The database id of the chapter a [ReaderChapter.key] names, or null.
int? chapterIdOfKey(String key) =>
    key.startsWith('c') ? int.tryParse(key.substring(1)) : null;
