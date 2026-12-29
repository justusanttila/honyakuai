// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'word_readings_dao.dart';

// ignore_for_file: type=lint
mixin _$WordReadingsDaoMixin on DatabaseAccessor<AppDatabase> {
  $WordReadingEntriesTable get wordReadingEntries =>
      attachedDatabase.wordReadingEntries;
  $CommonReadingsTable get commonReadings => attachedDatabase.commonReadings;
  WordReadingsDaoManager get managers => WordReadingsDaoManager(this);
}

class WordReadingsDaoManager {
  final _$WordReadingsDaoMixin _db;
  WordReadingsDaoManager(this._db);
  $$WordReadingEntriesTableTableManager get wordReadingEntries =>
      $$WordReadingEntriesTableTableManager(
        _db.attachedDatabase,
        _db.wordReadingEntries,
      );
  $$CommonReadingsTableTableManager get commonReadings =>
      $$CommonReadingsTableTableManager(
        _db.attachedDatabase,
        _db.commonReadings,
      );
}
