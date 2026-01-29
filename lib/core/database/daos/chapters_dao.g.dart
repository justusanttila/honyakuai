// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chapters_dao.dart';

// ignore_for_file: type=lint
mixin _$ChaptersDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $ChaptersTable get chapters => attachedDatabase.chapters;
  ChaptersDaoManager get managers => ChaptersDaoManager(this);
}

class ChaptersDaoManager {
  final _$ChaptersDaoMixin _db;
  ChaptersDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db.attachedDatabase, _db.chapters);
}
