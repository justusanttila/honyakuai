import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/glossary_table.dart';

part 'glossary_dao.g.dart';

@DriftAccessor(tables: [GlossaryEntries])
class GlossaryDao extends DatabaseAccessor<AppDatabase>
    with _$GlossaryDaoMixin {
  GlossaryDao(super.db);

  /// Insert or update a glossary entry
  Future<int> upsertEntry(GlossaryEntriesCompanion entry) =>
      into(glossaryEntries).insertOnConflictUpdate(entry);

  /// Get all glossary entries
  Future<List<GlossaryEntryData>> getAllEntries() =>
      select(glossaryEntries).get();

  /// Get glossary entries ordered by priority (descending)
  Future<List<GlossaryEntryData>> getEntriesByPriority() =>
      (select(glossaryEntries)..orderBy([(t) => OrderingTerm.desc(t.priority)]))
          .get();

  /// Get system entries (honorifics)
  Future<List<GlossaryEntryData>> getSystemEntries() =>
      (select(glossaryEntries)..where((t) => t.isSystem.equals(true))).get();

  /// Get user entries (non-system)
  Future<List<GlossaryEntryData>> getUserEntries() =>
      (select(glossaryEntries)..where((t) => t.isSystem.equals(false))).get();

  /// Delete an entry by ID
  Future<void> deleteEntry(int id) =>
      (delete(glossaryEntries)..where((t) => t.id.equals(id))).go();

  /// Delete all user entries (non-system)
  Future<void> deleteAllUserEntries() =>
      (delete(glossaryEntries)..where((t) => t.isSystem.equals(false))).go();

  /// Search entries by term
  Future<List<GlossaryEntryData>> searchByTerm(String term) =>
      (select(glossaryEntries)..where((t) => t.term.like('%$term%'))).get();

  /// Watch all entries (for reactive UI)
  Stream<List<GlossaryEntryData>> watchAllEntries() =>
      select(glossaryEntries).watch();

  /// Watch user entries
  Stream<List<GlossaryEntryData>> watchUserEntries() =>
      (select(glossaryEntries)..where((t) => t.isSystem.equals(false))).watch();

  /// Update last seen chapter for an entry
  Future<void> updateLastSeenChapter(int id, String chapterTitle) =>
      (update(glossaryEntries)..where((t) => t.id.equals(id)))
          .write(GlossaryEntriesCompanion(
        lastSeenChapter: Value(chapterTitle),
        updatedAt: Value(DateTime.now()),
      ));

  /// A project's glossary: its own entries and the built-in honorifics.
  Future<List<GlossaryEntryData>> getProjectEntries(int? projectId) =>
      (select(glossaryEntries)..where((t) => _inProject(t, projectId))).get();

  Future<List<GlossaryEntryData>> getProjectEntriesByPriority(
    int? projectId,
  ) =>
      (select(glossaryEntries)
            ..where((t) => _inProject(t, projectId))
            ..orderBy([(t) => OrderingTerm.desc(t.priority)]))
          .get();

  /// A project's own entries, without the built-in honorifics.
  Future<List<GlossaryEntryData>> getProjectUserEntries(int? projectId) =>
      (select(glossaryEntries)..where((t) => _ownedBy(t, projectId))).get();

  Stream<List<GlossaryEntryData>> watchProjectEntries(int? projectId) =>
      (select(glossaryEntries)..where((t) => _inProject(t, projectId))).watch();

  Stream<List<GlossaryEntryData>> watchProjectUserEntries(int? projectId) =>
      (select(glossaryEntries)..where((t) => _ownedBy(t, projectId))).watch();

  Future<void> deleteProjectUserEntries(int? projectId) =>
      (delete(glossaryEntries)..where((t) => _ownedBy(t, projectId))).go();

  Expression<bool> _ownedBy($GlossaryEntriesTable t, int? projectId) =>
      t.isSystem.equals(false) &
      (projectId == null
          ? t.projectId.isNull()
          : t.projectId.equals(projectId));

  Expression<bool> _inProject($GlossaryEntriesTable t, int? projectId) =>
      t.isSystem.equals(true) | _ownedBy(t, projectId);

  /// Batch insert entries
  Future<void> batchInsertEntries(
      List<GlossaryEntriesCompanion> entries) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(glossaryEntries, entries);
    });
  }
}
