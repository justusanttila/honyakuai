import 'package:drift/drift.dart';

/// The voices the user had a device copy from a recording. The recording isn't
/// here, only what was heard in it, from which every device with the model
/// makes the voice itself (`buildVoice` of read_aloud).
@DataClassName('CopiedVoiceData')
class CopiedVoices extends Table {
  @override
  String get tableName => 'copied_voices';

  IntColumn get id => integer().autoIncrement()();

  /// The voice's id, the same on every device.
  TextColumn get voice => text().unique()();

  /// The id of the model that reads with it, such as `pocket`.
  TextColumn get model => text()();
  TextColumn get name => text()();

  /// What was heard, at most 0.3 MB.
  BlobColumn get heard => blob()();
  DateTimeColumn get addedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
