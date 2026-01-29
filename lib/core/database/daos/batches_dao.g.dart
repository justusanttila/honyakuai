// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'batches_dao.dart';

// ignore_for_file: type=lint
mixin _$BatchesDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $BatchesTable get batches => attachedDatabase.batches;
  BatchesDaoManager get managers => BatchesDaoManager(this);
}

class BatchesDaoManager {
  final _$BatchesDaoMixin _db;
  BatchesDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$BatchesTableTableManager get batches =>
      $$BatchesTableTableManager(_db.attachedDatabase, _db.batches);
}
