// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'chapter_dao.dart';

// ignore_for_file: type=lint
mixin _$ChapterDaoMixin on DatabaseAccessor<AppDatabase> {
  $ChapterSummariesTable get chapterSummaries =>
      attachedDatabase.chapterSummaries;
  $TranslatedChaptersTable get translatedChapters =>
      attachedDatabase.translatedChapters;
  ChapterDaoManager get managers => ChapterDaoManager(this);
}

class ChapterDaoManager {
  final _$ChapterDaoMixin _db;
  ChapterDaoManager(this._db);
  $$ChapterSummariesTableTableManager get chapterSummaries =>
      $$ChapterSummariesTableTableManager(
          _db.attachedDatabase, _db.chapterSummaries);
  $$TranslatedChaptersTableTableManager get translatedChapters =>
      $$TranslatedChaptersTableTableManager(
          _db.attachedDatabase, _db.translatedChapters);
}
