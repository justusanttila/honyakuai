import 'package:drift/drift.dart';

@DataClassName('TranslatedChapterData')
class TranslatedChapters extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bookId => text()();
  IntColumn get chapterIndex => integer()();
  TextColumn get chapterTitle => text()();
  TextColumn get translatedTitle => text().withDefault(const Constant(''))();
  TextColumn get originalContent => text().withDefault(const Constant(''))();
  TextColumn get translatedContent => text()();
  BoolColumn get isTranslated => boolean().withDefault(const Constant(false))();
  TextColumn get imageRefs => text().withDefault(const Constant('[]'))();
  TextColumn get htmlPrefix => text().withDefault(const Constant(''))();
  TextColumn get htmlSuffix => text().withDefault(const Constant(''))();
  TextColumn get sourceHref => text().withDefault(const Constant(''))();
  TextColumn get originalFilename => text().nullable()();
  DateTimeColumn get translatedAt => dateTime()();
  BoolColumn get isExported => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {bookId, chapterIndex}
      ];
}
