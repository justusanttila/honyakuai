// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_sessions_dao.dart';

// ignore_for_file: type=lint
mixin _$AiSessionsDaoMixin on DatabaseAccessor<AppDatabase> {
  $BooksTable get books => attachedDatabase.books;
  $AiSessionsTable get aiSessions => attachedDatabase.aiSessions;
  AiSessionsDaoManager get managers => AiSessionsDaoManager(this);
}

class AiSessionsDaoManager {
  final _$AiSessionsDaoMixin _db;
  AiSessionsDaoManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db.attachedDatabase, _db.books);
  $$AiSessionsTableTableManager get aiSessions =>
      $$AiSessionsTableTableManager(_db.attachedDatabase, _db.aiSessions);
}
