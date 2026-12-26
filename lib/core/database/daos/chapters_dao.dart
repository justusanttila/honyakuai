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

  /// The book's first and last chapter and how many there are, or null when
  /// it has none.
  Future<({Chapter first, Chapter last, int count})?> endsOf(
    String bookId,
  ) async {
    Future<Chapter?> end(OrderingMode mode) =>
        (select(chapters)
              ..where((c) => c.bookId.equals(bookId))
              ..orderBy([
                (c) => OrderingTerm(expression: c.chapterIndex, mode: mode),
              ])
              ..limit(1))
            .getSingleOrNull();
    final first = await end(OrderingMode.asc);
    final last = await end(OrderingMode.desc);
    if (first == null || last == null) return null;
    final count = chapters.id.count();
    final row =
        await (selectOnly(chapters)
              ..addColumns([count])
              ..where(chapters.bookId.equals(bookId)))
            .getSingle();
    return (first: first, last: last, count: row.read(count)!);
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

  /// Sets the chapter's translated title, [byHand] when the user wrote or
  /// chose it. A title suggested for the one before goes with it.
  Future<void> updateTranslatedTitle(
    int chapterId,
    String translatedTitle, {
    bool byHand = false,
  }) async {
    await (update(chapters)..where((c) => c.id.equals(chapterId))).write(
      ChaptersCompanion(
        translatedTitle: Value(translatedTitle),
        titleByHand: Value(byHand && translatedTitle.isNotEmpty),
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
      updateTranslatedTitle(chapterId, title.trim(), byHand: true);

  /// Watch all chapters for a book (reactive)
  Stream<List<Chapter>> watchChaptersByBook(String bookId) {
    return (select(chapters)
          ..where((c) => c.bookId.equals(bookId))
          ..orderBy([(c) => OrderingTerm.asc(c.chapterIndex)]))
        .watch();
  }
}
