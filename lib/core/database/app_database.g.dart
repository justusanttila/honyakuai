// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint, unused_element
class $GlossaryEntriesTable extends GlossaryEntries
    with TableInfo<$GlossaryEntriesTable, GlossaryEntryData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GlossaryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _termMeta = const VerificationMeta('term');
  @override
  late final GeneratedColumn<String> term = GeneratedColumn<String>(
      'term', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _readingMeta =
      const VerificationMeta('reading');
  @override
  late final GeneratedColumn<String> reading = GeneratedColumn<String>(
      'reading', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _posMeta = const VerificationMeta('pos');
  @override
  late final GeneratedColumn<String> pos = GeneratedColumn<String>(
      'pos', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _preferredEnMeta =
      const VerificationMeta('preferredEn');
  @override
  late final GeneratedColumn<String> preferredEn = GeneratedColumn<String>(
      'preferred_en', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
      'notes', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _priorityMeta =
      const VerificationMeta('priority');
  @override
  late final GeneratedColumn<int> priority = GeneratedColumn<int>(
      'priority', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> aliases =
      GeneratedColumn<String>('aliases', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<List<String>>($GlossaryEntriesTable.$converteraliases);
  static const VerificationMeta _lastSeenChapterMeta =
      const VerificationMeta('lastSeenChapter');
  @override
  late final GeneratedColumn<String> lastSeenChapter = GeneratedColumn<String>(
      'last_seen_chapter', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _isSystemMeta =
      const VerificationMeta('isSystem');
  @override
  late final GeneratedColumn<bool> isSystem = GeneratedColumn<bool>(
      'is_system', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_system" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        term,
        reading,
        pos,
        preferredEn,
        notes,
        priority,
        aliases,
        lastSeenChapter,
        isSystem,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'glossary_entries';
  @override
  VerificationContext validateIntegrity(Insertable<GlossaryEntryData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('term')) {
      context.handle(
          _termMeta, term.isAcceptableOrUnknown(data['term']!, _termMeta));
    } else if (isInserting) {
      context.missing(_termMeta);
    }
    if (data.containsKey('reading')) {
      context.handle(_readingMeta,
          reading.isAcceptableOrUnknown(data['reading']!, _readingMeta));
    }
    if (data.containsKey('pos')) {
      context.handle(
          _posMeta, pos.isAcceptableOrUnknown(data['pos']!, _posMeta));
    }
    if (data.containsKey('preferred_en')) {
      context.handle(
          _preferredEnMeta,
          preferredEn.isAcceptableOrUnknown(
              data['preferred_en']!, _preferredEnMeta));
    } else if (isInserting) {
      context.missing(_preferredEnMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
          _notesMeta, notes.isAcceptableOrUnknown(data['notes']!, _notesMeta));
    }
    if (data.containsKey('priority')) {
      context.handle(_priorityMeta,
          priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta));
    }
    if (data.containsKey('last_seen_chapter')) {
      context.handle(
          _lastSeenChapterMeta,
          lastSeenChapter.isAcceptableOrUnknown(
              data['last_seen_chapter']!, _lastSeenChapterMeta));
    }
    if (data.containsKey('is_system')) {
      context.handle(_isSystemMeta,
          isSystem.isAcceptableOrUnknown(data['is_system']!, _isSystemMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GlossaryEntryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GlossaryEntryData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      term: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}term'])!,
      reading: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}reading']),
      pos: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}pos']),
      preferredEn: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}preferred_en'])!,
      notes: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}notes']),
      priority: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}priority'])!,
      aliases: $GlossaryEntriesTable.$converteraliases.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}aliases'])!),
      lastSeenChapter: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}last_seen_chapter']),
      isSystem: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_system'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $GlossaryEntriesTable createAlias(String alias) {
    return $GlossaryEntriesTable(attachedDatabase, alias);
  }

  static TypeConverter<List<String>, String> $converteraliases =
      const StringListConverter();
}

