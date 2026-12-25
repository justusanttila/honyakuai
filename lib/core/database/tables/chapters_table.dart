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

  /// Whether the user wrote or chose [translatedTitle]. A better title the
  /// model finds replaces any other, but is only suggested for this one.
  BoolColumn get titleByHand => boolean().withDefault(const Constant(false))();

  /// A title the model found better once it had translated the chapter to
  /// its end, until the user takes it or turns it down. Null for none.
  TextColumn get suggestedTitle => text().nullable()();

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

  /// A web novel chapter's number on its site, where neither its page's
  /// address nor its place in the book says it: a Kakuyomu novel imported
  /// from a later chapter. Null otherwise (see `siteNumberOf`).
  IntColumn get siteNumber => integer().nullable()();

  /// How many lines the original has: the chapter's paragraph rows once
  /// they are all here. A web novel's untranslated lines stay on the device
  /// that has them, so another device sees from this that it lacks some.
  /// Null while the original was never here.
  IntColumn get paragraphCount => integer().nullable()();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {bookId, chapterIndex},
  ];
}
