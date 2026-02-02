import 'package:drift/drift.dart';
import 'books_table.dart';

/// Batches table stores translation units
@DataClassName('TranslationBatch')
class Batches extends Table {
  /// Auto-increment primary key
  IntColumn get id => integer().autoIncrement()();

  /// Foreign key to books table
  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();

  /// Sequential batch number within book
  IntColumn get batchIndex => integer()();

  /// Batch type: 'metadata' or 'content'
  TextColumn get batchType => text()();

  /// Original content to translate
  TextColumn get originalText => text()();

  /// Translated content
  TextColumn get translatedText => text()();

  /// Translation completion status
  BoolColumn get isTranslated => boolean().withDefault(const Constant(false))();

  /// Translation timestamp (nullable)
  DateTimeColumn get translatedAt => dateTime().nullable()();

  /// Export status
  BoolColumn get isExported => boolean().withDefault(const Constant(false))();

  /// Batch summary (2-3 sentence summary of the batch content)
  TextColumn get summary => text().withDefault(const Constant(''))();

  /// Chapter titles included in this batch (JSON array)
  TextColumn get chapterTitles => text().withDefault(const Constant('[]'))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, batchIndex},
      ];
}
