// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'summaries_dao.dart';

// ignore_for_file: type=lint
mixin _$SummariesDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $ChaptersTable get chapters => attachedDatabase.chapters;
  $ParagraphsTable get paragraphs => attachedDatabase.paragraphs;
  $SummaryLinesTable get summaryLines => attachedDatabase.summaryLines;
  SummariesDaoManager get managers => SummariesDaoManager(this);
}

class SummariesDaoManager {
  final _$SummariesDaoMixin _db;
  SummariesDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db.attachedDatabase, _db.chapters);
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db.attachedDatabase, _db.paragraphs);
  $$SummaryLinesTableTableManager get summaryLines =>
      $$SummaryLinesTableTableManager(_db.attachedDatabase, _db.summaryLines);
}
