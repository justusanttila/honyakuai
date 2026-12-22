import 'package:drift/drift.dart';

/// Converter for storing a list of strings as comma-separated values
class StringListConverter extends TypeConverter<List<String>, String> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) {
    if (fromDb.isEmpty) return [];
    return fromDb.split('|||');
  }

  @override
  String toSql(List<String> value) {
    return value.join('|||');
  }
}

@DataClassName('GlossaryEntryData')
class GlossaryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get term => text()();
  TextColumn get preferredEn => text()();
  TextColumn get notes => text().nullable()();

  /// How the term is read, in kana (`のなか` for 野中). Filled from the
  /// book's own furigana when a name is added.
  TextColumn get reading => text().nullable()();

  /// `male` or `female` for a person, so a translation that calls them the
  /// other can be found.
  TextColumn get gender => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  TextColumn get aliases => text().map(const StringListConverter())();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  DateTimeColumn get updatedAt => dateTime()();

  /// The project the entry belongs to. Null for the built-in honorifics,
  /// which every project uses.
  IntColumn get projectId => integer().nullable()();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then. A built-in honorific's is
  /// `honorific-<term>` on every device, so devices share one row each.
  TextColumn get uid => text().nullable()();
}
