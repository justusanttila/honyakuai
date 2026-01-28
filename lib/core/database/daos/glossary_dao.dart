import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/glossary_table.dart';

part 'glossary_dao.g.dart';

@DriftAccessor(tables: [GlossaryEntries])
class GlossaryDao extends DatabaseAccessor<AppDatabase> with _$GlossaryDaoMixin {
  GlossaryDao(AppDatabase db) : super(db);
  
  /// Insert or update a glossary entry
  Future<int> upsertEntry(GlossaryEntriesCompanion entry) => 
    into(glossaryEntries).insertOnConflictUpdate(entry);
  
  /// Get all glossary entries
  Future<List<GlossaryEntryData>> getAllEntries() => 
    select(glossaryEntries).get();
  
  /// Get glossary entries ordered by priority (descending)
  Future<List<GlossaryEntryData>> getEntriesByPriority() =>
    (select(glossaryEntries)
      ..orderBy([(t) => OrderingTerm.desc(t.priority)]))
    .get();
  
  /// Get system entries (honorifics)
  Future<List<GlossaryEntryData>> getSystemEntries() =>
    (select(glossaryEntries)
      ..where((t) => t.isSystem.equals(true)))
    .get();
  
  /// Get user entries (non-system)
  Future<List<GlossaryEntryData>> getUserEntries() =>
    (select(glossaryEntries)
      ..where((t) => t.isSystem.equals(false)))
    .get();
  
  /// Delete an entry by ID
  Future<void> deleteEntry(int id) => 
    (delete(glossaryEntries)..where((t) => t.id.equals(id))).go();
  
  /// Delete all user entries (non-system)
  Future<void> deleteAllUserEntries() =>
    (delete(glossaryEntries)..where((t) => t.isSystem.equals(false))).go();
  
  /// Search entries by term
  Future<List<GlossaryEntryData>> searchByTerm(String term) =>
    (select(glossaryEntries)
      ..where((t) => t.term.like('%$term%')))
    .get();
  
  /// Watch all entries (for reactive UI)
  Stream<List<GlossaryEntryData>> watchAllEntries() => 
    select(glossaryEntries).watch();
  
  /// Watch user entries
  Stream<List<GlossaryEntryData>> watchUserEntries() =>
    (select(glossaryEntries)
      ..where((t) => t.isSystem.equals(false)))
    .watch();
  
  /// Update last seen chapter for an entry
  Future<void> updateLastSeenChapter(int id, String chapterTitle) =>
    (update(glossaryEntries)..where((t) => t.id.equals(id)))
    .write(GlossaryEntriesCompanion(
      lastSeenChapter: Value(chapterTitle),
      updatedAt: Value(DateTime.now()),
    ));
  
  /// Batch insert entries
  Future<void> batchInsertEntries(List<GlossaryEntriesCompanion> entries) async {
    await batch((batch) {
      batch.insertAllOnConflictUpdate(glossaryEntries, entries);
    });
  }
}
