import 'dart:io';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import '../constants/honorifics.dart' as honorifics;

part 'app_database.g.dart';

@HiveType(typeId: 0)
class GlossaryEntry {
  GlossaryEntry({
    required this.term,
    required this.preferredEn,
    required this.aliases,
    required this.updatedAt,
    this.reading,
    this.pos,
    this.notes,
    this.priority = 0,
    this.lastSeenChapter,
    this.isSystem = false,
  });

  @HiveField(0)
  late String term;

  @HiveField(1)
  String? reading;

  @HiveField(2)
  String? pos;

  @HiveField(3)
  late String preferredEn;

  @HiveField(4)
  String? notes;

  @HiveField(5)
  int priority = 0;

  @HiveField(6)
  late List<String> aliases;

  @HiveField(7)
  String? lastSeenChapter;

  @HiveField(8)
  late DateTime updatedAt;

  @HiveField(9)
  bool isSystem = false;

  GlossaryEntry copyWith({
    String? term,
    String? reading,
    String? pos,
    String? preferredEn,
    String? notes,
    int? priority,
    List<String>? aliases,
    String? lastSeenChapter,
    DateTime? updatedAt,
    bool? isSystem,
  }) {
    return GlossaryEntry(
      term: term ?? this.term,
      reading: reading ?? this.reading,
      pos: pos ?? this.pos,
      preferredEn: preferredEn ?? this.preferredEn,
      notes: notes ?? this.notes,
      priority: priority ?? this.priority,
      aliases: aliases ?? this.aliases,
      lastSeenChapter: lastSeenChapter ?? this.lastSeenChapter,
      updatedAt: updatedAt ?? this.updatedAt,
      isSystem: isSystem ?? this.isSystem,
    );
  }
}

@HiveType(typeId: 1)
class ChapterSummary {
  ChapterSummary({
    required this.chapterId,
    required this.title,
    required this.summary,
    required this.updatedAt,
  });

  @HiveField(0)
  late String chapterId;

  @HiveField(1)
  late String title;

  @HiveField(2)
  late String summary;

  @HiveField(3)
  late DateTime updatedAt;
}

@HiveType(typeId: 2)
class BookMetadata {
  BookMetadata({
    required this.title,
    required this.author,
    required this.updatedAt,
    this.overallSummary = '',
    this.translatedTitles = const {},
    this.translatedTitle,
    this.translatedAuthor,
  });

  @HiveField(0)
  late String title;

  @HiveField(1)
  late String author;

  @HiveField(2)
  String overallSummary = '';

  @HiveField(3)
  late DateTime updatedAt;

  @HiveField(4)
  Map<String, String> translatedTitles;

  @HiveField(5)
  String? translatedTitle;

  @HiveField(6)
  String? translatedAuthor;
}

@HiveType(typeId: 3)
class TranslatedChapter {
  TranslatedChapter({
    required this.chapterId,
    required this.chapterIndex,
    required this.originalTitle,
    required this.translatedHtml,
    required this.footnotes,
    required this.imageRefs,
    required this.translatedAt,
    this.pageType = 'chapter',
    this.translatedTitle,
    this.sourceHref,
    this.originalFilename,
  });

  @HiveField(0)
  late String chapterId;

  @HiveField(1)
  late int chapterIndex;

  @HiveField(2)
  late String originalTitle;

  @HiveField(3)
  late String? translatedTitle;

  @HiveField(4)
  late String translatedHtml;

  @HiveField(5)
  late String footnotes;

  @HiveField(6)
  late List<String> imageRefs;

  @HiveField(7)
  late DateTime translatedAt;

  @HiveField(8)
  String pageType = 'chapter';

  @HiveField(9)
  String? sourceHref;

  @HiveField(10)
  String? originalFilename;
}

class AppDatabase {
  static const String _glossaryBox = 'glossary';
  static const String _chaptersBox = 'chapters';
  static const String _metadataBox = 'metadata';
  static const String _translatedChaptersBox = 'translated_chapters';

  Box<GlossaryEntry>? _glossaryBoxInstance;
  Box<ChapterSummary>? _chaptersBoxInstance;
  Box<BookMetadata>? _metadataBoxInstance;
  Box<TranslatedChapter>? _translatedChaptersBoxInstance;

