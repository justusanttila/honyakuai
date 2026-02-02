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

  /// Import glossary entries from YAML file
  Future<void> importFromYaml(String yamlPath) async {
    final file = File(yamlPath);
    if (!await file.exists()) {
      throw Exception('YAML file not found: $yamlPath');
    }

    final content = await file.readAsString();
    final bundle = yaml.parse(content);

    // Get existing terms to avoid duplicates
    final existingEntries = await database.glossaryDao.getAllEntries();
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
            reading: drift.Value(entry.reading),
            pos: drift.Value(entry.partOfSpeech),
            notes: drift.Value(entry.notes),
            priority: drift.Value(entry.priority),
            aliases: List<String>.from(entry.aliases),
            lastSeenChapter: drift.Value(entry.lastSeenChapter),
            isSystem: drift.Value(entry.isSystem),
            updatedAt: entry.updatedAt,
          ),
        )
        .toList();

    await database.glossaryDao.batchInsertEntries(companions);
  }

  /// Export glossary entries to YAML file
  Future<void> exportToYaml(String yamlPath) async {
    // Get all user entries (exclude system entries)
    final dbEntries = await database.glossaryDao.getUserEntries();

    // Convert Drift entries to model entries
    final entries = dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            reading: dbEntry.reading,
            partOfSpeech: dbEntry.pos,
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

  /// Fetch all glossary entries
  Future<List<GlossaryEntry>> fetchGlossary() async {
    final dbEntries = await database.glossaryDao.getAllEntries();

    return dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            reading: dbEntry.reading,
            partOfSpeech: dbEntry.pos,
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
  Future<List<GlossaryEntry>> fetchGlossaryByPriority() async {
    final dbEntries = await database.glossaryDao.getEntriesByPriority();

    return dbEntries
        .map(
          (dbEntry) => GlossaryEntry(
            term: dbEntry.term,
            preferredEnglish: dbEntry.preferredEn,
            reading: dbEntry.reading,
            partOfSpeech: dbEntry.pos,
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
