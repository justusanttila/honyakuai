import 'dart:io';
import '../../../../core/database/app_database.dart';
import '../models/glossary.dart';
import '../../domain/services/glossary_yaml.dart';
import 'package:drift/drift.dart' as drift;

class GlossaryRepository {
  final AppDatabase database;
  final GlossaryYaml yaml;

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
            lastSeenChapter: drift.Value(entry.lastSeenChapter),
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
    final entries = dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            notes: dbEntry.notes,
            priority: dbEntry.priority,
            aliases: dbEntry.aliases,
            lastSeenChapter: dbEntry.lastSeenChapter,
            isSystem: dbEntry.isSystem,
            updatedAt: dbEntry.updatedAt,
          ),
        )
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

  /// A project's glossary: its own entries and the built-in honorifics.
  Future<List<GlossaryEntry>> fetchGlossary({int? projectId}) async {
    final dbEntries = await database.glossaryDao.getProjectEntries(projectId);

    return dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            id: dbEntry.id,
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            notes: dbEntry.notes,
            priority: dbEntry.priority,
            aliases: dbEntry.aliases,
            lastSeenChapter: dbEntry.lastSeenChapter,
            isSystem: dbEntry.isSystem,
            updatedAt: dbEntry.updatedAt,
          ),
        )
        .toList();
  }

  /// Fetch glossary entries ordered by priority
  Future<List<GlossaryEntry>> fetchGlossaryByPriority({int? projectId}) async {
    final dbEntries = await database.glossaryDao.getProjectEntriesByPriority(
      projectId,
    );

    return dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            notes: dbEntry.notes,
            priority: dbEntry.priority,
            aliases: dbEntry.aliases,
            lastSeenChapter: dbEntry.lastSeenChapter,
            isSystem: dbEntry.isSystem,
            updatedAt: dbEntry.updatedAt,
          ),
        )
        .toList();
  }
}
