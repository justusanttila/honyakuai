import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/chapters_table.dart';

part 'chapters_dao.g.dart';

@DriftAccessor(tables: [Chapters])
class ChaptersDao extends DatabaseAccessor<AppDatabase>
    with _$ChaptersDaoMixin {
  ChaptersDao(super.db);

  /// Insert new chapter
  Future<int> insertChapter(ChaptersCompanion chapter) async {
    return await into(chapters).insert(chapter);
  }

  /// Update existing chapter
  Future<void> updateChapter(ChaptersCompanion chapter) async {
    await update(chapters).replace(chapter);
  }

  /// Get chapter by ID
  Future<Chapter?> getChapter(int chapterId) async {
    return (select(
      chapters,
    )..where((c) => c.id.equals(chapterId))).getSingleOrNull();
  }

  /// Get all chapters for a book
  Future<List<Chapter>> getChaptersByBook(String bookId) async {
    return (select(chapters)
          ..where((c) => c.bookId.equals(bookId))
          ..orderBy([(c) => OrderingTerm.asc(c.chapterIndex)]))
        .get();
  }

  /// The chapters of the book up to and including [chapterIndex], the last
  /// one first.
  Future<List<Chapter>> chaptersUpTo(String bookId, int chapterIndex) =>
      (select(chapters)
            ..where(
              (c) =>
                  c.bookId.equals(bookId) &
                  c.chapterIndex.isSmallerOrEqualValue(chapterIndex),
            )
            ..orderBy([(c) => OrderingTerm.desc(c.chapterIndex)]))
          .get();

  /// Whether the book's title, synopsis, tags or any chapter title is
  /// translated.
  Stream<bool> watchHasTranslatedMetadata(String bookId) => customSelect(
    "SELECT EXISTS(SELECT 1 FROM books WHERE id = ?1 AND ("
    "COALESCE(translated_title, '') <> '' "
    "OR COALESCE(translated_synopsis, '') <> '' "
    "OR COALESCE(translated_tags, '') NOT IN ('', '[]'))) "
    "OR EXISTS(SELECT 1 FROM chapters WHERE book_id = ?1 "
    "AND translated_title <> '') AS has",
    variables: [Variable.withString(bookId)],
    readsFrom: {chapters, attachedDatabase.books},
  ).watchSingle().map((row) => row.read<bool>('has')).distinct();

  /// Get specific chapter by book and index
  Future<Chapter?> getChapterByBookAndIndex(
    String bookId,
    int chapterIndex,
  ) async {
    return (select(chapters)..where(
          (c) => c.bookId.equals(bookId) & c.chapterIndex.equals(chapterIndex),
        ))
        .getSingleOrNull();
  }

  /// Get specific chapter by book and title
  Future<Chapter?> getChapterByBookAndTitle(String bookId, String title) async {
    // Titles are not guaranteed to be unique within a book (e.g., multiple "Chapter" pages),
    // so fetch the first match in chapter order instead of expecting a single row.
    return (select(chapters)
          ..where((c) => c.bookId.equals(bookId) & c.title.equals(title))
          ..orderBy([(c) => OrderingTerm.asc(c.chapterIndex)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Delete chapter
  Future<void> deleteChapter(int chapterId) async {
    await (delete(chapters)..where((c) => c.id.equals(chapterId))).go();
  }

  /// Delete all chapters for a book
  Future<void> deleteChaptersByBook(String bookId) async {
    await (delete(chapters)..where((c) => c.bookId.equals(bookId))).go();
  }

  /// Sets the chapter's translated title. A title suggested for the one
  /// before goes with it.
  Future<void> updateTranslatedTitle(
    int chapterId,
    String translatedTitle,
  ) async {
    await (update(chapters)..where((c) => c.id.equals(chapterId))).write(
      ChaptersCompanion(
        translatedTitle: Value(translatedTitle),
        suggestedTitle: const Value(null),
      ),
    );
  }

  /// Keeps [title] as a suggestion for the chapter; null takes the one
  /// there is away.
  Future<void> suggestTitle(int chapterId, String? title) =>
      (update(chapters)..where((c) => c.id.equals(chapterId))).write(
        ChaptersCompanion(suggestedTitle: Value(title)),
      );

  /// Sets the chapter's English title by hand. An empty title clears it,
  /// so the original title shows again and translating the book's titles
  /// fills it in.
  Future<void> setTranslatedTitleByHand(int chapterId, String title) =>
      updateTranslatedTitle(chapterId, title.trim());

  /// Watch all chapters for a book (reactive)
  Stream<List<Chapter>> watchChaptersByBook(String bookId) {
    return (select(chapters)
          ..where((c) => c.bookId.equals(bookId))
          ..orderBy([(c) => OrderingTerm.asc(c.chapterIndex)]))
        .watch();
  }
}
