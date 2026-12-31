import 'package:drift/drift.dart';

/// How a word is said by one of the device's voices that has words of its own,
/// as the user wrote it out: what one voice says wrong another may say right.
/// `word_readings` and `common_readings` have those of all other voices.
@DataClassName('VoiceReadingData')
class VoiceReadings extends Table {
  @override
  String get tableName => 'voice_readings';

  IntColumn get id => integer().autoIncrement()();

  /// The id of the model that makes the voice, such as `pocket`.
  TextColumn get voice => text()();

  /// The series it is for. Null for one that is [everywhere], and for one
  /// whose series isn't on this device, which isn't used.
  IntColumn get projectId => integer().nullable()();

  /// Whether it is for every book.
  BoolColumn get everywhere => boolean()();
  TextColumn get word => text()();
  TextColumn get respelling => text()();
  DateTimeColumn get updatedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
