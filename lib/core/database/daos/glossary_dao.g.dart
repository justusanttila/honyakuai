// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'glossary_dao.dart';

// ignore_for_file: type=lint
mixin _$GlossaryDaoMixin on DatabaseAccessor<AppDatabase> {
  $GlossaryEntriesTable get glossaryEntries => attachedDatabase.glossaryEntries;
  GlossaryDaoManager get managers => GlossaryDaoManager(this);
}

class GlossaryDaoManager {
  final _$GlossaryDaoMixin _db;
  GlossaryDaoManager(this._db);
  $$GlossaryEntriesTableTableManager get glossaryEntries =>
      $$GlossaryEntriesTableTableManager(
        _db.attachedDatabase,
        _db.glossaryEntries,
      );
}
