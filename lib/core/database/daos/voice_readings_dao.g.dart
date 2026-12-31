// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice_readings_dao.dart';

// ignore_for_file: type=lint
mixin _$VoiceReadingsDaoMixin on DatabaseAccessor<AppDatabase> {
  $VoiceReadingsTable get voiceReadings => attachedDatabase.voiceReadings;
  VoiceReadingsDaoManager get managers => VoiceReadingsDaoManager(this);
}

class VoiceReadingsDaoManager {
  final _$VoiceReadingsDaoMixin _db;
  VoiceReadingsDaoManager(this._db);
  $$VoiceReadingsTableTableManager get voiceReadings =>
      $$VoiceReadingsTableTableManager(_db.attachedDatabase, _db.voiceReadings);
}
