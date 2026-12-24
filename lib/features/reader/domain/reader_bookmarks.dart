import '../../../core/database/daos/bookmarks_dao.dart';
import '../../../core/text/furigana.dart';
import '../../paragraphs/domain/chapter_text.dart';
import 'reader_book_builder.dart';
import 'reader_document.dart';

/// A bookmark where the reader shows it.
class ReaderBookmark {
  const ReaderBookmark({
    required this.id,
    required this.chapter,
    required this.number,
    required this.paragraph,
    required this.isMissing,
    required this.excerpt,
  });

  final int id;

  /// Its chapter's place among the reader's chapters.
  final int chapter;

  /// Its chapter's number in the book, from 1.
  final int number;

  /// The number of its paragraph in the chapter.
  final int paragraph;

  /// Whether its chapter has no translation and shows as missing.
  final bool isMissing;

  /// The paragraph's first words.
  final String excerpt;
}

/// The [bookmarks] of a book where they are in [book] now. One whose line
/// has been joined to the paragraph above is at that paragraph.
List<ReaderBookmark> placeBookmarks(
  ReaderBook book,
  List<PlacedBookmark> bookmarks,
) {
  final places = {
    for (final (i, chapter) in book.chapters.indexed)
      if (chapter.isMissing)
        for (final missing in chapter.missing) missing.number: i
      else
        ?chapter.number: i,
  };
  return [
    for (final bookmark in bookmarks)
      if (places[bookmark.chapterIndex + 1] case final chapter?)
        ReaderBookmark(
          id: bookmark.id,
          chapter: chapter,
          number: bookmark.chapterIndex + 1,
          paragraph: bookmark.paragraph + 1,
          isMissing: book.chapters[chapter].isMissing,
          excerpt: _firstWords(bookmark, original: book.original),
        ),
  ];
}

String _firstWords(PlacedBookmark bookmark, {required bool original}) {
  final translated = !original && bookmark.translation.isNotEmpty;
  return readerTexts(
        ChapterParagraph(
          chapterIndex: bookmark.chapterIndex,
          rows: [
            SourceRow(
              id: 0,
              position: bookmark.paragraph,
              source: bookmark.source,
            ),
          ],
          translation: translated
              ? bookmark.translation
              : Furigana.strip(bookmark.source),
        ),
      ).firstOrNull?.trim() ??
      '';
}
