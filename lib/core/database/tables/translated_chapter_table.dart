import 'package:drift/drift.dart';

@DataClassName('TranslatedChapterData')
class TranslatedChapters extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bookId => text()();
  IntColumn get chapterIndex => integer()();
  TextColumn get chapterTitle => text()();
  TextColumn get originalContent => text()();
  TextColumn get translatedContent => text()();
  IntColumn get tokensUsed => integer()();
  RealColumn get costUsd => real()();
  TextColumn get aiModel => text()();
  DateTimeColumn get translatedAt => dateTime()();
  BoolColumn get isExported => boolean().withDefault(const Constant(false))();
  
  @override
  Set<Column> get primaryKey => {id};
  
  @override
  List<Set<Column>> get uniqueKeys => [
    {bookId, chapterIndex}
  ];
}
