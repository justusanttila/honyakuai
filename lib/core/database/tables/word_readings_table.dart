import 'package:drift/drift.dart';

/// How a word that the voice says wrong is said, mostly a name. The user
/// writes it out as it sounds. One for the whole series, so a name sounds the
/// same in every book.
@DataClassName('WordReadingData')
class WordReadingEntries extends Table {
  @override
  String get tableName => 'word_readings';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get projectId => integer()();
  TextColumn get word => text()();

  /// The sound symbols an earlier voice needed, from the AI. Empty for what is
  /// saved now.
  TextColumn get symbols => text()();

  /// What the user wrote for it, such as `shee-roh-gah-nay`. Null for one
  /// that only has [symbols], which isn't used.
  TextColumn get respelling => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
