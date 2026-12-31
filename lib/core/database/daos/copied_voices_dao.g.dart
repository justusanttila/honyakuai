// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'copied_voices_dao.dart';

// ignore_for_file: type=lint
mixin _$CopiedVoicesDaoMixin on DatabaseAccessor<AppDatabase> {
  $CopiedVoicesTable get copiedVoices => attachedDatabase.copiedVoices;
  CopiedVoicesDaoManager get managers => CopiedVoicesDaoManager(this);
}

class CopiedVoicesDaoManager {
  final _$CopiedVoicesDaoMixin _db;
  CopiedVoicesDaoManager(this._db);
  $$CopiedVoicesTableTableManager get copiedVoices =>
      $$CopiedVoicesTableTableManager(_db.attachedDatabase, _db.copiedVoices);
}
