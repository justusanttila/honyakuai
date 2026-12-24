import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';

/// The book the reader shows from [chapters], each with its text: listed as
/// the database would and then loaded.
ReaderBook loadedBook(
  List<ReaderSourceChapter> chapters, {
  bool original = false,
}) {
  final book = buildReaderBook(
    title: 'Book',
    original: original,
    listings: [
      for (final (i, c) in chapters.indexed)
        readerListing((
          id: c.id,
          chapterIndex: (c.number ?? i + 1) - 1,
          title: c.title,
          translatedTitle: c.translatedTitle,
          suggestedTitle: c.suggestedTitle,
          sourceUrl: c.sourceUrl,
          hasText: c.paragraphs.any((p) => !p.isPicture),
          hasTranslation: c.paragraphs.any(
            (p) => !p.isPicture && p.translation != null,
          ),
          hasPicture:
              c.imageRefs.isNotEmpty && c.paragraphs.any((p) => p.isPicture),
          hasDonePicture:
              c.imageRefs.isNotEmpty &&
              c.paragraphs.any((p) => p.isPicture && p.translation != null),
          heading: null,
          flags: c.flagged.length,
          lacksLines: c.paragraphs.isEmpty,
        ), original: original),
    ],
  );
  return ReaderBook(
    title: book.title,
    original: original,
    chapters: [
      for (final chapter in book.chapters)
        if (chapter.isMissing)
          chapter
        else
          buildReaderChapter(
            chapters.firstWhere((c) => 'c${c.id}' == chapter.key),
          ),
    ],
  );
}
