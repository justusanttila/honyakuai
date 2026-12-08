import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/shelves_table.dart';

part 'shelves_dao.g.dart';

/// Shelves and the series on them.
@DriftAccessor(tables: [Shelves, ShelfSeries])
class ShelvesDao extends DatabaseAccessor<AppDatabase> with _$ShelvesDaoMixin {
  ShelvesDao(super.db);

  SimpleSelectStatement<$ShelvesTable, Shelf> _ordered() => select(shelves)
    ..orderBy([
      (s) => OrderingTerm.asc(s.position),
      (s) => OrderingTerm.asc(s.id),
    ]);

  Future<List<Shelf>> getShelves() => _ordered().get();

  Stream<List<Shelf>> watchShelves() => _ordered().watch();

  /// Adds a shelf after the others and returns its id. A shelf of the same
  /// name (case aside) is returned instead of a second one.
  Future<int> createShelf(String name) async {
    final trimmed = name.trim();
    final existing = await getShelves();
    for (final shelf in existing) {
      if (shelf.name.toLowerCase() == trimmed.toLowerCase()) return shelf.id;
    }
    final last = existing.isEmpty
        ? -1
        : existing.map((s) => s.position).reduce((a, b) => a > b ? a : b);
    return into(shelves).insert(
      ShelvesCompanion.insert(
        name: trimmed,
        position: Value(last + 1),
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> renameShelf(int id, String name) =>
      (update(shelves)..where((s) => s.id.equals(id))).write(
        ShelvesCompanion(name: Value(name.trim())),
      );

  /// Puts the shelves in the order of [ids].
  Future<void> reorder(List<int> ids) => transaction(() async {
    for (var i = 0; i < ids.length; i++) {
      await (update(shelves)..where((s) => s.id.equals(ids[i]))).write(
        ShelvesCompanion(position: Value(i)),
      );
    }
  });

  /// Removes a shelf. The series on it stay in the library.
  Future<void> deleteShelf(int id) => transaction(() async {
    await (delete(shelfSeries)..where((e) => e.shelfId.equals(id))).go();
    await (delete(shelves)..where((s) => s.id.equals(id))).go();
  });

  /// Every series on a shelf, by shelf id.
  Stream<Map<int, Set<int>>> watchSeriesByShelf() =>
      select(shelfSeries).watch().map((rows) {
        final out = <int, Set<int>>{};
        for (final row in rows) {
          out.putIfAbsent(row.shelfId, () => {}).add(row.projectId);
        }
        return out;
      });

  /// The shelves series [projectId] is on.
  Future<Set<int>> shelvesOf(int projectId) async => {
    for (final row in await (select(
      shelfSeries,
    )..where((e) => e.projectId.equals(projectId))).get())
      row.shelfId,
  };

  /// Puts series [projectId] on exactly the shelves [shelfIds].
  Future<void> setShelves(int projectId, Set<int> shelfIds) =>
      transaction(() async {
        final now = await shelvesOf(projectId);
        final gone = now.difference(shelfIds);
        if (gone.isNotEmpty) {
          await (delete(shelfSeries)..where(
                (e) => e.projectId.equals(projectId) & e.shelfId.isIn(gone),
              ))
              .go();
        }
        for (final shelfId in shelfIds.difference(now)) {
          await addToShelf(shelfId, projectId);
        }
      });

  Future<void> addToShelf(int shelfId, int projectId) =>
      into(shelfSeries).insert(
        ShelfSeriesCompanion.insert(
          shelfId: shelfId,
          projectId: projectId,
          addedAt: DateTime.now(),
        ),
        mode: InsertMode.insertOrIgnore,
      );

  Future<void> removeFromShelf(int shelfId, int projectId) =>
      (delete(shelfSeries)..where(
            (e) => e.shelfId.equals(shelfId) & e.projectId.equals(projectId),
          ))
          .go();

  /// Takes a series off every shelf, before it is deleted.
  Future<void> removeSeries(int projectId) =>
      (delete(shelfSeries)..where((e) => e.projectId.equals(projectId))).go();

  /// Moves what [from] is shelved on to [to] as well, for a book leaving a
  /// series of its own for another.
  Future<void> copyShelves(int from, int to) async {
    for (final shelfId in await shelvesOf(from)) {
      await addToShelf(shelfId, to);
    }
  }
}
