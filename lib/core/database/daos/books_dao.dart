import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/books_table.dart';

part 'books_dao.g.dart';

@DriftAccessor(tables: [Books])
class BooksDao extends DatabaseAccessor<AppDatabase> with _$BooksDaoMixin {
  BooksDao(super.db);

  /// Insert or update book
  Future<void> upsertBook(BooksCompanion book) async {
    await into(books).insertOnConflictUpdate(book);
  }

  /// Get book by ID
  Future<Book?> getBook(String bookId) async {
    return (select(books)..where((b) => b.id.equals(bookId))).getSingleOrNull();
  }

  /// Get all books
  Future<List<Book>> getAllBooks() async {
    return select(books).get();
  }

  /// Delete book (cascade delete chapters, batches, junctions)
  Future<void> deleteBook(String bookId) async {
    await (delete(books)..where((b) => b.id.equals(bookId))).go();
  }

  /// Update last accessed timestamp
  Future<void> updateLastAccessed(String bookId, DateTime timestamp) async {
    await (update(books)..where((b) => b.id.equals(bookId)))
        .write(BooksCompanion(lastAccessedAt: Value(timestamp)));
  }

  /// Update translated metadata
  Future<void> updateTranslatedMetadata(
    String bookId,
    String translatedTitle,
    String translatedAuthor,
  ) async {
    await (update(books)..where((b) => b.id.equals(bookId))).write(
      BooksCompanion(
        translatedTitle: Value(translatedTitle),
        translatedAuthor: Value(translatedAuthor),
      ),
    );
  }

  /// Get translated metadata
  Future<Map<String, String>?> getTranslatedMetadata(String bookId) async {
    final book = await getBook(bookId);
    if (book == null) return null;
    return {
      'title': book.translatedTitle ?? '',
      'author': book.translatedAuthor ?? '',
    };
  }
}
