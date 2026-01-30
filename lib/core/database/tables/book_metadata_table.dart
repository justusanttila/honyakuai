import 'package:drift/drift.dart';

@DataClassName('BookMetadataData')
class BookMetadata extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();
  TextColumn get language => text()();
  IntColumn get totalChapters => integer()();
  TextColumn get epubPath => text().nullable()();
  TextColumn get yamlPath => text().nullable()();
  TextColumn get selectedChapters => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastAccessedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
