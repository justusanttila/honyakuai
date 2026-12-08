import 'package:drift/drift.dart';

/// A shelf: a named group the user puts series on, such as "Reading" or
/// "To read". A series can be on several shelves, like a tag, and the
/// library can show one shelf at a time.
@DataClassName('Shelf')
class Shelves extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Where the shelf comes in the library's row of shelves, lowest first.
  IntColumn get position => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`): made from
  /// the name the shelf was created with, so a "Reading" shelf made on two
  /// devices before they synced is one shelf.
  TextColumn get uid => text().nullable()();
}

/// A series (project) on a shelf. A series of one book is that book, so
/// this shelves single books too.
@DataClassName('ShelfSeriesEntry')
class ShelfSeries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get shelfId => integer()();
  IntColumn get projectId => integer()();

  /// When the series was put on the shelf.
  DateTimeColumn get addedAt => dateTime()();

  /// The row's id on every device, for sync.
  TextColumn get uid => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {shelfId, projectId},
  ];
}
