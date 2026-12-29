import 'package:drift/drift.dart';

/// How a word is said in every book, as the user wrote it out. What a series
/// has of its own (`word_readings`) comes before it.
@DataClassName('CommonReadingData')
class CommonReadings extends Table {
  @override
  String get tableName => 'common_readings';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get word => text()();
  TextColumn get respelling => text()();
  DateTimeColumn get updatedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
