import 'package:drift/drift.dart';

/// Books table stores book-level metadata
@DataClassName('Book')
class Books extends Table {
  /// Unique book identifier
  TextColumn get id => text()();

  /// Book title
  TextColumn get title => text()();

  /// Book author (nullable)
  TextColumn get author => text().nullable()();

  /// Source language
  TextColumn get language => text()();

  /// Path to original EPUB file (nullable)
  TextColumn get epubPath => text().nullable()();

  /// Path to glossary YAML (nullable)
  TextColumn get yamlPath => text().nullable()();

  /// Translated book title (nullable)
  TextColumn get translatedTitle => text().nullable()();

  /// Translated book author (nullable)
  TextColumn get translatedAuthor => text().nullable()();

  /// Creation timestamp
  DateTimeColumn get createdAt => dateTime()();

  /// Last access timestamp
  DateTimeColumn get lastAccessedAt => dateTime()();

  /// The project (series) the book belongs to. Null only until the app
  /// next starts, when such a book joins the first project.
  IntColumn get projectId => integer().nullable()();

  /// The input format the file was added with (e.g. `epub`).
  TextColumn get inputStyle => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