class GlossaryEntryData extends DataClass
    implements Insertable<GlossaryEntryData> {
  final int id;
  final String term;
  final String? reading;
  final String? pos;
  final String preferredEn;
  final String? notes;
  final int priority;
  final List<String> aliases;
  final String? lastSeenChapter;
  final bool isSystem;
  final DateTime updatedAt;
  const GlossaryEntryData(
      {required this.id,
      required this.term,
      this.reading,
      this.pos,
      required this.preferredEn,
      this.notes,
      required this.priority,
      required this.aliases,
      this.lastSeenChapter,
      required this.isSystem,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['term'] = Variable<String>(term);
    if (!nullToAbsent || reading != null) {
      map['reading'] = Variable<String>(reading);
    }
    if (!nullToAbsent || pos != null) {
      map['pos'] = Variable<String>(pos);
    }
    map['preferred_en'] = Variable<String>(preferredEn);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    map['priority'] = Variable<int>(priority);
    {
      map['aliases'] = Variable<String>(
          $GlossaryEntriesTable.$converteraliases.toSql(aliases));
    }
    if (!nullToAbsent || lastSeenChapter != null) {
      map['last_seen_chapter'] = Variable<String>(lastSeenChapter);
    }
    map['is_system'] = Variable<bool>(isSystem);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  GlossaryEntriesCompanion toCompanion(bool nullToAbsent) {
    return GlossaryEntriesCompanion(
      id: Value(id),
      term: Value(term),
      reading: reading == null && nullToAbsent
          ? const Value.absent()
          : Value(reading),
      pos: pos == null && nullToAbsent ? const Value.absent() : Value(pos),
      preferredEn: Value(preferredEn),
      notes:
          notes == null && nullToAbsent ? const Value.absent() : Value(notes),
      priority: Value(priority),
      aliases: Value(aliases),
      lastSeenChapter: lastSeenChapter == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSeenChapter),
      isSystem: Value(isSystem),
      updatedAt: Value(updatedAt),
    );
  }

  factory GlossaryEntryData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GlossaryEntryData(
      id: serializer.fromJson<int>(json['id']),
      term: serializer.fromJson<String>(json['term']),
      reading: serializer.fromJson<String?>(json['reading']),
      pos: serializer.fromJson<String?>(json['pos']),
      preferredEn: serializer.fromJson<String>(json['preferredEn']),
      notes: serializer.fromJson<String?>(json['notes']),
      priority: serializer.fromJson<int>(json['priority']),
      aliases: serializer.fromJson<List<String>>(json['aliases']),
      lastSeenChapter: serializer.fromJson<String?>(json['lastSeenChapter']),
      isSystem: serializer.fromJson<bool>(json['isSystem']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'term': serializer.toJson<String>(term),
      'reading': serializer.toJson<String?>(reading),
      'pos': serializer.toJson<String?>(pos),
      'preferredEn': serializer.toJson<String>(preferredEn),
      'notes': serializer.toJson<String?>(notes),
      'priority': serializer.toJson<int>(priority),
      'aliases': serializer.toJson<List<String>>(aliases),
      'lastSeenChapter': serializer.toJson<String?>(lastSeenChapter),
      'isSystem': serializer.toJson<bool>(isSystem),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  GlossaryEntryData copyWith(
          {int? id,
          String? term,
          Value<String?> reading = const Value.absent(),
          Value<String?> pos = const Value.absent(),
          String? preferredEn,
          Value<String?> notes = const Value.absent(),
          int? priority,
          List<String>? aliases,
          Value<String?> lastSeenChapter = const Value.absent(),
          bool? isSystem,
          DateTime? updatedAt}) =>
      GlossaryEntryData(
        id: id ?? this.id,
        term: term ?? this.term,
        reading: reading.present ? reading.value : this.reading,
        pos: pos.present ? pos.value : this.pos,
        preferredEn: preferredEn ?? this.preferredEn,
        notes: notes.present ? notes.value : this.notes,
        priority: priority ?? this.priority,
        aliases: aliases ?? this.aliases,
        lastSeenChapter: lastSeenChapter.present
            ? lastSeenChapter.value
            : this.lastSeenChapter,
        isSystem: isSystem ?? this.isSystem,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  GlossaryEntryData copyWithCompanion(GlossaryEntriesCompanion data) {
    return GlossaryEntryData(
      id: data.id.present ? data.id.value : this.id,
      term: data.term.present ? data.term.value : this.term,
      reading: data.reading.present ? data.reading.value : this.reading,
      pos: data.pos.present ? data.pos.value : this.pos,
      preferredEn:
          data.preferredEn.present ? data.preferredEn.value : this.preferredEn,
      notes: data.notes.present ? data.notes.value : this.notes,
      priority: data.priority.present ? data.priority.value : this.priority,
      aliases: data.aliases.present ? data.aliases.value : this.aliases,
      lastSeenChapter: data.lastSeenChapter.present
          ? data.lastSeenChapter.value
          : this.lastSeenChapter,
      isSystem: data.isSystem.present ? data.isSystem.value : this.isSystem,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GlossaryEntryData(')
          ..write('id: $id, ')
          ..write('term: $term, ')
          ..write('reading: $reading, ')
          ..write('pos: $pos, ')
          ..write('preferredEn: $preferredEn, ')
          ..write('notes: $notes, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
          ..write('lastSeenChapter: $lastSeenChapter, ')
          ..write('isSystem: $isSystem, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, term, reading, pos, preferredEn, notes,
      priority, aliases, lastSeenChapter, isSystem, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GlossaryEntryData &&
          other.id == this.id &&
          other.term == this.term &&
          other.reading == this.reading &&
          other.pos == this.pos &&
          other.preferredEn == this.preferredEn &&
          other.notes == this.notes &&
          other.priority == this.priority &&
          other.aliases == this.aliases &&
          other.lastSeenChapter == this.lastSeenChapter &&
          other.isSystem == this.isSystem &&
          other.updatedAt == this.updatedAt);
}

class GlossaryEntriesCompanion extends UpdateCompanion<GlossaryEntryData> {
  final Value<int> id;
  final Value<String> term;
  final Value<String?> reading;
  final Value<String?> pos;
  final Value<String> preferredEn;
  final Value<String?> notes;
  final Value<int> priority;
  final Value<List<String>> aliases;
  final Value<String?> lastSeenChapter;
  final Value<bool> isSystem;
  final Value<DateTime> updatedAt;
  const GlossaryEntriesCompanion({
    this.id = const Value.absent(),
    this.term = const Value.absent(),
    this.reading = const Value.absent(),
    this.pos = const Value.absent(),
    this.preferredEn = const Value.absent(),
    this.notes = const Value.absent(),
    this.priority = const Value.absent(),
    this.aliases = const Value.absent(),
    this.lastSeenChapter = const Value.absent(),
    this.isSystem = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  GlossaryEntriesCompanion.insert({
    this.id = const Value.absent(),
    required String term,
    this.reading = const Value.absent(),
    this.pos = const Value.absent(),
    required String preferredEn,
    this.notes = const Value.absent(),
    this.priority = const Value.absent(),
    required List<String> aliases,
    this.lastSeenChapter = const Value.absent(),
    this.isSystem = const Value.absent(),
    required DateTime updatedAt,
  })  : term = Value(term),
        preferredEn = Value(preferredEn),
        aliases = Value(aliases),
        updatedAt = Value(updatedAt);
  static Insertable<GlossaryEntryData> custom({
    Expression<int>? id,
    Expression<String>? term,
    Expression<String>? reading,
    Expression<String>? pos,
    Expression<String>? preferredEn,
    Expression<String>? notes,
    Expression<int>? priority,
    Expression<String>? aliases,
    Expression<String>? lastSeenChapter,
    Expression<bool>? isSystem,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (term != null) 'term': term,
      if (reading != null) 'reading': reading,
      if (pos != null) 'pos': pos,
      if (preferredEn != null) 'preferred_en': preferredEn,
      if (notes != null) 'notes': notes,
      if (priority != null) 'priority': priority,
      if (aliases != null) 'aliases': aliases,
      if (lastSeenChapter != null) 'last_seen_chapter': lastSeenChapter,
      if (isSystem != null) 'is_system': isSystem,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  GlossaryEntriesCompanion copyWith(
      {Value<int>? id,
      Value<String>? term,
      Value<String?>? reading,
      Value<String?>? pos,
      Value<String>? preferredEn,
      Value<String?>? notes,
      Value<int>? priority,
      Value<List<String>>? aliases,
      Value<String?>? lastSeenChapter,
      Value<bool>? isSystem,
      Value<DateTime>? updatedAt}) {
    return GlossaryEntriesCompanion(
      id: id ?? this.id,
      term: term ?? this.term,
      reading: reading ?? this.reading,
      pos: pos ?? this.pos,
      preferredEn: preferredEn ?? this.preferredEn,
      notes: notes ?? this.notes,
      priority: priority ?? this.priority,
      aliases: aliases ?? this.aliases,
      lastSeenChapter: lastSeenChapter ?? this.lastSeenChapter,
      isSystem: isSystem ?? this.isSystem,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (term.present) {
      map['term'] = Variable<String>(term.value);
    }
    if (reading.present) {
      map['reading'] = Variable<String>(reading.value);
    }
    if (pos.present) {
      map['pos'] = Variable<String>(pos.value);
    }
    if (preferredEn.present) {
      map['preferred_en'] = Variable<String>(preferredEn.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (priority.present) {
      map['priority'] = Variable<int>(priority.value);
    }
    if (aliases.present) {
      map['aliases'] = Variable<String>(
          $GlossaryEntriesTable.$converteraliases.toSql(aliases.value));
    }
    if (lastSeenChapter.present) {
      map['last_seen_chapter'] = Variable<String>(lastSeenChapter.value);
    }
    if (isSystem.present) {
      map['is_system'] = Variable<bool>(isSystem.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GlossaryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('term: $term, ')
          ..write('reading: $reading, ')
          ..write('pos: $pos, ')
          ..write('preferredEn: $preferredEn, ')
          ..write('notes: $notes, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
          ..write('lastSeenChapter: $lastSeenChapter, ')
          ..write('isSystem: $isSystem, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ChapterSummariesTable extends ChapterSummaries
    with TableInfo<$ChapterSummariesTable, ChapterSummaryData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChapterSummariesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
      'book_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _chapterIndexMeta =
      const VerificationMeta('chapterIndex');
  @override
  late final GeneratedColumn<int> chapterIndex = GeneratedColumn<int>(
      'chapter_index', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _chapterTitleMeta =
      const VerificationMeta('chapterTitle');
  @override
  late final GeneratedColumn<String> chapterTitle = GeneratedColumn<String>(
      'chapter_title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _summaryMeta =
      const VerificationMeta('summary');
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
      'summary', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _wordCountMeta =
      const VerificationMeta('wordCount');
  @override
  late final GeneratedColumn<int> wordCount = GeneratedColumn<int>(
      'word_count', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _estimatedTokensMeta =
      const VerificationMeta('estimatedTokens');
  @override
  late final GeneratedColumn<int> estimatedTokens = GeneratedColumn<int>(
      'estimated_tokens', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        bookId,
        chapterIndex,
        chapterTitle,
        summary,
        wordCount,
        estimatedTokens,
        createdAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapter_summaries';
  @override
  VerificationContext validateIntegrity(Insertable<ChapterSummaryData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('chapter_index')) {
      context.handle(
          _chapterIndexMeta,
          chapterIndex.isAcceptableOrUnknown(
              data['chapter_index']!, _chapterIndexMeta));
    } else if (isInserting) {
      context.missing(_chapterIndexMeta);
    }
    if (data.containsKey('chapter_title')) {
      context.handle(
          _chapterTitleMeta,
          chapterTitle.isAcceptableOrUnknown(
              data['chapter_title']!, _chapterTitleMeta));
    } else if (isInserting) {
      context.missing(_chapterTitleMeta);
    }
    if (data.containsKey('summary')) {
      context.handle(_summaryMeta,
          summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta));
    } else if (isInserting) {
      context.missing(_summaryMeta);
    }
    if (data.containsKey('word_count')) {
      context.handle(_wordCountMeta,
          wordCount.isAcceptableOrUnknown(data['word_count']!, _wordCountMeta));
    } else if (isInserting) {
      context.missing(_wordCountMeta);
    }
    if (data.containsKey('estimated_tokens')) {
      context.handle(
          _estimatedTokensMeta,
          estimatedTokens.isAcceptableOrUnknown(
              data['estimated_tokens']!, _estimatedTokensMeta));
    } else if (isInserting) {
      context.missing(_estimatedTokensMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {bookId, chapterIndex},
      ];
  @override
  ChapterSummaryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChapterSummaryData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}book_id'])!,
      chapterIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chapter_index'])!,
      chapterTitle: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}chapter_title'])!,
      summary: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}summary'])!,
      wordCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}word_count'])!,
      estimatedTokens: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}estimated_tokens'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $ChapterSummariesTable createAlias(String alias) {
    return $ChapterSummariesTable(attachedDatabase, alias);
  }
}

class ChapterSummaryData extends DataClass
    implements Insertable<ChapterSummaryData> {
  final int id;
  final String bookId;
  final int chapterIndex;
  final String chapterTitle;
  final String summary;
  final int wordCount;
  final int estimatedTokens;
  final DateTime createdAt;
  final DateTime updatedAt;
  const ChapterSummaryData(
      {required this.id,
      required this.bookId,
      required this.chapterIndex,
      required this.chapterTitle,
      required this.summary,
      required this.wordCount,
      required this.estimatedTokens,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['chapter_index'] = Variable<int>(chapterIndex);
    map['chapter_title'] = Variable<String>(chapterTitle);
    map['summary'] = Variable<String>(summary);
    map['word_count'] = Variable<int>(wordCount);
    map['estimated_tokens'] = Variable<int>(estimatedTokens);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ChapterSummariesCompanion toCompanion(bool nullToAbsent) {
    return ChapterSummariesCompanion(
      id: Value(id),
      bookId: Value(bookId),
      chapterIndex: Value(chapterIndex),
      chapterTitle: Value(chapterTitle),
      summary: Value(summary),
      wordCount: Value(wordCount),
      estimatedTokens: Value(estimatedTokens),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory ChapterSummaryData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChapterSummaryData(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      chapterIndex: serializer.fromJson<int>(json['chapterIndex']),
      chapterTitle: serializer.fromJson<String>(json['chapterTitle']),
      summary: serializer.fromJson<String>(json['summary']),
      wordCount: serializer.fromJson<int>(json['wordCount']),
      estimatedTokens: serializer.fromJson<int>(json['estimatedTokens']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'chapterIndex': serializer.toJson<int>(chapterIndex),
      'chapterTitle': serializer.toJson<String>(chapterTitle),
      'summary': serializer.toJson<String>(summary),
      'wordCount': serializer.toJson<int>(wordCount),
      'estimatedTokens': serializer.toJson<int>(estimatedTokens),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  ChapterSummaryData copyWith(
          {int? id,
          String? bookId,
          int? chapterIndex,
          String? chapterTitle,
          String? summary,
          int? wordCount,
          int? estimatedTokens,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      ChapterSummaryData(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        chapterTitle: chapterTitle ?? this.chapterTitle,
        summary: summary ?? this.summary,
        wordCount: wordCount ?? this.wordCount,
        estimatedTokens: estimatedTokens ?? this.estimatedTokens,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  ChapterSummaryData copyWithCompanion(ChapterSummariesCompanion data) {
    return ChapterSummaryData(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      chapterIndex: data.chapterIndex.present
          ? data.chapterIndex.value
          : this.chapterIndex,
      chapterTitle: data.chapterTitle.present
          ? data.chapterTitle.value
          : this.chapterTitle,
      summary: data.summary.present ? data.summary.value : this.summary,
      wordCount: data.wordCount.present ? data.wordCount.value : this.wordCount,
      estimatedTokens: data.estimatedTokens.present
          ? data.estimatedTokens.value
          : this.estimatedTokens,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChapterSummaryData(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('summary: $summary, ')
          ..write('wordCount: $wordCount, ')
          ..write('estimatedTokens: $estimatedTokens, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, chapterIndex, chapterTitle,
      summary, wordCount, estimatedTokens, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChapterSummaryData &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.chapterIndex == this.chapterIndex &&
          other.chapterTitle == this.chapterTitle &&
          other.summary == this.summary &&
          other.wordCount == this.wordCount &&
          other.estimatedTokens == this.estimatedTokens &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ChapterSummariesCompanion extends UpdateCompanion<ChapterSummaryData> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> chapterIndex;
  final Value<String> chapterTitle;
  final Value<String> summary;
  final Value<int> wordCount;
  final Value<int> estimatedTokens;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const ChapterSummariesCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.chapterTitle = const Value.absent(),
    this.summary = const Value.absent(),
    this.wordCount = const Value.absent(),
    this.estimatedTokens = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  ChapterSummariesCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required String summary,
    required int wordCount,
    required int estimatedTokens,
    required DateTime createdAt,
    required DateTime updatedAt,
  })  : bookId = Value(bookId),
        chapterIndex = Value(chapterIndex),
        chapterTitle = Value(chapterTitle),
        summary = Value(summary),
        wordCount = Value(wordCount),
        estimatedTokens = Value(estimatedTokens),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt);
  static Insertable<ChapterSummaryData> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<int>? chapterIndex,
    Expression<String>? chapterTitle,
    Expression<String>? summary,
    Expression<int>? wordCount,
    Expression<int>? estimatedTokens,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (chapterTitle != null) 'chapter_title': chapterTitle,
      if (summary != null) 'summary': summary,
      if (wordCount != null) 'word_count': wordCount,
      if (estimatedTokens != null) 'estimated_tokens': estimatedTokens,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  ChapterSummariesCompanion copyWith(
      {Value<int>? id,
      Value<String>? bookId,
      Value<int>? chapterIndex,
      Value<String>? chapterTitle,
      Value<String>? summary,
      Value<int>? wordCount,
      Value<int>? estimatedTokens,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return ChapterSummariesCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      summary: summary ?? this.summary,
      wordCount: wordCount ?? this.wordCount,
      estimatedTokens: estimatedTokens ?? this.estimatedTokens,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (chapterIndex.present) {
      map['chapter_index'] = Variable<int>(chapterIndex.value);
    }
    if (chapterTitle.present) {
      map['chapter_title'] = Variable<String>(chapterTitle.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (wordCount.present) {
      map['word_count'] = Variable<int>(wordCount.value);
    }
    if (estimatedTokens.present) {
      map['estimated_tokens'] = Variable<int>(estimatedTokens.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChapterSummariesCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('summary: $summary, ')
          ..write('wordCount: $wordCount, ')
          ..write('estimatedTokens: $estimatedTokens, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BookMetadataTable extends BookMetadata
    with TableInfo<$BookMetadataTable, BookMetadataData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookMetadataTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
      'author', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _languageMeta =
      const VerificationMeta('language');
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
      'language', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _totalChaptersMeta =
      const VerificationMeta('totalChapters');
  @override
  late final GeneratedColumn<int> totalChapters = GeneratedColumn<int>(
      'total_chapters', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _epubPathMeta =
      const VerificationMeta('epubPath');
  @override
  late final GeneratedColumn<String> epubPath = GeneratedColumn<String>(
      'epub_path', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _yamlPathMeta =
      const VerificationMeta('yamlPath');
  @override
  late final GeneratedColumn<String> yamlPath = GeneratedColumn<String>(
      'yaml_path', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _lastAccessedAtMeta =
      const VerificationMeta('lastAccessedAt');
  @override
  late final GeneratedColumn<DateTime> lastAccessedAt =
      GeneratedColumn<DateTime>('last_accessed_at', aliasedName, false,
          type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        title,
        author,
        language,
        totalChapters,
        epubPath,
        yamlPath,
        createdAt,
        lastAccessedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book_metadata';
  @override
  VerificationContext validateIntegrity(Insertable<BookMetadataData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(_authorMeta,
          author.isAcceptableOrUnknown(data['author']!, _authorMeta));
    }
    if (data.containsKey('language')) {
      context.handle(_languageMeta,
          language.isAcceptableOrUnknown(data['language']!, _languageMeta));
    } else if (isInserting) {
      context.missing(_languageMeta);
    }
    if (data.containsKey('total_chapters')) {
      context.handle(
          _totalChaptersMeta,
          totalChapters.isAcceptableOrUnknown(
              data['total_chapters']!, _totalChaptersMeta));
    } else if (isInserting) {
      context.missing(_totalChaptersMeta);
    }
    if (data.containsKey('epub_path')) {
      context.handle(_epubPathMeta,
          epubPath.isAcceptableOrUnknown(data['epub_path']!, _epubPathMeta));
    }
    if (data.containsKey('yaml_path')) {
      context.handle(_yamlPathMeta,
          yamlPath.isAcceptableOrUnknown(data['yaml_path']!, _yamlPathMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('last_accessed_at')) {
      context.handle(
          _lastAccessedAtMeta,
          lastAccessedAt.isAcceptableOrUnknown(
              data['last_accessed_at']!, _lastAccessedAtMeta));
    } else if (isInserting) {
      context.missing(_lastAccessedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookMetadataData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookMetadataData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      author: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}author']),
      language: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}language'])!,
      totalChapters: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}total_chapters'])!,
      epubPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}epub_path']),
      yamlPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}yaml_path']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      lastAccessedAt: attachedDatabase.typeMapping.read(
          DriftSqlType.dateTime, data['${effectivePrefix}last_accessed_at'])!,
    );
  }

  @override
  $BookMetadataTable createAlias(String alias) {
    return $BookMetadataTable(attachedDatabase, alias);
  }
}

class BookMetadataData extends DataClass
    implements Insertable<BookMetadataData> {
  final String id;
  final String title;
  final String? author;
  final String language;
  final int totalChapters;
  final String? epubPath;
  final String? yamlPath;
  final DateTime createdAt;
  final DateTime lastAccessedAt;
  const BookMetadataData(
      {required this.id,
      required this.title,
      this.author,
      required this.language,
      required this.totalChapters,
      this.epubPath,
      this.yamlPath,
      required this.createdAt,
      required this.lastAccessedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || author != null) {
      map['author'] = Variable<String>(author);
    }
    map['language'] = Variable<String>(language);
    map['total_chapters'] = Variable<int>(totalChapters);
    if (!nullToAbsent || epubPath != null) {
      map['epub_path'] = Variable<String>(epubPath);
    }
    if (!nullToAbsent || yamlPath != null) {
      map['yaml_path'] = Variable<String>(yamlPath);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['last_accessed_at'] = Variable<DateTime>(lastAccessedAt);
    return map;
  }

  BookMetadataCompanion toCompanion(bool nullToAbsent) {
    return BookMetadataCompanion(
      id: Value(id),
      title: Value(title),
      author:
          author == null && nullToAbsent ? const Value.absent() : Value(author),
      language: Value(language),
      totalChapters: Value(totalChapters),
      epubPath: epubPath == null && nullToAbsent
          ? const Value.absent()
          : Value(epubPath),
      yamlPath: yamlPath == null && nullToAbsent
          ? const Value.absent()
          : Value(yamlPath),
      createdAt: Value(createdAt),
      lastAccessedAt: Value(lastAccessedAt),
    );
  }

  factory BookMetadataData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookMetadataData(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String?>(json['author']),
      language: serializer.fromJson<String>(json['language']),
      totalChapters: serializer.fromJson<int>(json['totalChapters']),
      epubPath: serializer.fromJson<String?>(json['epubPath']),
      yamlPath: serializer.fromJson<String?>(json['yamlPath']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      lastAccessedAt: serializer.fromJson<DateTime>(json['lastAccessedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'author': serializer.toJson<String?>(author),
      'language': serializer.toJson<String>(language),
      'totalChapters': serializer.toJson<int>(totalChapters),
      'epubPath': serializer.toJson<String?>(epubPath),
      'yamlPath': serializer.toJson<String?>(yamlPath),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'lastAccessedAt': serializer.toJson<DateTime>(lastAccessedAt),
    };
  }

  BookMetadataData copyWith(
          {String? id,
          String? title,
          Value<String?> author = const Value.absent(),
          String? language,
          int? totalChapters,
          Value<String?> epubPath = const Value.absent(),
          Value<String?> yamlPath = const Value.absent(),
          DateTime? createdAt,
          DateTime? lastAccessedAt}) =>
      BookMetadataData(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author.present ? author.value : this.author,
        language: language ?? this.language,
        totalChapters: totalChapters ?? this.totalChapters,
        epubPath: epubPath.present ? epubPath.value : this.epubPath,
        yamlPath: yamlPath.present ? yamlPath.value : this.yamlPath,
        createdAt: createdAt ?? this.createdAt,
        lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
      );
  BookMetadataData copyWithCompanion(BookMetadataCompanion data) {
    return BookMetadataData(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      language: data.language.present ? data.language.value : this.language,
      totalChapters: data.totalChapters.present
          ? data.totalChapters.value
          : this.totalChapters,
      epubPath: data.epubPath.present ? data.epubPath.value : this.epubPath,
      yamlPath: data.yamlPath.present ? data.yamlPath.value : this.yamlPath,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      lastAccessedAt: data.lastAccessedAt.present
          ? data.lastAccessedAt.value
          : this.lastAccessedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookMetadataData(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('language: $language, ')
          ..write('totalChapters: $totalChapters, ')
          ..write('epubPath: $epubPath, ')
          ..write('yamlPath: $yamlPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastAccessedAt: $lastAccessedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title, author, language, totalChapters,
      epubPath, yamlPath, createdAt, lastAccessedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookMetadataData &&
          other.id == this.id &&
          other.title == this.title &&
          other.author == this.author &&
          other.language == this.language &&
          other.totalChapters == this.totalChapters &&
          other.epubPath == this.epubPath &&
          other.yamlPath == this.yamlPath &&
          other.createdAt == this.createdAt &&
          other.lastAccessedAt == this.lastAccessedAt);
}

class BookMetadataCompanion extends UpdateCompanion<BookMetadataData> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> author;
  final Value<String> language;
  final Value<int> totalChapters;
  final Value<String?> epubPath;
  final Value<String?> yamlPath;
  final Value<DateTime> createdAt;
  final Value<DateTime> lastAccessedAt;
  final Value<int> rowid;
  const BookMetadataCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.language = const Value.absent(),
    this.totalChapters = const Value.absent(),
    this.epubPath = const Value.absent(),
    this.yamlPath = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.lastAccessedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookMetadataCompanion.insert({
    required String id,
    required String title,
    this.author = const Value.absent(),
    required String language,
    required int totalChapters,
    this.epubPath = const Value.absent(),
    this.yamlPath = const Value.absent(),
    required DateTime createdAt,
    required DateTime lastAccessedAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        title = Value(title),
        language = Value(language),
        totalChapters = Value(totalChapters),
        createdAt = Value(createdAt),
        lastAccessedAt = Value(lastAccessedAt);
  static Insertable<BookMetadataData> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? author,
    Expression<String>? language,
    Expression<int>? totalChapters,
    Expression<String>? epubPath,
    Expression<String>? yamlPath,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? lastAccessedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (language != null) 'language': language,
      if (totalChapters != null) 'total_chapters': totalChapters,
      if (epubPath != null) 'epub_path': epubPath,
      if (yamlPath != null) 'yaml_path': yamlPath,
      if (createdAt != null) 'created_at': createdAt,
      if (lastAccessedAt != null) 'last_accessed_at': lastAccessedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookMetadataCompanion copyWith(
      {Value<String>? id,
      Value<String>? title,
      Value<String?>? author,
      Value<String>? language,
      Value<int>? totalChapters,
      Value<String?>? epubPath,
      Value<String?>? yamlPath,
      Value<DateTime>? createdAt,
      Value<DateTime>? lastAccessedAt,
      Value<int>? rowid}) {
    return BookMetadataCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      language: language ?? this.language,
      totalChapters: totalChapters ?? this.totalChapters,
      epubPath: epubPath ?? this.epubPath,
      yamlPath: yamlPath ?? this.yamlPath,
      createdAt: createdAt ?? this.createdAt,
      lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (totalChapters.present) {
      map['total_chapters'] = Variable<int>(totalChapters.value);
    }
    if (epubPath.present) {
      map['epub_path'] = Variable<String>(epubPath.value);
    }
    if (yamlPath.present) {
      map['yaml_path'] = Variable<String>(yamlPath.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (lastAccessedAt.present) {
      map['last_accessed_at'] = Variable<DateTime>(lastAccessedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookMetadataCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('language: $language, ')
          ..write('totalChapters: $totalChapters, ')
          ..write('epubPath: $epubPath, ')
          ..write('yamlPath: $yamlPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastAccessedAt: $lastAccessedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TranslatedChaptersTable extends TranslatedChapters
    with TableInfo<$TranslatedChaptersTable, TranslatedChapterData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TranslatedChaptersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
      'book_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _chapterIndexMeta =
      const VerificationMeta('chapterIndex');
  @override
  late final GeneratedColumn<int> chapterIndex = GeneratedColumn<int>(
      'chapter_index', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _chapterTitleMeta =
      const VerificationMeta('chapterTitle');
  @override
  late final GeneratedColumn<String> chapterTitle = GeneratedColumn<String>(
      'chapter_title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _originalContentMeta =
      const VerificationMeta('originalContent');
  @override
  late final GeneratedColumn<String> originalContent = GeneratedColumn<String>(
      'original_content', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _translatedContentMeta =
      const VerificationMeta('translatedContent');
  @override
  late final GeneratedColumn<String> translatedContent =
      GeneratedColumn<String>('translated_content', aliasedName, false,
          type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _tokensUsedMeta =
      const VerificationMeta('tokensUsed');
  @override
  late final GeneratedColumn<int> tokensUsed = GeneratedColumn<int>(
      'tokens_used', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _costUsdMeta =
      const VerificationMeta('costUsd');
  @override
  late final GeneratedColumn<double> costUsd = GeneratedColumn<double>(
      'cost_usd', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _aiModelMeta =
      const VerificationMeta('aiModel');
  @override
  late final GeneratedColumn<String> aiModel = GeneratedColumn<String>(
      'ai_model', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _translatedAtMeta =
      const VerificationMeta('translatedAt');
  @override
  late final GeneratedColumn<DateTime> translatedAt = GeneratedColumn<DateTime>(
      'translated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _isExportedMeta =
      const VerificationMeta('isExported');
  @override
  late final GeneratedColumn<bool> isExported = GeneratedColumn<bool>(
      'is_exported', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_exported" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        bookId,
        chapterIndex,
        chapterTitle,
        originalContent,
        translatedContent,
        tokensUsed,
        costUsd,
        aiModel,
        translatedAt,
        isExported
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'translated_chapters';
  @override
  VerificationContext validateIntegrity(
      Insertable<TranslatedChapterData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(_bookIdMeta,
          bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta));
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('chapter_index')) {
      context.handle(
          _chapterIndexMeta,
          chapterIndex.isAcceptableOrUnknown(
              data['chapter_index']!, _chapterIndexMeta));
    } else if (isInserting) {
      context.missing(_chapterIndexMeta);
    }
    if (data.containsKey('chapter_title')) {
      context.handle(
          _chapterTitleMeta,
          chapterTitle.isAcceptableOrUnknown(
              data['chapter_title']!, _chapterTitleMeta));
    } else if (isInserting) {
      context.missing(_chapterTitleMeta);
    }
    if (data.containsKey('original_content')) {
      context.handle(
          _originalContentMeta,
          originalContent.isAcceptableOrUnknown(
              data['original_content']!, _originalContentMeta));
    } else if (isInserting) {
      context.missing(_originalContentMeta);
    }
    if (data.containsKey('translated_content')) {
      context.handle(
          _translatedContentMeta,
          translatedContent.isAcceptableOrUnknown(
              data['translated_content']!, _translatedContentMeta));
    } else if (isInserting) {
      context.missing(_translatedContentMeta);
    }
    if (data.containsKey('tokens_used')) {
      context.handle(
          _tokensUsedMeta,
          tokensUsed.isAcceptableOrUnknown(
              data['tokens_used']!, _tokensUsedMeta));
    } else if (isInserting) {
      context.missing(_tokensUsedMeta);
    }
    if (data.containsKey('cost_usd')) {
      context.handle(_costUsdMeta,
          costUsd.isAcceptableOrUnknown(data['cost_usd']!, _costUsdMeta));
    } else if (isInserting) {
      context.missing(_costUsdMeta);
    }
    if (data.containsKey('ai_model')) {
      context.handle(_aiModelMeta,
          aiModel.isAcceptableOrUnknown(data['ai_model']!, _aiModelMeta));
    } else if (isInserting) {
      context.missing(_aiModelMeta);
    }
    if (data.containsKey('translated_at')) {
      context.handle(
          _translatedAtMeta,
          translatedAt.isAcceptableOrUnknown(
              data['translated_at']!, _translatedAtMeta));
    } else if (isInserting) {
      context.missing(_translatedAtMeta);
    }
    if (data.containsKey('is_exported')) {
      context.handle(
          _isExportedMeta,
          isExported.isAcceptableOrUnknown(
              data['is_exported']!, _isExportedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {bookId, chapterIndex},
      ];
  @override
  TranslatedChapterData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TranslatedChapterData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}book_id'])!,
      chapterIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chapter_index'])!,
      chapterTitle: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}chapter_title'])!,
      originalContent: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}original_content'])!,
      translatedContent: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_content'])!,
      tokensUsed: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}tokens_used'])!,
      costUsd: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}cost_usd'])!,
      aiModel: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}ai_model'])!,
      translatedAt: attachedDatabase.typeMapping.read(
          DriftSqlType.dateTime, data['${effectivePrefix}translated_at'])!,
      isExported: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_exported'])!,
    );
  }

  @override
  $TranslatedChaptersTable createAlias(String alias) {
    return $TranslatedChaptersTable(attachedDatabase, alias);
  }
}

class TranslatedChapterData extends DataClass
    implements Insertable<TranslatedChapterData> {
  final int id;
  final String bookId;
  final int chapterIndex;
  final String chapterTitle;
  final String originalContent;
  final String translatedContent;
  final int tokensUsed;
  final double costUsd;
  final String aiModel;
  final DateTime translatedAt;
  final bool isExported;
  const TranslatedChapterData(
      {required this.id,
      required this.bookId,
      required this.chapterIndex,
      required this.chapterTitle,
      required this.originalContent,
      required this.translatedContent,
      required this.tokensUsed,
      required this.costUsd,
      required this.aiModel,
      required this.translatedAt,
      required this.isExported});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['chapter_index'] = Variable<int>(chapterIndex);
    map['chapter_title'] = Variable<String>(chapterTitle);
    map['original_content'] = Variable<String>(originalContent);
    map['translated_content'] = Variable<String>(translatedContent);
    map['tokens_used'] = Variable<int>(tokensUsed);
    map['cost_usd'] = Variable<double>(costUsd);
    map['ai_model'] = Variable<String>(aiModel);
    map['translated_at'] = Variable<DateTime>(translatedAt);
    map['is_exported'] = Variable<bool>(isExported);
    return map;
  }

  TranslatedChaptersCompanion toCompanion(bool nullToAbsent) {
    return TranslatedChaptersCompanion(
      id: Value(id),
      bookId: Value(bookId),
      chapterIndex: Value(chapterIndex),
      chapterTitle: Value(chapterTitle),
      originalContent: Value(originalContent),
      translatedContent: Value(translatedContent),
      tokensUsed: Value(tokensUsed),
      costUsd: Value(costUsd),
      aiModel: Value(aiModel),
      translatedAt: Value(translatedAt),
      isExported: Value(isExported),
    );
  }

  factory TranslatedChapterData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TranslatedChapterData(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      chapterIndex: serializer.fromJson<int>(json['chapterIndex']),
      chapterTitle: serializer.fromJson<String>(json['chapterTitle']),
      originalContent: serializer.fromJson<String>(json['originalContent']),
      translatedContent: serializer.fromJson<String>(json['translatedContent']),
      tokensUsed: serializer.fromJson<int>(json['tokensUsed']),
      costUsd: serializer.fromJson<double>(json['costUsd']),
      aiModel: serializer.fromJson<String>(json['aiModel']),
      translatedAt: serializer.fromJson<DateTime>(json['translatedAt']),
      isExported: serializer.fromJson<bool>(json['isExported']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'chapterIndex': serializer.toJson<int>(chapterIndex),
      'chapterTitle': serializer.toJson<String>(chapterTitle),
      'originalContent': serializer.toJson<String>(originalContent),
      'translatedContent': serializer.toJson<String>(translatedContent),
      'tokensUsed': serializer.toJson<int>(tokensUsed),
      'costUsd': serializer.toJson<double>(costUsd),
      'aiModel': serializer.toJson<String>(aiModel),
      'translatedAt': serializer.toJson<DateTime>(translatedAt),
      'isExported': serializer.toJson<bool>(isExported),
    };
  }

  TranslatedChapterData copyWith(
          {int? id,
          String? bookId,
          int? chapterIndex,
          String? chapterTitle,
          String? originalContent,
          String? translatedContent,
          int? tokensUsed,
          double? costUsd,
          String? aiModel,
          DateTime? translatedAt,
          bool? isExported}) =>
      TranslatedChapterData(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        chapterTitle: chapterTitle ?? this.chapterTitle,
        originalContent: originalContent ?? this.originalContent,
        translatedContent: translatedContent ?? this.translatedContent,
        tokensUsed: tokensUsed ?? this.tokensUsed,
        costUsd: costUsd ?? this.costUsd,
        aiModel: aiModel ?? this.aiModel,
        translatedAt: translatedAt ?? this.translatedAt,
        isExported: isExported ?? this.isExported,
      );
  TranslatedChapterData copyWithCompanion(TranslatedChaptersCompanion data) {
    return TranslatedChapterData(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      chapterIndex: data.chapterIndex.present
          ? data.chapterIndex.value
          : this.chapterIndex,
      chapterTitle: data.chapterTitle.present
          ? data.chapterTitle.value
          : this.chapterTitle,
      originalContent: data.originalContent.present
          ? data.originalContent.value
          : this.originalContent,
      translatedContent: data.translatedContent.present
          ? data.translatedContent.value
          : this.translatedContent,
      tokensUsed:
          data.tokensUsed.present ? data.tokensUsed.value : this.tokensUsed,
      costUsd: data.costUsd.present ? data.costUsd.value : this.costUsd,
      aiModel: data.aiModel.present ? data.aiModel.value : this.aiModel,
      translatedAt: data.translatedAt.present
          ? data.translatedAt.value
          : this.translatedAt,
      isExported:
          data.isExported.present ? data.isExported.value : this.isExported,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TranslatedChapterData(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('originalContent: $originalContent, ')
          ..write('translatedContent: $translatedContent, ')
          ..write('tokensUsed: $tokensUsed, ')
          ..write('costUsd: $costUsd, ')
          ..write('aiModel: $aiModel, ')
          ..write('translatedAt: $translatedAt, ')
          ..write('isExported: $isExported')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      bookId,
      chapterIndex,
      chapterTitle,
      originalContent,
      translatedContent,
      tokensUsed,
      costUsd,
      aiModel,
      translatedAt,
      isExported);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TranslatedChapterData &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.chapterIndex == this.chapterIndex &&
          other.chapterTitle == this.chapterTitle &&
          other.originalContent == this.originalContent &&
          other.translatedContent == this.translatedContent &&
          other.tokensUsed == this.tokensUsed &&
          other.costUsd == this.costUsd &&
          other.aiModel == this.aiModel &&
          other.translatedAt == this.translatedAt &&
          other.isExported == this.isExported);
}

class TranslatedChaptersCompanion
    extends UpdateCompanion<TranslatedChapterData> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> chapterIndex;
  final Value<String> chapterTitle;
  final Value<String> originalContent;
  final Value<String> translatedContent;
  final Value<int> tokensUsed;
  final Value<double> costUsd;
  final Value<String> aiModel;
  final Value<DateTime> translatedAt;
  final Value<bool> isExported;
  const TranslatedChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.chapterTitle = const Value.absent(),
    this.originalContent = const Value.absent(),
    this.translatedContent = const Value.absent(),
    this.tokensUsed = const Value.absent(),
    this.costUsd = const Value.absent(),
    this.aiModel = const Value.absent(),
    this.translatedAt = const Value.absent(),
    this.isExported = const Value.absent(),
  });
  TranslatedChaptersCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    required String originalContent,
    required String translatedContent,
    required int tokensUsed,
    required double costUsd,
    required String aiModel,
    required DateTime translatedAt,
    this.isExported = const Value.absent(),
  })  : bookId = Value(bookId),
        chapterIndex = Value(chapterIndex),
        chapterTitle = Value(chapterTitle),
        originalContent = Value(originalContent),
        translatedContent = Value(translatedContent),
        tokensUsed = Value(tokensUsed),
        costUsd = Value(costUsd),
        aiModel = Value(aiModel),
        translatedAt = Value(translatedAt);
  static Insertable<TranslatedChapterData> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<int>? chapterIndex,
    Expression<String>? chapterTitle,
    Expression<String>? originalContent,
    Expression<String>? translatedContent,
    Expression<int>? tokensUsed,
    Expression<double>? costUsd,
    Expression<String>? aiModel,
    Expression<DateTime>? translatedAt,
    Expression<bool>? isExported,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (chapterTitle != null) 'chapter_title': chapterTitle,
      if (originalContent != null) 'original_content': originalContent,
      if (translatedContent != null) 'translated_content': translatedContent,
      if (tokensUsed != null) 'tokens_used': tokensUsed,
      if (costUsd != null) 'cost_usd': costUsd,
      if (aiModel != null) 'ai_model': aiModel,
      if (translatedAt != null) 'translated_at': translatedAt,
      if (isExported != null) 'is_exported': isExported,
    });
  }

  TranslatedChaptersCompanion copyWith(
      {Value<int>? id,
      Value<String>? bookId,
      Value<int>? chapterIndex,
      Value<String>? chapterTitle,
      Value<String>? originalContent,
      Value<String>? translatedContent,
      Value<int>? tokensUsed,
      Value<double>? costUsd,
      Value<String>? aiModel,
      Value<DateTime>? translatedAt,
      Value<bool>? isExported}) {
    return TranslatedChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      originalContent: originalContent ?? this.originalContent,
      translatedContent: translatedContent ?? this.translatedContent,
      tokensUsed: tokensUsed ?? this.tokensUsed,
      costUsd: costUsd ?? this.costUsd,
      aiModel: aiModel ?? this.aiModel,
      translatedAt: translatedAt ?? this.translatedAt,
      isExported: isExported ?? this.isExported,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (chapterIndex.present) {
      map['chapter_index'] = Variable<int>(chapterIndex.value);
    }
    if (chapterTitle.present) {
      map['chapter_title'] = Variable<String>(chapterTitle.value);
    }
    if (originalContent.present) {
      map['original_content'] = Variable<String>(originalContent.value);
    }
    if (translatedContent.present) {
      map['translated_content'] = Variable<String>(translatedContent.value);
    }
    if (tokensUsed.present) {
      map['tokens_used'] = Variable<int>(tokensUsed.value);
    }
    if (costUsd.present) {
      map['cost_usd'] = Variable<double>(costUsd.value);
    }
    if (aiModel.present) {
      map['ai_model'] = Variable<String>(aiModel.value);
    }
    if (translatedAt.present) {
      map['translated_at'] = Variable<DateTime>(translatedAt.value);
    }
    if (isExported.present) {
      map['is_exported'] = Variable<bool>(isExported.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TranslatedChaptersCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('chapterTitle: $chapterTitle, ')
          ..write('originalContent: $originalContent, ')
          ..write('translatedContent: $translatedContent, ')
          ..write('tokensUsed: $tokensUsed, ')
          ..write('costUsd: $costUsd, ')
          ..write('aiModel: $aiModel, ')
          ..write('translatedAt: $translatedAt, ')
          ..write('isExported: $isExported')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  _$AppDatabase.connect(DatabaseConnection c) : super.connect(c);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $GlossaryEntriesTable glossaryEntries =
      $GlossaryEntriesTable(this);
  late final $ChapterSummariesTable chapterSummaries =
      $ChapterSummariesTable(this);
  late final $BookMetadataTable bookMetadata = $BookMetadataTable(this);
  late final $TranslatedChaptersTable translatedChapters =
      $TranslatedChaptersTable(this);
  late final GlossaryDao glossaryDao = GlossaryDao(this as AppDatabase);
  late final ChapterDao chapterDao = ChapterDao(this as AppDatabase);
  late final MetadataDao metadataDao = MetadataDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities =>
      [glossaryEntries, chapterSummaries, bookMetadata, translatedChapters];
  @override
  DriftDatabaseOptions get options =>
      const DriftDatabaseOptions(storeDateTimeAsText: true);
}

typedef $$GlossaryEntriesTableCreateCompanionBuilder = GlossaryEntriesCompanion
    Function({
  Value<int> id,
  required String term,
  Value<String?> reading,
  Value<String?> pos,
  required String preferredEn,
  Value<String?> notes,
  Value<int> priority,
  required List<String> aliases,
  Value<String?> lastSeenChapter,
  Value<bool> isSystem,
  required DateTime updatedAt,
});
typedef $$GlossaryEntriesTableUpdateCompanionBuilder = GlossaryEntriesCompanion
    Function({
  Value<int> id,
  Value<String> term,
  Value<String?> reading,
  Value<String?> pos,
  Value<String> preferredEn,
  Value<String?> notes,
  Value<int> priority,
  Value<List<String>> aliases,
  Value<String?> lastSeenChapter,
  Value<bool> isSystem,
  Value<DateTime> updatedAt,
});

class $$GlossaryEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $GlossaryEntriesTable> {
  $$GlossaryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get term => $composableBuilder(
      column: $table.term, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get reading => $composableBuilder(
      column: $table.reading, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get pos => $composableBuilder(
      column: $table.pos, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get preferredEn => $composableBuilder(
      column: $table.preferredEn, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get notes => $composableBuilder(
      column: $table.notes, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get priority => $composableBuilder(
      column: $table.priority, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
      get aliases => $composableBuilder(
          column: $table.aliases,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get lastSeenChapter => $composableBuilder(
      column: $table.lastSeenChapter,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isSystem => $composableBuilder(
      column: $table.isSystem, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));
}

class $$GlossaryEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $GlossaryEntriesTable> {
  $$GlossaryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get term => $composableBuilder(
      column: $table.term, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get reading => $composableBuilder(
      column: $table.reading, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get pos => $composableBuilder(
      column: $table.pos, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get preferredEn => $composableBuilder(
      column: $table.preferredEn, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get notes => $composableBuilder(
      column: $table.notes, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get priority => $composableBuilder(
      column: $table.priority, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get aliases => $composableBuilder(
      column: $table.aliases, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastSeenChapter => $composableBuilder(
      column: $table.lastSeenChapter,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isSystem => $composableBuilder(
      column: $table.isSystem, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$GlossaryEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $GlossaryEntriesTable> {
  $$GlossaryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get term =>
      $composableBuilder(column: $table.term, builder: (column) => column);

  GeneratedColumn<String> get reading =>
      $composableBuilder(column: $table.reading, builder: (column) => column);

  GeneratedColumn<String> get pos =>
      $composableBuilder(column: $table.pos, builder: (column) => column);

  GeneratedColumn<String> get preferredEn => $composableBuilder(
      column: $table.preferredEn, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get aliases =>
      $composableBuilder(column: $table.aliases, builder: (column) => column);

  GeneratedColumn<String> get lastSeenChapter => $composableBuilder(
      column: $table.lastSeenChapter, builder: (column) => column);

  GeneratedColumn<bool> get isSystem =>
      $composableBuilder(column: $table.isSystem, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$GlossaryEntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $GlossaryEntriesTable,
    GlossaryEntryData,
    $$GlossaryEntriesTableFilterComposer,
    $$GlossaryEntriesTableOrderingComposer,
    $$GlossaryEntriesTableAnnotationComposer,
    $$GlossaryEntriesTableCreateCompanionBuilder,
    $$GlossaryEntriesTableUpdateCompanionBuilder,
    (
      GlossaryEntryData,
      BaseReferences<_$AppDatabase, $GlossaryEntriesTable, GlossaryEntryData>
    ),
    GlossaryEntryData,
    PrefetchHooks Function()> {
  $$GlossaryEntriesTableTableManager(
      _$AppDatabase db, $GlossaryEntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GlossaryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GlossaryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GlossaryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> term = const Value.absent(),
            Value<String?> reading = const Value.absent(),
            Value<String?> pos = const Value.absent(),
            Value<String> preferredEn = const Value.absent(),
            Value<String?> notes = const Value.absent(),
            Value<int> priority = const Value.absent(),
            Value<List<String>> aliases = const Value.absent(),
            Value<String?> lastSeenChapter = const Value.absent(),
            Value<bool> isSystem = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              GlossaryEntriesCompanion(
            id: id,
            term: term,
            reading: reading,
            pos: pos,
            preferredEn: preferredEn,
            notes: notes,
            priority: priority,
            aliases: aliases,
            lastSeenChapter: lastSeenChapter,
            isSystem: isSystem,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String term,
            Value<String?> reading = const Value.absent(),
            Value<String?> pos = const Value.absent(),
            required String preferredEn,
            Value<String?> notes = const Value.absent(),
            Value<int> priority = const Value.absent(),
            required List<String> aliases,
            Value<String?> lastSeenChapter = const Value.absent(),
            Value<bool> isSystem = const Value.absent(),
            required DateTime updatedAt,
          }) =>
              GlossaryEntriesCompanion.insert(
            id: id,
            term: term,
            reading: reading,
            pos: pos,
            preferredEn: preferredEn,
            notes: notes,
            priority: priority,
            aliases: aliases,
            lastSeenChapter: lastSeenChapter,
            isSystem: isSystem,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$GlossaryEntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $GlossaryEntriesTable,
    GlossaryEntryData,
    $$GlossaryEntriesTableFilterComposer,
    $$GlossaryEntriesTableOrderingComposer,
    $$GlossaryEntriesTableAnnotationComposer,
    $$GlossaryEntriesTableCreateCompanionBuilder,
    $$GlossaryEntriesTableUpdateCompanionBuilder,
    (
      GlossaryEntryData,
      BaseReferences<_$AppDatabase, $GlossaryEntriesTable, GlossaryEntryData>
    ),
    GlossaryEntryData,
    PrefetchHooks Function()>;
typedef $$ChapterSummariesTableCreateCompanionBuilder
    = ChapterSummariesCompanion Function({
  Value<int> id,
  required String bookId,
  required int chapterIndex,
  required String chapterTitle,
  required String summary,
  required int wordCount,
  required int estimatedTokens,
  required DateTime createdAt,
  required DateTime updatedAt,
});
typedef $$ChapterSummariesTableUpdateCompanionBuilder
    = ChapterSummariesCompanion Function({
  Value<int> id,
  Value<String> bookId,
  Value<int> chapterIndex,
  Value<String> chapterTitle,
  Value<String> summary,
  Value<int> wordCount,
  Value<int> estimatedTokens,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

class $$ChapterSummariesTableFilterComposer
    extends Composer<_$AppDatabase, $ChapterSummariesTable> {
  $$ChapterSummariesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get bookId => $composableBuilder(
      column: $table.bookId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get summary => $composableBuilder(
      column: $table.summary, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get wordCount => $composableBuilder(
      column: $table.wordCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get estimatedTokens => $composableBuilder(
      column: $table.estimatedTokens,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));
}

class $$ChapterSummariesTableOrderingComposer
    extends Composer<_$AppDatabase, $ChapterSummariesTable> {
  $$ChapterSummariesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get bookId => $composableBuilder(
      column: $table.bookId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get summary => $composableBuilder(
      column: $table.summary, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get wordCount => $composableBuilder(
      column: $table.wordCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get estimatedTokens => $composableBuilder(
      column: $table.estimatedTokens,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$ChapterSummariesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChapterSummariesTable> {
  $$ChapterSummariesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => column);

  GeneratedColumn<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<int> get wordCount =>
      $composableBuilder(column: $table.wordCount, builder: (column) => column);

  GeneratedColumn<int> get estimatedTokens => $composableBuilder(
      column: $table.estimatedTokens, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ChapterSummariesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ChapterSummariesTable,
    ChapterSummaryData,
    $$ChapterSummariesTableFilterComposer,
    $$ChapterSummariesTableOrderingComposer,
    $$ChapterSummariesTableAnnotationComposer,
    $$ChapterSummariesTableCreateCompanionBuilder,
    $$ChapterSummariesTableUpdateCompanionBuilder,
    (
      ChapterSummaryData,
      BaseReferences<_$AppDatabase, $ChapterSummariesTable, ChapterSummaryData>
    ),
    ChapterSummaryData,
    PrefetchHooks Function()> {
  $$ChapterSummariesTableTableManager(
      _$AppDatabase db, $ChapterSummariesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChapterSummariesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChapterSummariesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChapterSummariesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> bookId = const Value.absent(),
            Value<int> chapterIndex = const Value.absent(),
            Value<String> chapterTitle = const Value.absent(),
            Value<String> summary = const Value.absent(),
            Value<int> wordCount = const Value.absent(),
            Value<int> estimatedTokens = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              ChapterSummariesCompanion(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            summary: summary,
            wordCount: wordCount,
            estimatedTokens: estimatedTokens,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String bookId,
            required int chapterIndex,
            required String chapterTitle,
            required String summary,
            required int wordCount,
            required int estimatedTokens,
            required DateTime createdAt,
            required DateTime updatedAt,
          }) =>
              ChapterSummariesCompanion.insert(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            summary: summary,
            wordCount: wordCount,
            estimatedTokens: estimatedTokens,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$ChapterSummariesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ChapterSummariesTable,
    ChapterSummaryData,
    $$ChapterSummariesTableFilterComposer,
    $$ChapterSummariesTableOrderingComposer,
    $$ChapterSummariesTableAnnotationComposer,
    $$ChapterSummariesTableCreateCompanionBuilder,
    $$ChapterSummariesTableUpdateCompanionBuilder,
    (
      ChapterSummaryData,
      BaseReferences<_$AppDatabase, $ChapterSummariesTable, ChapterSummaryData>
    ),
    ChapterSummaryData,
    PrefetchHooks Function()>;
typedef $$BookMetadataTableCreateCompanionBuilder = BookMetadataCompanion
    Function({
  required String id,
  required String title,
  Value<String?> author,
  required String language,
  required int totalChapters,
  Value<String?> epubPath,
  Value<String?> yamlPath,
  required DateTime createdAt,
  required DateTime lastAccessedAt,
  Value<int> rowid,
});
typedef $$BookMetadataTableUpdateCompanionBuilder = BookMetadataCompanion
    Function({
  Value<String> id,
  Value<String> title,
  Value<String?> author,
  Value<String> language,
  Value<int> totalChapters,
  Value<String?> epubPath,
  Value<String?> yamlPath,
  Value<DateTime> createdAt,
  Value<DateTime> lastAccessedAt,
  Value<int> rowid,
});

class $$BookMetadataTableFilterComposer
    extends Composer<_$AppDatabase, $BookMetadataTable> {
  $$BookMetadataTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get language => $composableBuilder(
      column: $table.language, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get totalChapters => $composableBuilder(
      column: $table.totalChapters, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get epubPath => $composableBuilder(
      column: $table.epubPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get yamlPath => $composableBuilder(
      column: $table.yamlPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt,
      builder: (column) => ColumnFilters(column));
}

class $$BookMetadataTableOrderingComposer
    extends Composer<_$AppDatabase, $BookMetadataTable> {
  $$BookMetadataTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get language => $composableBuilder(
      column: $table.language, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get totalChapters => $composableBuilder(
      column: $table.totalChapters,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get epubPath => $composableBuilder(
      column: $table.epubPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get yamlPath => $composableBuilder(
      column: $table.yamlPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt,
      builder: (column) => ColumnOrderings(column));
}

class $$BookMetadataTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookMetadataTable> {
  $$BookMetadataTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<int> get totalChapters => $composableBuilder(
      column: $table.totalChapters, builder: (column) => column);

  GeneratedColumn<String> get epubPath =>
      $composableBuilder(column: $table.epubPath, builder: (column) => column);

  GeneratedColumn<String> get yamlPath =>
      $composableBuilder(column: $table.yamlPath, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt, builder: (column) => column);
}

class $$BookMetadataTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BookMetadataTable,
    BookMetadataData,
    $$BookMetadataTableFilterComposer,
    $$BookMetadataTableOrderingComposer,
    $$BookMetadataTableAnnotationComposer,
    $$BookMetadataTableCreateCompanionBuilder,
    $$BookMetadataTableUpdateCompanionBuilder,
    (
      BookMetadataData,
      BaseReferences<_$AppDatabase, $BookMetadataTable, BookMetadataData>
    ),
    BookMetadataData,
    PrefetchHooks Function()> {
  $$BookMetadataTableTableManager(_$AppDatabase db, $BookMetadataTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookMetadataTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookMetadataTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookMetadataTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String?> author = const Value.absent(),
            Value<String> language = const Value.absent(),
            Value<int> totalChapters = const Value.absent(),
            Value<String?> epubPath = const Value.absent(),
            Value<String?> yamlPath = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> lastAccessedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              BookMetadataCompanion(
            id: id,
            title: title,
            author: author,
            language: language,
            totalChapters: totalChapters,
            epubPath: epubPath,
            yamlPath: yamlPath,
            createdAt: createdAt,
            lastAccessedAt: lastAccessedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String title,
            Value<String?> author = const Value.absent(),
            required String language,
            required int totalChapters,
            Value<String?> epubPath = const Value.absent(),
            Value<String?> yamlPath = const Value.absent(),
            required DateTime createdAt,
            required DateTime lastAccessedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              BookMetadataCompanion.insert(
            id: id,
            title: title,
            author: author,
            language: language,
            totalChapters: totalChapters,
            epubPath: epubPath,
            yamlPath: yamlPath,
            createdAt: createdAt,
            lastAccessedAt: lastAccessedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$BookMetadataTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BookMetadataTable,
    BookMetadataData,
    $$BookMetadataTableFilterComposer,
    $$BookMetadataTableOrderingComposer,
    $$BookMetadataTableAnnotationComposer,
    $$BookMetadataTableCreateCompanionBuilder,
    $$BookMetadataTableUpdateCompanionBuilder,
    (
      BookMetadataData,
      BaseReferences<_$AppDatabase, $BookMetadataTable, BookMetadataData>
    ),
    BookMetadataData,
    PrefetchHooks Function()>;
typedef $$TranslatedChaptersTableCreateCompanionBuilder
    = TranslatedChaptersCompanion Function({
  Value<int> id,
  required String bookId,
  required int chapterIndex,
  required String chapterTitle,
  required String originalContent,
  required String translatedContent,
  required int tokensUsed,
  required double costUsd,
  required String aiModel,
  required DateTime translatedAt,
  Value<bool> isExported,
});
typedef $$TranslatedChaptersTableUpdateCompanionBuilder
    = TranslatedChaptersCompanion Function({
  Value<int> id,
  Value<String> bookId,
  Value<int> chapterIndex,
  Value<String> chapterTitle,
  Value<String> originalContent,
  Value<String> translatedContent,
  Value<int> tokensUsed,
  Value<double> costUsd,
  Value<String> aiModel,
  Value<DateTime> translatedAt,
  Value<bool> isExported,
});

class $$TranslatedChaptersTableFilterComposer
    extends Composer<_$AppDatabase, $TranslatedChaptersTable> {
  $$TranslatedChaptersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get bookId => $composableBuilder(
      column: $table.bookId, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get originalContent => $composableBuilder(
      column: $table.originalContent,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get tokensUsed => $composableBuilder(
      column: $table.tokensUsed, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get costUsd => $composableBuilder(
      column: $table.costUsd, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get aiModel => $composableBuilder(
      column: $table.aiModel, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => ColumnFilters(column));
}

class $$TranslatedChaptersTableOrderingComposer
    extends Composer<_$AppDatabase, $TranslatedChaptersTable> {
  $$TranslatedChaptersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get bookId => $composableBuilder(
      column: $table.bookId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get originalContent => $composableBuilder(
      column: $table.originalContent,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get tokensUsed => $composableBuilder(
      column: $table.tokensUsed, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get costUsd => $composableBuilder(
      column: $table.costUsd, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get aiModel => $composableBuilder(
      column: $table.aiModel, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => ColumnOrderings(column));
}

class $$TranslatedChaptersTableAnnotationComposer
    extends Composer<_$AppDatabase, $TranslatedChaptersTable> {
  $$TranslatedChaptersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => column);

  GeneratedColumn<String> get chapterTitle => $composableBuilder(
      column: $table.chapterTitle, builder: (column) => column);

  GeneratedColumn<String> get originalContent => $composableBuilder(
      column: $table.originalContent, builder: (column) => column);

  GeneratedColumn<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent, builder: (column) => column);

  GeneratedColumn<int> get tokensUsed => $composableBuilder(
      column: $table.tokensUsed, builder: (column) => column);

  GeneratedColumn<double> get costUsd =>
      $composableBuilder(column: $table.costUsd, builder: (column) => column);

  GeneratedColumn<String> get aiModel =>
      $composableBuilder(column: $table.aiModel, builder: (column) => column);

  GeneratedColumn<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => column);
}

class $$TranslatedChaptersTableTableManager extends RootTableManager<
    _$AppDatabase,
    $TranslatedChaptersTable,
    TranslatedChapterData,
    $$TranslatedChaptersTableFilterComposer,
    $$TranslatedChaptersTableOrderingComposer,
    $$TranslatedChaptersTableAnnotationComposer,
    $$TranslatedChaptersTableCreateCompanionBuilder,
    $$TranslatedChaptersTableUpdateCompanionBuilder,
    (
      TranslatedChapterData,
      BaseReferences<_$AppDatabase, $TranslatedChaptersTable,
          TranslatedChapterData>
    ),
    TranslatedChapterData,
    PrefetchHooks Function()> {
  $$TranslatedChaptersTableTableManager(
      _$AppDatabase db, $TranslatedChaptersTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TranslatedChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TranslatedChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TranslatedChaptersTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> bookId = const Value.absent(),
            Value<int> chapterIndex = const Value.absent(),
            Value<String> chapterTitle = const Value.absent(),
            Value<String> originalContent = const Value.absent(),
            Value<String> translatedContent = const Value.absent(),
            Value<int> tokensUsed = const Value.absent(),
            Value<double> costUsd = const Value.absent(),
            Value<String> aiModel = const Value.absent(),
            Value<DateTime> translatedAt = const Value.absent(),
            Value<bool> isExported = const Value.absent(),
          }) =>
              TranslatedChaptersCompanion(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            originalContent: originalContent,
            translatedContent: translatedContent,
            tokensUsed: tokensUsed,
            costUsd: costUsd,
            aiModel: aiModel,
            translatedAt: translatedAt,
            isExported: isExported,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String bookId,
            required int chapterIndex,
            required String chapterTitle,
            required String originalContent,
            required String translatedContent,
            required int tokensUsed,
            required double costUsd,
            required String aiModel,
            required DateTime translatedAt,
            Value<bool> isExported = const Value.absent(),
          }) =>
              TranslatedChaptersCompanion.insert(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            originalContent: originalContent,
            translatedContent: translatedContent,
            tokensUsed: tokensUsed,
            costUsd: costUsd,
            aiModel: aiModel,
            translatedAt: translatedAt,
            isExported: isExported,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$TranslatedChaptersTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $TranslatedChaptersTable,
    TranslatedChapterData,
    $$TranslatedChaptersTableFilterComposer,
    $$TranslatedChaptersTableOrderingComposer,
    $$TranslatedChaptersTableAnnotationComposer,
    $$TranslatedChaptersTableCreateCompanionBuilder,
    $$TranslatedChaptersTableUpdateCompanionBuilder,
    (
      TranslatedChapterData,
      BaseReferences<_$AppDatabase, $TranslatedChaptersTable,
          TranslatedChapterData>
    ),
    TranslatedChapterData,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$GlossaryEntriesTableTableManager get glossaryEntries =>
      $$GlossaryEntriesTableTableManager(_db, _db.glossaryEntries);
  $$ChapterSummariesTableTableManager get chapterSummaries =>
      $$ChapterSummariesTableTableManager(_db, _db.chapterSummaries);
  $$BookMetadataTableTableManager get bookMetadata =>
      $$BookMetadataTableTableManager(_db, _db.bookMetadata);
  $$TranslatedChaptersTableTableManager get translatedChapters =>
      $$TranslatedChaptersTableTableManager(_db, _db.translatedChapters);
}
