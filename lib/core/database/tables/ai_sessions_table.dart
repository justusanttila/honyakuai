import 'package:drift/drift.dart';
import 'books_table.dart';

/// A model conversation kept for a book: the long translation session that
/// batches are appended to, or the editor chat.
@DataClassName('AiSessionRow')
class AiSessions extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get bookId =>
      text().references(Books, #id, onDelete: KeyAction.cascade)();

  /// `translator` or `editor`.
  TextColumn get kind => text()();

  /// The conversation as a JSON array of multi_provider_ai chat messages.
  TextColumn get messages => text().withDefault(const Constant('[]'))();

  /// Extra state the owner keeps beside the messages (JSON object).
  TextColumn get state => text().withDefault(const Constant('{}'))();

  /// Only one session of a kind is active per book; older ones are kept
  /// closed for reference.
  BoolColumn get active => boolean().withDefault(const Constant(true))();

  DateTimeColumn get updatedAt => dateTime()();
}
