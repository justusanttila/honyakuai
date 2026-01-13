import '../db/app_database.dart';
import '../models/glossary.dart' as glossary_models;

class GlossaryManager {
  final AppDatabase db;

  GlossaryManager({required this.db});

  /// Search glossary entries by term (case-insensitive)
  Future<List<glossary_models.GlossaryEntry>> searchEntries(String query) async {
    if (query.isEmpty) return getAllEntries();

    final results = await db.getAllGlossary();
    return results
        .where((e) =>
          e.term.toLowerCase().contains(query.toLowerCase()) ||
          e.preferredEn.toLowerCase().contains(query.toLowerCase()))
        .map((r) => glossary_models.GlossaryEntry(
          term: r.term,
          preferredEnglish: r.preferredEn,
          reading: r.reading,
          partOfSpeech: r.pos,
          notes: r.notes,
          priority: r.priority,
          aliases: r.aliases,
          lastSeenChapter: r.lastSeenChapter,
        ))
        .toList();
  }

  /// Get all entries filtered by part-of-speech
  Future<List<glossary_models.GlossaryEntry>> getEntriesByPOS(String? pos) async {
    final results = await db.getAllGlossary();
    final filtered = results.where((e) => e.pos == pos).toList();

    return filtered
        .map((r) => glossary_models.GlossaryEntry(
          term: r.term,
          preferredEnglish: r.preferredEn,
          reading: r.reading,
          partOfSpeech: r.pos,
          notes: r.notes,
          priority: r.priority,
          aliases: r.aliases,
          lastSeenChapter: r.lastSeenChapter,
        ))
        .toList();
  }

  /// Get all entries
  Future<List<glossary_models.GlossaryEntry>> getAllEntries() async {
    final results = await db.getAllGlossary();
    return results
        .where((r) => !r.isSystem)
        .map((r) => glossary_models.GlossaryEntry(
          term: r.term,
          preferredEnglish: r.preferredEn,
          reading: r.reading,
          partOfSpeech: r.pos,
          notes: r.notes,
          priority: r.priority,
          aliases: r.aliases,
          lastSeenChapter: r.lastSeenChapter,
        ))
        .toList();
  }

  /// Update an entry's English translation
  Future<void> updateTranslation(String term, String newEnglish) async {
    final existing = await db.getAllGlossary();
    final entry = existing.where((e) => e.term == term).firstOrNull;

    if (entry != null) {
      entry.preferredEn = newEnglish;
      entry.updatedAt = DateTime.now();
      await db.upsertGlossaryEntry(entry);
    }
  }

  /// Update entry notes
  Future<void> updateNotes(String term, String notes) async {
    final existing = await db.getAllGlossary();
    final entry = existing.where((e) => e.term == term).firstOrNull;

    if (entry != null) {
      entry.notes = notes.isEmpty ? null : notes;
      entry.updatedAt = DateTime.now();
      await db.upsertGlossaryEntry(entry);
    }
  }

  /// Update priority
  Future<void> setPriority(String term, int priority) async {
    final existing = await db.getAllGlossary();
    final entry = existing.where((e) => e.term == term).firstOrNull;

    if (entry != null) {
      entry.priority = priority;
      entry.updatedAt = DateTime.now();
      await db.upsertGlossaryEntry(entry);
    }
  }

  /// Delete an entry (user entries only, not system)
  Future<bool> deleteEntry(String term) async {
    final existing = await db.getAllGlossary();
    final entry = existing.where((e) => e.term == term).firstOrNull;

    if (entry != null && !entry.isSystem) {
      await db.deleteGlossaryEntry(term);
      return true;
    }
    return false;
  }

  /// Get statistics
  Future<Map<String, dynamic>> getStats() async {
    final all = await db.getAllGlossary();
    final users = all.where((e) => !e.isSystem).toList();
    
    final posCounts = <String?, int>{};
    for (final entry in users) {
      final pos = entry.pos ?? 'unknown';
      posCounts[pos] = (posCounts[pos] ?? 0) + 1;
    }
    
    return {
      'total_entries': users.length,
      'system_entries': all.where((e) => e.isSystem).length,
      'by_pos': posCounts,
      'avg_priority': users.isEmpty ? 0.0 : users.map((e) => e.priority).reduce((a, b) => a + b) / users.length,
    };
  }
}
