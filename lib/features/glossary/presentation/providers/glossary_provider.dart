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
      .map((entries) => entries.map(GlossaryRepository.entryOf).toList());
});

/// The open project's own entries, without the built-in honorifics.
final userGlossaryEntriesProvider = StreamProvider<List<GlossaryEntry>>((ref) {
  final dao = ref.watch(glossaryDaoProvider);
  return dao
      .watchProjectUserEntries(ref.watch(currentProjectIdProvider))
      .map((entries) => entries.map(GlossaryRepository.entryOf).toList());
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

/// The glossary has an entry for a term already.
class TermTaken implements Exception {
  const TermTaken(this.term);

  final String term;

  @override
  String toString() => 'The glossary already has an entry for $term';
}

/// Changes the open project's glossary. A run that must keep writing to
/// the project it started in passes that project's id.
class GlossaryManager extends StateNotifier<AsyncValue<void>> {
  final Ref ref;

  int? get _project => ref.read(currentProjectIdProvider);

  GlossaryManager({required this.ref}) : super(const AsyncValue.data(null));

  /// Adds an entry to the project's glossary. A project holds a term only
  /// once: adding one it already has changes that entry. Returns the
  /// entry's id.
  Future<int> addEntry(GlossaryEntry entry, {int? projectId}) async {
    state = const AsyncValue.loading();

    try {
      final dao = ref.read(glossaryDaoProvider);
      final project = projectId ?? _project;
      final existing = entry.isSystem || entry.term.isEmpty
          ? null
          : (await dao.getProjectUserEntries(
              project,
            )).where((e) => e.term == entry.term).firstOrNull;

      final id = await dao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          id: existing == null
              ? const drift.Value.absent()
              : drift.Value(existing.id),
          term: entry.term,
          preferredEn: entry.preferredEnglish,
          notes: drift.Value(entry.notes),
          priority: drift.Value(entry.priority),
          aliases: entry.aliases,
          reading: drift.Value(entry.reading),
          gender: drift.Value(entry.gender),
          isSystem: drift.Value(entry.isSystem),
          updatedAt: entry.updatedAt,
          projectId: entry.isSystem
              ? const drift.Value(null)
              : drift.Value(project),
        ),
      );

      state = const AsyncValue.data(null);
      return existing?.id ?? id;
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
      rethrow;
    }
  }

  /// Changes an entry. Throws [TermTaken] when another of the project's
  /// entries has the term it is given.
  Future<void> updateEntry(int id, GlossaryEntry entry) async {
    state = const AsyncValue.loading();

    try {
      final dao = ref.read(glossaryDaoProvider);
      if (entry.term.isNotEmpty && !entry.isSystem) {
        // A run changes entries of the project it is in, open or not.
        final before = await dao.getEntry(id);
        final own = await dao.getProjectUserEntries(before?.projectId);
        // A project that has a term twice already can still be mended.
        if (before?.term != entry.term &&
            own.any((e) => e.id != id && e.term == entry.term)) {
          throw TermTaken(entry.term);
        }
      }

      await dao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          id: drift.Value(id),
          term: entry.term,
          preferredEn: entry.preferredEnglish,
          notes: drift.Value(entry.notes),
          priority: drift.Value(entry.priority),
          aliases: entry.aliases,
          reading: drift.Value(entry.reading),
          gender: drift.Value(entry.gender),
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

  /// Adds a YAML file's terms to the project's glossary, and returns how many
  /// were new.
  Future<int> importFromYaml(String yamlPath, {int? projectId}) async {
    state = const AsyncValue.loading();

    try {
      final repository = ref.read(glossaryRepositoryProvider);
      final added = await repository.importFromYaml(
        yamlPath,
        projectId: projectId ?? _project,
      );
      state = const AsyncValue.data(null);
      return added;
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
      rethrow;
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
      rethrow;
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
