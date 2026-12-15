// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chapter_batch_junction_dao.dart';

// ignore_for_file: type=lint
mixin _$ChapterBatchJunctionDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $ChaptersTable get chapters => attachedDatabase.chapters;
  $BatchesTable get batches => attachedDatabase.batches;
  $ChapterBatchJunctionTable get chapterBatchJunction =>
      attachedDatabase.chapterBatchJunction;
  ChapterBatchJunctionDaoManager get managers =>
      ChapterBatchJunctionDaoManager(this);
}

class ChapterBatchJunctionDaoManager {
  final _$ChapterBatchJunctionDaoMixin _db;
  ChapterBatchJunctionDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db.attachedDatabase, _db.chapters);
  $$BatchesTableTableManager get batches =>
      $$BatchesTableTableManager(_db.attachedDatabase, _db.batches);
  $$ChapterBatchJunctionTableTableManager get chapterBatchJunction =>
      $$ChapterBatchJunctionTableTableManager(
        _db.attachedDatabase,
        _db.chapterBatchJunction,
      );
}
