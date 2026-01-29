import 'package:drift/drift.dart';

@DataClassName('ChapterSummaryData')
class ChapterSummaries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bookId => text()();
  IntColumn get chapterIndex => integer()();
  TextColumn get chapterTitle => text()();
  TextColumn get summary => text()();
  IntColumn get wordCount => integer()();
  IntColumn get estimatedTokens => integer()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, chapterIndex}
      ];
}
