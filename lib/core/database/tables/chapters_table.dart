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

  /// Translated chapter body HTML.
  ///
  /// Populated by the Grok structured-output path.  The classic batch path
  /// stores translated content in [Batches.translatedText] and uses
  /// [ChapterBatchJunction] to locate it; this column provides a simpler
  /// chapter-scoped alternative.
  TextColumn get translatedHtml =>
      text().nullable().withDefault(const Constant(null))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, chapterIndex},
      ];
}
