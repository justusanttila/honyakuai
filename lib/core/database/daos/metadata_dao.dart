import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/book_metadata_table.dart';

part 'metadata_dao.g.dart';

@DriftAccessor(tables: [BookMetadata])
class MetadataDao extends DatabaseAccessor<AppDatabase> with _$MetadataDaoMixin {
  MetadataDao(AppDatabase db) : super(db);
  
  /// Insert or update book metadata
  Future<void> upsertBookMetadata(BookMetadataCompanion metadata) =>
    into(bookMetadata).insertOnConflictUpdate(metadata);
  
  /// Get all books
  Future<List<BookMetadataData>> getAllBooks() =>
    (select(bookMetadata)
      ..orderBy([(t) => OrderingTerm.desc(t.lastAccessedAt)]))
    .get();
  
  /// Get a specific book by ID
  Future<BookMetadataData?> getBook(String bookId) =>
    (select(bookMetadata)..where((t) => t.id.equals(bookId))).getSingleOrNull();
  
  /// Delete a book
  Future<void> deleteBook(String bookId) =>
    (delete(bookMetadata)..where((t) => t.id.equals(bookId))).go();
  
  /// Update last accessed time
  Future<void> updateLastAccessedTime(String bookId) =>
    (update(bookMetadata)..where((t) => t.id.equals(bookId)))
    .write(BookMetadataCompanion(
      lastAccessedAt: Value(DateTime.now()),
    ));
  
  /// Watch all books
  Stream<List<BookMetadataData>> watchAllBooks() =>
    (select(bookMetadata)
      ..orderBy([(t) => OrderingTerm.desc(t.lastAccessedAt)]))
    .watch();
  
  /// Search books by title
  Future<List<BookMetadataData>> searchBooksByTitle(String title) =>
    (select(bookMetadata)
      ..where((t) => t.title.like('%$title%')))
    .get();
}
