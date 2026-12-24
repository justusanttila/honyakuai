import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/chapters_table.dart';
import '../tables/paragraphs_table.dart';

part 'bookmarks_dao.g.dart';

/// A bookmark with the place of its line in the book as it is now.
class PlacedBookmark {
  const PlacedBookmark({
    required this.id,
    required this.chapterIndex,
    required this.position,
    required this.createdAt,
    int? paragraph,
    this.source = '',
    this.translation = '',
  }) : paragraph = paragraph ?? position;

  final int id;
  final int chapterIndex;

  /// The line's place in its chapter, from 0. It may be joined to a
  /// paragraph that starts before it.
  final int position;
  final DateTime createdAt;

  /// The place of the paragraph's first line, with that line and the
  /// paragraph's translation.
  final int paragraph;
  final String source;
  final String translation;
}

/// The places marked in books.
@DriftAccessor(tables: [Bookmarks, Paragraphs, Chapters])
class BookmarksDao extends DatabaseAccessor<AppDatabase>
    with _$BookmarksDaoMixin {
  BookmarksDao(super.db);

  /// The bookmarks of [bookId], in the order of the book.
  Stream<List<PlacedBookmark>> watchBookmarks(String bookId) =>
      customSelect(
        'SELECT b.id, b.created_at, c.chapter_index, p.position, '
        'h.position AS paragraph, h.source, h.translation '
        'FROM bookmarks b JOIN paragraphs p ON p.id = b.paragraph_id '
        'JOIN chapters c ON c.id = p.chapter_id '
        'JOIN paragraphs h ON h.id = COALESCE((SELECT q.id FROM paragraphs q '
        'WHERE q.chapter_id = p.chapter_id AND q.joined = 0 '
        'AND q.position <= p.position ORDER BY q.position DESC LIMIT 1), p.id) '
        'WHERE c.book_id = ? ORDER BY c.chapter_index, p.position',
        variables: [Variable.withString(bookId)],
        readsFrom: {bookmarks, paragraphs, chapters},
      ).watch().map(
        (rows) => [
          for (final row in rows)
            PlacedBookmark(
              id: row.read<int>('id'),
              chapterIndex: row.read<int>('chapter_index'),
              position: row.read<int>('position'),
              createdAt: row.read<DateTime>('created_at'),
              paragraph: row.read<int>('paragraph'),
              source: row.read<String>('source'),
              translation: row.read<String>('translation'),
            ),
        ],
      );

  /// Marks the line at [position] of a chapter; marking it twice does
  /// nothing.
  Future<void> addBookmark(String bookId, int chapterIndex, int position) =>
      transaction(() async {
        final line = await customSelect(
          'SELECT p.id FROM paragraphs p JOIN chapters c '
          'ON c.id = p.chapter_id WHERE c.book_id = ? '
          'AND c.chapter_index = ? AND p.position = ? '
          'AND NOT EXISTS (SELECT 1 FROM bookmarks b '
          'WHERE b.paragraph_id = p.id) LIMIT 1',
          variables: [
            Variable.withString(bookId),
            Variable.withInt(chapterIndex),
            Variable.withInt(position),
          ],
        ).getSingleOrNull();
        if (line == null) return;
        await into(bookmarks).insert(
          BookmarksCompanion.insert(
            paragraphId: line.read<int>('id'),
            createdAt: DateTime.now(),
          ),
        );
      });

  Future<void> removeBookmarks(Iterable<int> ids) =>
      (delete(bookmarks)..where((b) => b.id.isIn(ids.toList()))).go();
}
