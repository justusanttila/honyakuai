import '../../../core/database/daos/bookmarks_dao.dart';
import 'reader_document.dart';

/// A bookmark where the reader shows it.
class ReaderBookmark {
  const ReaderBookmark({
    required this.id,
    required this.chapter,
    required this.number,
    required this.block,
    required this.excerpt,
  });

  final int id;

  /// Its chapter's place among the reader's chapters.
  final int chapter;

  /// Its chapter's number in the book, from 1.
  final int number;

  /// The first block of its paragraph, or null while the chapter has no
  /// translation and shows as missing.
  final int? block;

  /// The paragraph's first words.
  final String excerpt;
}

/// The [bookmarks] of a book where they are in [book] now. One whose line
/// has been joined to the paragraph above is at that paragraph.
List<ReaderBookmark> placeBookmarks(
  ReaderBook book,
  List<PlacedBookmark> bookmarks,
) {
  final result = <ReaderBookmark>[];
  for (final bookmark in bookmarks) {
    final index = book.chapters.indexWhere(
      (c) =>
          c.number == bookmark.chapterIndex + 1 ||
          c.missing.any((m) => m.chapterIndex == bookmark.chapterIndex),
    );
    if (index < 0) continue;
    int? at;
    var excerpt = '';
    ParagraphRef? found;
    for (final (i, block) in book.chapters[index].blocks.indexed) {
      if (block is! ReaderTextBlock) continue;
      final ref = block.ref;
      if (ref == null || ref == found) continue;
      if (at != null && ref.number > bookmark.position + 1) break;
      found = ref;
      at = i;
      excerpt = block.text.plain.trim();
    }
    result.add(
      ReaderBookmark(
        id: bookmark.id,
        chapter: index,
        number: bookmark.chapterIndex + 1,
        block: at,
        excerpt: excerpt,
      ),
    );
  }
  return result;
}