  Future<void> initialize() async {
    String hivePath = '';
    // Resolve a writable directory with fallbacks to avoid init failures.
    try {
      hivePath = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      try {
        hivePath = (await getApplicationDocumentsDirectory()).path;
      } catch (_) {
        try {
          final home = Platform.environment['HOME'];
          if (home != null && home.isNotEmpty) {
            hivePath = Directory('$home/.ai_novel_translator').path;
            await Directory(hivePath).create(recursive: true);
          }
        } catch (_) {}
      }
    }
    if (hivePath.isEmpty) {
      final tempDir = await Directory.systemTemp.createTemp('ai_novel_translator_');
      hivePath = tempDir.path;
    }

    print('Hive initializing at: $hivePath');
    Hive.init(hivePath);

    // Register adapters (idempotent)
    if (!Hive.isAdapterRegistered(0)) Hive.registerAdapter(GlossaryEntryAdapter());
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(ChapterSummaryAdapter());
    if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(BookMetadataAdapter());
    if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(TranslatedChapterAdapter());

    _glossaryBoxInstance = await Hive.openBox<GlossaryEntry>(_glossaryBox);
    _chaptersBoxInstance = await Hive.openBox<ChapterSummary>(_chaptersBox);
    _metadataBoxInstance = await Hive.openBox<BookMetadata>(_metadataBox);
    _translatedChaptersBoxInstance = await Hive.openBox<TranslatedChapter>(_translatedChaptersBox);

    // Handle schema migration for TranslatedChapter (field indices changed)
    try {
      // Try to read first entry to detect schema incompatibility
      if (_translatedChaptersBoxInstance!.isNotEmpty) {
        _translatedChaptersBoxInstance!.values.first;
      }
    } catch (e) {
      // Schema incompatibility detected, delete and recreate the box
      print('Schema incompatibility detected in translated chapters: $e');
      await Hive.deleteBoxFromDisk(_translatedChaptersBox);
      _translatedChaptersBoxInstance = await Hive.openBox<TranslatedChapter>(_translatedChaptersBox);
      print('Recreated translated chapters box with new schema');
    }

    await _seedSystemHonorific();
  }

  Future<void> _seedSystemHonorific() async {
    if (_glossaryBoxInstance == null) return;

    final existing = _glossaryBoxInstance!.values.where((e) => e.isSystem).toList();
    if (existing.isEmpty) {
      final systemEntries = honorifics.buildSystemHonorificEntries();
      for (final entry in systemEntries) {
        await _glossaryBoxInstance!.add(entry);
      }
    }
  }

  // Glossary operations
  Future<int> upsertGlossaryEntry(GlossaryEntry entry) async {
    if (_glossaryBoxInstance == null) return -1;

    // Check if entry already exists
    // For entries with term: match by term only
    // For English-only entries (term is empty): match by both term AND preferredEn
    final existingKey = _glossaryBoxInstance!.keys.firstWhere(
      (key) {
        final existing = _glossaryBoxInstance!.get(key);
        if (existing == null) return false;
        
        // If term is non-empty, match by term only
        if (entry.term.isNotEmpty) {
          return existing.term == entry.term;
        }
        
        // For English-only entries (term is empty), match by both term AND preferredEn
        return existing.term == entry.term && existing.preferredEn == entry.preferredEn;
      },
      orElse: () => null,
    );

    if (existingKey != null) {
      await _glossaryBoxInstance!.put(existingKey, entry);
      return existingKey;
    } else {
      return await _glossaryBoxInstance!.add(entry);
    }
  }

  Future<List<GlossaryEntry>> getAllGlossary() async {
    if (_glossaryBoxInstance == null) return [];

    final entries = _glossaryBoxInstance!.values.toList();
    entries.sort((a, b) {
      if (a.priority != b.priority) return b.priority.compareTo(a.priority);
      return a.term.compareTo(b.term);
    });
    return entries;
  }

  Future<void> replaceGlossary(List<GlossaryEntry> entries) async {
    if (_glossaryBoxInstance == null) return;

    await _glossaryBoxInstance!.clear();
    for (final entry in entries) {
      await _glossaryBoxInstance!.add(entry);
    }
  }

  Future<void> deleteGlossaryEntry(String term, {String? preferredEn}) async {
    if (_glossaryBoxInstance == null) return;

    // For entries with a term, delete by term alone
    // For English-only entries (term is empty), also check preferredEn for unique match
    final keyToDelete = _glossaryBoxInstance!.keys.firstWhere(
      (key) {
        final entry = _glossaryBoxInstance!.get(key);
        if (entry == null) return false;
        
        // If term is non-empty, match by term only
        if (term.isNotEmpty) {
          return entry.term == term;
        }
        
        // For English-only entries (term is empty), match by both term AND preferredEn
        if (preferredEn != null) {
          return entry.term == term && entry.preferredEn == preferredEn;
        }
        
        return entry.term == term;
      },
      orElse: () => null,
    );

    if (keyToDelete != null) {
      await _glossaryBoxInstance!.delete(keyToDelete);
    }
  }

