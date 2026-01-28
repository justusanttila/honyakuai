// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'metadata_dao.dart';

// ignore_for_file: type=lint
mixin _$MetadataDaoMixin on DatabaseAccessor<AppDatabase> {
  $BookMetadataTable get bookMetadata => attachedDatabase.bookMetadata;
  MetadataDaoManager get managers => MetadataDaoManager(this);
}

class MetadataDaoManager {
  final _$MetadataDaoMixin _db;
  MetadataDaoManager(this._db);
  $$BookMetadataTableTableManager get bookMetadata =>
      $$BookMetadataTableTableManager(_db.attachedDatabase, _db.bookMetadata);
}
