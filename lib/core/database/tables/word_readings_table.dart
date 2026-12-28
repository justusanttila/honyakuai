import 'package:drift/drift.dart';

/// How a word the voice's dictionary lacks is said, mostly a name: learned
/// from the AI, or written by the user. One for the whole series, so a name
/// sounds the same in every book.
///
/// Not used since the voices work out names from their spelling (Phonon took
/// Kokoro's place). It stays, and syncs, so that what was saved isn't lost.
@DataClassName('WordReadingData')
class WordReadingEntries extends Table {
  @override
  String get tableName => 'word_readings';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get projectId => integer()();
  TextColumn get word => text()();

  /// The sound symbols of an American voice. Empty when the AI was asked and
  /// had no usable answer: the voice guesses the word, and it isn't asked
  /// again each time.
  TextColumn get symbols => text()();

  /// What the user wrote for it, such as `shee-roh-GAH-nay`. Null for one
  /// from the AI.
  TextColumn get respelling => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
