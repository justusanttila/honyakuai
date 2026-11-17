import 'package:drift/drift.dart';

/// A project is one series: its books share a glossary that no other
/// project sees.
@DataClassName('Project')
class Projects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime()();

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  TextColumn get uid => text().nullable()();
}
