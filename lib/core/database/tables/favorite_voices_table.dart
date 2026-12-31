import 'package:drift/drift.dart';

/// The voices the user put first in the lists. Those they added themselves are
/// only here when the library has them (`copied_voices`); the files of others
/// are on one device.
@DataClassName('FavoriteVoiceData')
class FavoriteVoices extends Table {
  @override
  String get tableName => 'favorite_voices';

  IntColumn get id => integer().autoIncrement()();

  /// The voice's id, whoever makes it.
  TextColumn get voice => text().unique()();
  DateTimeColumn get addedAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`).
  TextColumn get uid => text().nullable()();
}
