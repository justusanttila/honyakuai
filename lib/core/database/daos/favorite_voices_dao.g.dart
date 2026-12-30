// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'favorite_voices_dao.dart';

// ignore_for_file: type=lint
mixin _$FavoriteVoicesDaoMixin on DatabaseAccessor<AppDatabase> {
  $FavoriteVoicesTable get favoriteVoices => attachedDatabase.favoriteVoices;
  FavoriteVoicesDaoManager get managers => FavoriteVoicesDaoManager(this);
}

class FavoriteVoicesDaoManager {
  final _$FavoriteVoicesDaoMixin _db;
  FavoriteVoicesDaoManager(this._db);
  $$FavoriteVoicesTableTableManager get favoriteVoices =>
      $$FavoriteVoicesTableTableManager(
        _db.attachedDatabase,
        _db.favoriteVoices,
      );
}
