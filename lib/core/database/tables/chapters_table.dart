import 'package:drift/drift.dart';
import 'books_table.dart';

/// Chapters table stores chapter-level metadata
@DataClassName('Chapter')
class Chapters extends Table {
  /// Auto-increment primary key
  IntColumn get id => integer().autoIncrement()();

  /// Foreign key to books table
  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();

  /// Sequential chapter number within book
  IntColumn get chapterIndex => integer()();

  /// Original chapter title
  TextColumn get title => text()();

  /// Translated chapter title
  TextColumn get translatedTitle => text()();

  /// HTML content before body
  TextColumn get htmlPrefix => text()();

  /// HTML content after body
  TextColumn get htmlSuffix => text()();

  /// Original EPUB file reference
  TextColumn get sourceHref => text()();

  /// Original file name (nullable)
  TextColumn get originalFilename => text().nullable()();

  /// JSON array of image references
  TextColumn get imageRefs => text()();

  /// A web novel chapter's page on its site, so the original can be
  /// opened. Null for a chapter from a file.
  TextColumn get sourceUrl => text().nullable()();

  /// Translated chapter body HTML.
  ///
  /// Optional chapter-scoped storage for translated body content.
  ///
  /// The current Markdown batch workflow primarily stores translated content
  /// in [Batches.translatedText] and uses [ChapterBatchJunction] for mapping.
  TextColumn get translatedHtml =>
      text().nullable().withDefault(const Constant(null))();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, chapterIndex},
      ];
}