  // Summaries
  Future<void> upsertChapterSummary(ChapterSummary summary) async {
    if (_chaptersBoxInstance == null) return;

    final existingKey = _chaptersBoxInstance!.keys.firstWhere(
      (key) => _chaptersBoxInstance!.get(key)?.chapterId == summary.chapterId,
      orElse: () => null,
    );

    if (existingKey != null) {
      await _chaptersBoxInstance!.put(existingKey, summary);
    } else {
      await _chaptersBoxInstance!.add(summary);
    }
  }

  Future<List<ChapterSummary>> getChapterSummaries() async {
    if (_chaptersBoxInstance == null) return [];

    final summaries = _chaptersBoxInstance!.values.toList();
    summaries.sort((a, b) => a.chapterId.compareTo(b.chapterId));
    return summaries;
  }

  Future<void> clearChapterSummaries() async {
    if (_chaptersBoxInstance == null) return;
    await _chaptersBoxInstance!.clear();
  }

  // Book meta
  Future<void> setBookMeta(BookMetadata meta) async {
    if (_metadataBoxInstance == null) return;

    await _metadataBoxInstance!.clear();
    await _metadataBoxInstance!.add(meta);
  }

  Future<BookMetadata?> getBookMeta() async {
    if (_metadataBoxInstance == null) return null;

    return _metadataBoxInstance!.values.firstOrNull;
  }

  Future<void> clearBookMeta() async {
    if (_metadataBoxInstance == null) return;
    await _metadataBoxInstance!.clear();
  }

  // Translated chapters operations
  Future<void> upsertTranslatedChapter(TranslatedChapter chapter) async {
    if (_translatedChaptersBoxInstance == null) return;

    final existingKey = _translatedChaptersBoxInstance!.keys.firstWhere(
      (key) => _translatedChaptersBoxInstance!.get(key)?.chapterId == chapter.chapterId,
      orElse: () => null,
    );

    if (existingKey != null) {
      await _translatedChaptersBoxInstance!.put(existingKey, chapter);
    } else {
      await _translatedChaptersBoxInstance!.add(chapter);
    }
  }

  Future<List<TranslatedChapter>> getAllTranslatedChapters() async {
    if (_translatedChaptersBoxInstance == null) return [];

    final chapters = _translatedChaptersBoxInstance!.values.toList();
    chapters.sort((a, b) => a.chapterIndex.compareTo(b.chapterIndex));
    return chapters;
  }

  Future<TranslatedChapter?> getTranslatedChapter(String chapterId) async {
    if (_translatedChaptersBoxInstance == null) return null;

    try {
      return _translatedChaptersBoxInstance!.values.firstWhere(
        (chapter) => chapter.chapterId == chapterId,
      );
    } catch (e) {
      return null;
    }
  }

  Future<void> clearTranslatedChapters() async {
    if (_translatedChaptersBoxInstance == null) return;

    await _translatedChaptersBoxInstance!.clear();
  }

  Future<void> deleteTranslatedChapter(String chapterId) async {
    if (_translatedChaptersBoxInstance == null) return;

    final key = _translatedChaptersBoxInstance!.keys.firstWhere(
      (key) => _translatedChaptersBoxInstance!.get(key)?.chapterId == chapterId,
      orElse: () => null,
    );

    if (key != null) {
      await _translatedChaptersBoxInstance!.delete(key);
    }
  }

  Future<void> deleteChapterSummary(String chapterId) async {
    if (_chaptersBoxInstance == null) return;

    final key = _chaptersBoxInstance!.keys.firstWhere(
      (key) => _chaptersBoxInstance!.get(key)?.chapterId == chapterId,
      orElse: () => null,
    );

    if (key != null) {
      await _chaptersBoxInstance!.delete(key);
    }
  }

  Future<void> clearGlossary() async {
    if (_glossaryBoxInstance == null) return;

    final keysToDelete = <dynamic>[];
    for (final key in _glossaryBoxInstance!.keys) {
      final entry = _glossaryBoxInstance!.get(key);
      if (entry != null && !entry.isSystem) {
        keysToDelete.add(key);
      }
    }
    await _glossaryBoxInstance!.deleteAll(keysToDelete);
  }

  Future<void> close() async {
    await _glossaryBoxInstance?.close();
    await _chaptersBoxInstance?.close();
    await _metadataBoxInstance?.close();
    await _translatedChaptersBoxInstance?.close();
  }
}