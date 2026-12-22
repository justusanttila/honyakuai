// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'paragraphs_dao.dart';

// ignore_for_file: type=lint
mixin _$ParagraphsDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $ChaptersTable get chapters => attachedDatabase.chapters;
  $ParagraphsTable get paragraphs => attachedDatabase.paragraphs;
  $ParagraphNotesTable get paragraphNotes => attachedDatabase.paragraphNotes;
  $TranslationEditsTable get translationEdits =>
      attachedDatabase.translationEdits;
  ParagraphsDaoManager get managers => ParagraphsDaoManager(this);
}

class ParagraphsDaoManager {
  final _$ParagraphsDaoMixin _db;
  ParagraphsDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db.attachedDatabase, _db.chapters);
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db.attachedDatabase, _db.paragraphs);
  $$ParagraphNotesTableTableManager get paragraphNotes =>
      $$ParagraphNotesTableTableManager(
        _db.attachedDatabase,
        _db.paragraphNotes,
      );
  $$TranslationEditsTableTableManager get translationEdits =>
      $$TranslationEditsTableTableManager(
        _db.attachedDatabase,
        _db.translationEdits,
      );
}
