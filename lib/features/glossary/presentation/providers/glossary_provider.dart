import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/models/glossary.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/database/tables/glossary_table.dart';
import '../../../../core/database/app_database.dart';
import '../../data/repositories/glossary_repository.dart';
import 'package:drift/drift.dart' as drift;

/// Stream provider for all glossary entries
final glossaryEntriesProvider = StreamProvider<List<GlossaryEntry>>((ref) {
  final dao = ref.watch(glossaryDaoProvider);
  return dao.watchAllEntries().map((entries) =>
    entries.map(_fromDataModel).toList()
  );
});

/// Stream provider for user-created glossary entries (non-system)
final userGlossaryEntriesProvider = StreamProvider<List<GlossaryEntry>>((ref) {
  final dao = ref.watch(glossaryDaoProvider);
  return dao.watchUserEntries().map((entries) =>
    entries.map(_fromDataModel).toList()
  );
});

/// Provider for the glossary repository
final glossaryRepositoryProvider = Provider<GlossaryRepository>((ref) {
  final database = ref.watch(databaseProvider);
  return GlossaryRepository(database: database);
});

/// State notifier for managing glossary operations
final glossaryManagerProvider = StateNotifierProvider<GlossaryManager, AsyncValue<void>>((ref) {
  return GlossaryManager(ref: ref);
});

class GlossaryManager extends StateNotifier<AsyncValue<void>> {
  final Ref ref;

  GlossaryManager({required this.ref}) : super(const AsyncValue.data(null));

  /// Add a new glossary entry
  Future<void> addEntry(GlossaryEntry entry) async {
    state = const AsyncValue.loading();
    
    try {
      final dao = ref.read(glossaryDaoProvider);
      
      await dao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: entry.term,
          preferredEn: entry.preferredEnglish,
          reading: drift.Value(entry.reading),
          pos: drift.Value(entry.partOfSpeech),
          notes: drift.Value(entry.notes),
          priority: drift.Value(entry.priority),
          aliases: entry.aliases,
          lastSeenChapter: drift.Value(entry.lastSeenChapter),
          isSystem: drift.Value(entry.isSystem),
          updatedAt: entry.updatedAt,
        ),
      );
      
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// Update an existing glossary entry
  Future<void> updateEntry(int id, GlossaryEntry entry) async {
    state = const AsyncValue.loading();
    
    try {
      final dao = ref.read(glossaryDaoProvider);
      
      await dao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          id: drift.Value(id),
          term: entry.term,
          preferredEn: entry.preferredEnglish,
          reading: drift.Value(entry.reading),
          pos: drift.Value(entry.partOfSpeech),
          notes: drift.Value(entry.notes),
          priority: drift.Value(entry.priority),
          aliases: entry.aliases,
          lastSeenChapter: drift.Value(entry.lastSeenChapter),
          isSystem: drift.Value(entry.isSystem),
          updatedAt: entry.updatedAt,
        ),
      );
      
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// Delete a glossary entry
  Future<void> deleteEntry(int id) async {
    state = const AsyncValue.loading();
    
    try {
      final dao = ref.read(glossaryDaoProvider);
      await dao.deleteEntry(id);
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// Import glossary from YAML file
  Future<void> importFromYaml(String yamlPath) async {
    state = const AsyncValue.loading();
    
    try {
      final repository = ref.read(glossaryRepositoryProvider);
      await repository.importFromYaml(yamlPath);
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// Export glossary to YAML file
  Future<void> exportToYaml(String yamlPath) async {
    state = const AsyncValue.loading();
    
    try {
      final repository = ref.read(glossaryRepositoryProvider);
      await repository.exportToYaml(yamlPath);
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// Clear all user entries (keep system entries)
  Future<void> clearUserEntries() async {
    state = const AsyncValue.loading();
    
    try {
      final dao = ref.read(glossaryDaoProvider);
      await dao.deleteAllUserEntries();
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }
}

/// Convert Drift data model to domain model
GlossaryEntry _fromDataModel(GlossaryEntryData data) {
  return GlossaryEntry(
    id: data.id,
    term: data.term,
    preferredEnglish: data.preferredEn,
    reading: data.reading,
    partOfSpeech: data.pos,
    notes: data.notes,
    priority: data.priority,
    aliases: data.aliases,
    lastSeenChapter: data.lastSeenChapter,
    isSystem: data.isSystem,
    updatedAt: data.updatedAt,
  );
}
