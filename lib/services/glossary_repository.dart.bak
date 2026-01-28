import '../db/app_database.dart';
import '../models/glossary.dart' as models;
import 'glossary_yaml.dart';

class GlossaryRepository {
  final AppDatabase db;
  final GlossaryYaml yaml;
  final List<models.BookHistory> _sourceBooks = [];

  GlossaryRepository({required this.db, required this.yaml});

  List<models.BookHistory> get sourceBooks => List.unmodifiable(_sourceBooks);

  void addSourceBook(models.BookHistory book) {
    _sourceBooks.add(book);
  }

  Future<void> importYaml(String content) async {
    final bundle = yaml.parse(content);
    final entries = bundle.entries
        .map(
          (e) => GlossaryEntry(
            term: e.term,
            reading: e.reading,
            pos: e.partOfSpeech,
            preferredEn: e.preferredEnglish,
            notes: e.notes,
            priority: e.priority,
            aliases: e.aliases,
            lastSeenChapter: e.lastSeenChapter,
            isSystem: false,
            updatedAt: DateTime.now(),
          ),
        )
        .toList();

    // Use upsert instead of replace to preserve system entries
    for (final entry in entries) {
      await db.upsertGlossaryEntry(entry);
    }

    await db.setBookMeta(BookMetadata(
      title: bundle.title,
      author: bundle.author,
      overallSummary: bundle.summary.overall,
      updatedAt: DateTime.now(),
    ));

    // Store source books metadata for reference
    _sourceBooks.addAll(bundle.sourceBooks);

    for (final chapter in bundle.summary.chapters) {
      await db.upsertChapterSummary(ChapterSummary(
        chapterId: chapter.chapterId,
        title: chapter.title,
        summary: chapter.summary,
        updatedAt: DateTime.now(),
      ));
    }
  }

  Future<String> exportYaml() async {
    final meta = await db.getBookMeta();
    final summaries = await db.getChapterSummaries();
    final glossaryRows = await db.getAllGlossary();

    if (meta == null) {
      throw Exception('No translated book metadata found. Translate a book before exporting YAML.');
    }

    // Filter out system honorifics from export
    final userEntries = glossaryRows.where((r) => !r.isSystem).toList();

    final summary = models.BookSummary(
      overall: meta.overallSummary,
      chapters: summaries
          .map((s) => models.ChapterSummary(
                chapterId: s.chapterId, 
                title: s.title, 
                summary: s.summary
              ))
          .toList(),
    );

    final entries = userEntries
        .map(
          (r) => models.GlossaryEntry(
            term: r.term,
            preferredEnglish: r.preferredEn,
            reading: r.reading,
            partOfSpeech: r.pos,
            notes: r.notes,
            priority: r.priority,
            aliases: r.aliases,
            lastSeenChapter: r.lastSeenChapter,
          ),
        )
        .toList();

    // Create book history entry for current book
    final currentBook = models.BookHistory(
      title: meta.title,
      author: meta.author,
      translatedAt: DateTime.now().toIso8601String(),
      chapterCount: summaries.length,
    );

    // Combine all source books (current + any previously tracked)
    final allSourceBooks = <models.BookHistory>[];
    allSourceBooks.add(currentBook);
    allSourceBooks.addAll(_sourceBooks);

    final yamlMap = yaml.toYamlMap(
      title: meta.title,
      author: meta.author,
      summary: summary,
      entries: entries,
      sourceBooks: allSourceBooks,
    );

    return yaml.encode(yamlMap);
  }

  Future<List<models.GlossaryEntry>> fetchGlossary() async {
    final rows = await db.getAllGlossary();
    // Return all including system honorifics for use in translation
    return rows
        .map(
          (r) => models.GlossaryEntry(
            term: r.term,
            preferredEnglish: r.preferredEn,
            reading: r.reading,
            partOfSpeech: r.pos,
            notes: r.notes,
            priority: r.priority,
            aliases: r.aliases,
            lastSeenChapter: r.lastSeenChapter,
          ),
        )
        .toList();
  }

  Future<List<models.GlossaryEntry>> fetchUserGlossary() async {
    final rows = await db.getAllGlossary();
    // Return only user-added entries (not system honorifics)
    final userRows = rows.where((r) => !r.isSystem).toList();
    return userRows
        .map(
          (r) => models.GlossaryEntry(
            term: r.term,
            preferredEnglish: r.preferredEn,
            reading: r.reading,
            partOfSpeech: r.pos,
            notes: r.notes,
            priority: r.priority,
            aliases: r.aliases,
            lastSeenChapter: r.lastSeenChapter,
          ),
        )
        .toList();
  }
}
