class GlossaryEntry {
  final int? id; // Database ID (null for new entries)
  final String term;
  final String? reading;
  final String? partOfSpeech;
  final String preferredEnglish;
  final String? notes;
  final int priority;
  final List<String> aliases;
  /// `male` or `female` for a person the book calls so.
  final String? gender;
  final bool isSystem;
  final DateTime updatedAt;

  GlossaryEntry({
    this.id,
    required this.term,
    required this.preferredEnglish,
    this.reading,
    this.partOfSpeech,
    this.notes,
    this.priority = 0,
    this.aliases = const [],
    this.gender,
    this.isSystem = false,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  /// [value] as a gender the glossary keeps, or null.
  static String? genderOf(Object? value) =>
      switch ('${value ?? ''}'.trim().toLowerCase()) {
        'male' || 'm' || 'man' || 'boy' => 'male',
        'female' || 'f' || 'woman' || 'girl' => 'female',
        _ => null,
      };

  GlossaryEntry copyWith({
    String? term,
    String? preferredEnglish,
    String? Function()? reading,
    String? Function()? gender,
    String? Function()? notes,
    int? priority,
  }) => GlossaryEntry(
    id: id,
    term: term ?? this.term,
    preferredEnglish: preferredEnglish ?? this.preferredEnglish,
    reading: reading == null ? this.reading : reading(),
    gender: gender == null ? this.gender : gender(),
    partOfSpeech: partOfSpeech,
    notes: notes == null ? this.notes : notes(),
    priority: priority ?? this.priority,
    aliases: aliases,
    isSystem: isSystem,
  );

  Map<String, dynamic> toMap() {
    return {
      'term': term,
      if (reading != null) 'reading': reading,
      if (partOfSpeech != null) 'pos': partOfSpeech,
      'preferred_en': preferredEnglish,
      if (notes != null) 'notes': notes,
      'priority': priority,
      if (aliases.isNotEmpty) 'aliases': aliases,
      if (gender != null) 'gender': gender,
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory GlossaryEntry.fromMap(Map<String, dynamic> map) {
    final term = map['term'] as String?;
    final preferredEnglish = map['preferred_en'] as String?;

    // For English-only entries, term can be empty but preferredEnglish is required
    // For regular entries, both should be present
    if (preferredEnglish == null || preferredEnglish.isEmpty) {
      throw const FormatException('GlossaryEntry must have preferred_en');
    }

    return GlossaryEntry(
      term: term ?? '', // Empty string for English-only entries
      reading: map['reading'] as String?,
      partOfSpeech: map['pos'] as String?,
      preferredEnglish: preferredEnglish,
      notes: map['notes'] as String?,
      priority: map['priority'] is int
          ? map['priority'] as int
          : int.tryParse('${map['priority']}') ?? 0,
      aliases: (map['aliases'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      gender: genderOf(map['gender']),
      isSystem: map['is_system'] as bool? ?? false,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : DateTime.now(),
    );
  }
}

class BookSummary {
  final String overall;
  final List<ChapterSummary> chapters;

  const BookSummary({this.overall = '', this.chapters = const []});

  Map<String, dynamic> toMap() => {
        'overall': overall,
        'chapters': chapters.map((c) => c.toMap()).toList(),
      };

  factory BookSummary.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const BookSummary();
    return BookSummary(
      overall: map['overall'] as String? ?? '',
      chapters: (map['chapters'] as List?)
              ?.map((c) => ChapterSummary.fromMap(_yamlToMap(c)))
              .toList() ??
          const [],
    );
  }

  static Map<String, dynamic> _yamlToMap(dynamic yaml) {
    if (yaml is Map) {
      return Map<String, dynamic>.fromEntries(
        yaml.entries.map((e) => MapEntry(e.key.toString(), e.value)),
      );
    }
    return {};
  }
}

class ChapterSummary {
  final String chapterId;
  final String title;
  final String summary;

  const ChapterSummary({
    required this.chapterId,
    required this.title,
    required this.summary,
  });

  Map<String, dynamic> toMap() => {
        'chapter_id': chapterId,
        'title': title,
        'summary': summary,
      };

  factory ChapterSummary.fromMap(Map<String, dynamic> map) {
    return ChapterSummary(
      chapterId: map['chapter_id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      summary: map['summary'] as String? ?? '',
    );
  }
}

class TranslatedBook {
  final String translatedTitle;
  final String translatedAuthor;
  final String overallSummary;
  final int chapterCount;

  const TranslatedBook({
    required this.translatedTitle,
    required this.translatedAuthor,
    required this.overallSummary,
    required this.chapterCount,
  });
}

class BookHistory {
  final String title;
  final String author;
  final String translatedAt;
  final int chapterCount;

  const BookHistory({
    required this.title,
    required this.author,
    required this.translatedAt,
    required this.chapterCount,
  });

  Map<String, dynamic> toMap() => {
        'title': title,
        'author': author,
        'translated_at': translatedAt,
        'chapters': chapterCount,
      };

  factory BookHistory.fromMap(Map<String, dynamic> map) => BookHistory(
        title: map['title'] as String? ?? '',
        author: map['author'] as String? ?? '',
        translatedAt: map['translated_at'] as String? ?? '',
        chapterCount: map['chapters'] as int? ?? 0,
      );
}
