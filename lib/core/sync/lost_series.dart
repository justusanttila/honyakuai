import 'package:drift/drift.dart';
import 'package:drift_row_sync/drift_row_sync.dart';

import '../database/app_database.dart';

/// Puts away the series a book lost when two devices' libraries came
/// together.
///
/// A book imported on two devices is one book once they sync, but each
/// device made a series for it, and the book can only be in one. The other
/// would stay in the library as a series with no books, named like the
/// book it lost. `drift_row_sync` tells the device whose series lost, which
/// folds it into the one the book is in now.
Future<void> foldLostSeries(GeneratedDatabase db, RowConflict conflict) async {
  if (conflict.column != 'project_id') return;
  final (lost, kept) = (conflict.lost, conflict.kept);
  if (db is! AppDatabase || lost is! int || kept is! int) return;
  await foldEmptySeries(db, from: lost, into: kept);
}

/// Deletes series [from] if it holds no books, after giving series [into]
/// the glossary terms and readings it lacks and the shelves [from] was on. Returns
/// whether it did.
Future<bool> foldEmptySeries(
  AppDatabase db, {
  required int from,
  required int into,
}) => db.transaction(() async {
  if (from == into ||
      await db.projectsDao.getProject(from) == null ||
      await db.projectsDao.getProject(into) == null ||
      (await db.booksDao.getProjectBooks(from)).isNotEmpty) {
    return false;
  }
  final known = {
    for (final entry in await db.glossaryDao.getProjectUserEntries(into))
      entry.term,
  };
  // New rows rather than moved ones: a term's id on every device is made
  // from its series.
  await db.glossaryDao.batchInsertEntries([
    for (final entry in await db.glossaryDao.getProjectUserEntries(from))
      if (known.add(entry.term))
        entry
            .toCompanion(false)
            .copyWith(
              id: const Value.absent(),
              uid: const Value.absent(),
              projectId: Value(into),
            ),
  ]);
  await db.wordReadingsDao.copy(from: from, into: into);
  await db.voiceReadingsDao.copy(from: from, into: into);
  await db.shelvesDao.copyShelves(from, into);
  await db.projectsDao.deleteProject(from);
  return true;
});
