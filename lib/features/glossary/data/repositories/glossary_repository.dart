import 'dart:io';
import '../../../../core/language/honorifics.dart';
import '../../../../core/database/app_database.dart';
import '../models/glossary.dart';
import '../../domain/services/glossary_yaml.dart';
import 'package:drift/drift.dart' as drift;

class GlossaryRepository {
  final AppDatabase database;
  final GlossaryYaml yaml;

  /// A stored entry as the app uses it.
  static GlossaryEntry entryOf(GlossaryEntryData data) => GlossaryEntry(
    id: data.id,
    term: data.term,
    preferredEnglish: data.preferredEn,
    reading: data.reading,
    gender: GlossaryEntry.genderOf(data.gender),
    notes: data.notes,
    priority: data.priority,
    aliases: data.aliases,
    isSystem: data.isSystem,
    updatedAt: data.updatedAt,
  );

  GlossaryRepository({
    required this.database,
    GlossaryYaml? yaml,
  }) : yaml = yaml ?? const GlossaryYaml();

  /// Adds the entries of a YAML file to a project's glossary. Terms the
  /// project already has are left as they are.
  Future<void> importFromYaml(String yamlPath, {int? projectId}) async {
    final file = File(yamlPath);
    if (!await file.exists()) {
      throw Exception('YAML file not found: $yamlPath');
    }

    final content = await file.readAsString();
    final bundle = yaml.parse(content);

    // Get existing terms to avoid duplicates
    final existingEntries = await database.glossaryDao.getProjectEntries(
      projectId,
    );
    final existingTerms = existingEntries.map((e) => e.term).toSet();

    // Filter out entries with terms that already exist
    final newEntries = bundle.entries
        .where((entry) => !existingTerms.contains(entry.term))
        .toList();

    // Convert entries to Drift companions and insert
    final companions = newEntries
        .map(
          (entry) => GlossaryEntriesCompanion.insert(
            term: entry.term,
            preferredEn: entry.preferredEnglish,
            notes: drift.Value(entry.notes),
            priority: drift.Value(entry.priority),
            aliases: List<String>.from(entry.aliases),
            reading: drift.Value(entry.reading),
            gender: drift.Value(entry.gender),
            // A file can't add to the honorifics every project shares.
            isSystem: const drift.Value(false),
            updatedAt: entry.updatedAt,
            projectId: drift.Value(projectId),
          ),
        )
        .toList();

    await database.glossaryDao.batchInsertEntries(companions);
  }

  /// Writes a project's own entries (not the built-in honorifics) to a
  /// YAML file.
  Future<void> exportToYaml(String yamlPath, {int? projectId}) async {
    final dbEntries = await database.glossaryDao.getProjectUserEntries(
      projectId,
    );

    // Convert Drift entries to model entries
    final entries = dbEntries.map(entryOf)
        .toList();

    final yamlMap = yaml.toYamlMap(
      title: 'Exported Glossary',
      author: 'Unknown',
      summary: const BookSummary(),
      entries: entries,
    );

    final yamlContent = yaml.encode(yamlMap);
    final file = File(yamlPath);
    await file.writeAsString(yamlContent);
  }

  /// A project's glossary: its own entries and the built-in honorifics,
  /// which only say how to keep them, so a project that drops honorifics
  /// goes without.
  Future<List<GlossaryEntry>> fetchGlossary({int? projectId}) async {
    final dbEntries = await database.glossaryDao.getProjectEntries(projectId);
    final project = projectId == null
        ? null
        : await database.projectsDao.getProject(projectId);
    final drops = Honorifics.of(project?.honorifics) == Honorifics.drop;

    return [
      for (final entry in dbEntries)
        if (!(drops && entry.isSystem)) entryOf(entry),
    ];
  }

  /// Fetch glossary entries ordered by priority
  Future<List<GlossaryEntry>> fetchGlossaryByPriority({int? projectId}) async {
    final dbEntries = await database.glossaryDao.getProjectEntriesByPriority(
      projectId,
    );

    return dbEntries.map(entryOf)
        .toList();
  }
}
