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

  /// Source Markdown sent to the model, one entry per page (JSON array).
  /// Empty until the batch is translated.
  TextColumn get sourceMarkdown => text().withDefault(const Constant('[]'))();

  /// Translated Markdown, one entry per page (JSON array). A null entry is a
  /// page kept as the original (image-only or empty). [translatedText] is
  /// rendered from this, so edits change this and re-render.
  TextColumn get translatedMarkdown =>
      text().withDefault(const Constant('[]'))();

  /// Review status: pending, clean, needs_review or failed.
  TextColumn get reviewStatus =>
      text().withDefault(const Constant('pending'))();

  /// Problems found by the checks, the AI review and notes (JSON array).
  TextColumn get issues => text().withDefault(const Constant('[]'))();

  /// Bumped on every change to the translation, so a stale edit can be
  /// detected.
  IntColumn get revision => integer().withDefault(const Constant(0))();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, batchIndex},
      ];
}
