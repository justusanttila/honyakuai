import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import '../../data/models/glossary.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/database/app_database.dart';
import '../../data/repositories/glossary_repository.dart';
import 'package:drift/drift.dart' as drift;

/// The open project's glossary: its own entries and the built-in
/// honorifics.
final glossaryEntriesProvider = StreamProvider<List<GlossaryEntry>>((ref) {
  final dao = ref.watch(glossaryDaoProvider);
  return dao
      .watchProjectEntries(ref.watch(currentProjectIdProvider))
      .map((entries) => entries.map(_fromDataModel).toList());
});

/// The open project's own entries, without the built-in honorifics.
final userGlossaryEntriesProvider = StreamProvider<List<GlossaryEntry>>((ref) {
  final dao = ref.watch(glossaryDaoProvider);
  return dao
      .watchProjectUserEntries(ref.watch(currentProjectIdProvider))
      .map((entries) => entries.map(_fromDataModel).toList());
});

/// Provider for the glossary repository
final glossaryRepositoryProvider = Provider<GlossaryRepository>((ref) {
  final database = ref.watch(databaseProvider);
  return GlossaryRepository(database: database);
});

/// State notifier for managing glossary operations
final glossaryManagerProvider =
    StateNotifierProvider<GlossaryManager, AsyncValue<void>>((ref) {
  return GlossaryManager(ref: ref);
});

/// Changes the open project's glossary. A run that must keep writing to
/// the project it started in passes that project's id.
class GlossaryManager extends StateNotifier<AsyncValue<void>> {
  final Ref ref;

  int? get _project => ref.read(currentProjectIdProvider);

  GlossaryManager({required this.ref}) : super(const AsyncValue.data(null));

  /// Adds an entry to the project's glossary. A project holds a term only
  /// once: adding one it already has changes that entry.
  Future<void> addEntry(GlossaryEntry entry, {int? projectId}) async {
    state = const AsyncValue.loading();

    try {
      final dao = ref.read(glossaryDaoProvider);
      final project = projectId ?? _project;
      final existing = entry.isSystem || entry.term.isEmpty
          ? null
          : (await dao.getProjectUserEntries(
              project,
            )).where((e) => e.term == entry.term).firstOrNull;

      await dao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          id: existing == null
              ? const drift.Value.absent()
              : drift.Value(existing.id),
          term: entry.term,
          preferredEn: entry.preferredEnglish,
          notes: drift.Value(entry.notes),
          priority: drift.Value(entry.priority),
          aliases: entry.aliases,
          lastSeenChapter: drift.Value(entry.lastSeenChapter),
          isSystem: drift.Value(entry.isSystem),
          updatedAt: entry.updatedAt,
          projectId: entry.isSystem
              ? const drift.Value(null)
              : drift.Value(project),
        ),
      );

      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
      rethrow;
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
      rethrow;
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
      rethrow;
    }
  }

  /// Import glossary from YAML file
  Future<void> importFromYaml(String yamlPath, {int? projectId}) async {
    state = const AsyncValue.loading();

    try {
      final repository = ref.read(glossaryRepositoryProvider);
      await repository.importFromYaml(
        yamlPath,
        projectId: projectId ?? _project,
      );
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
      await repository.exportToYaml(yamlPath, projectId: _project);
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
      await dao.deleteProjectUserEntries(_project);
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
    notes: data.notes,
    priority: data.priority,
    aliases: data.aliases,
    lastSeenChapter: data.lastSeenChapter,
    isSystem: data.isSystem,
    updatedAt: data.updatedAt,
  );
}
