// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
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
  static const VerificationMeta _translatedTitleMeta =
      const VerificationMeta('translatedTitle');
  @override
  late final GeneratedColumn<String> translatedTitle = GeneratedColumn<String>(
      'translated_title', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _originalContentMeta =
      const VerificationMeta('originalContent');
  @override
  late final GeneratedColumn<String> originalContent = GeneratedColumn<String>(
      'original_content', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _translatedContentMeta =
      const VerificationMeta('translatedContent');
  @override
  late final GeneratedColumn<String> translatedContent =
      GeneratedColumn<String>('translated_content', aliasedName, false,
          type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isTranslatedMeta =
      const VerificationMeta('isTranslated');
  @override
  late final GeneratedColumn<bool> isTranslated = GeneratedColumn<bool>(
      'is_translated', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("is_translated" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _imageRefsMeta =
      const VerificationMeta('imageRefs');
  @override
  late final GeneratedColumn<String> imageRefs = GeneratedColumn<String>(
      'image_refs', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('[]'));
  static const VerificationMeta _htmlPrefixMeta =
      const VerificationMeta('htmlPrefix');
  @override
  late final GeneratedColumn<String> htmlPrefix = GeneratedColumn<String>(
      'html_prefix', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _htmlSuffixMeta =
      const VerificationMeta('htmlSuffix');
  @override
  late final GeneratedColumn<String> htmlSuffix = GeneratedColumn<String>(
      'html_suffix', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _sourceHrefMeta =
      const VerificationMeta('sourceHref');
  @override
  late final GeneratedColumn<String> sourceHref = GeneratedColumn<String>(
      'source_href', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _originalFilenameMeta =
      const VerificationMeta('originalFilename');
  @override
  late final GeneratedColumn<String> originalFilename = GeneratedColumn<String>(
      'original_filename', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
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
        translatedTitle,
        originalContent,
        translatedContent,
        isTranslated,
        imageRefs,
        htmlPrefix,
        htmlSuffix,
        sourceHref,
        originalFilename,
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
    if (data.containsKey('translated_title')) {
      context.handle(
          _translatedTitleMeta,
          translatedTitle.isAcceptableOrUnknown(
              data['translated_title']!, _translatedTitleMeta));
    }
    if (data.containsKey('original_content')) {
      context.handle(
          _originalContentMeta,
          originalContent.isAcceptableOrUnknown(
              data['original_content']!, _originalContentMeta));
    }
    if (data.containsKey('translated_content')) {
      context.handle(
          _translatedContentMeta,
          translatedContent.isAcceptableOrUnknown(
              data['translated_content']!, _translatedContentMeta));
    } else if (isInserting) {
      context.missing(_translatedContentMeta);
    }
    if (data.containsKey('is_translated')) {
      context.handle(
          _isTranslatedMeta,
          isTranslated.isAcceptableOrUnknown(
              data['is_translated']!, _isTranslatedMeta));
    }
    if (data.containsKey('image_refs')) {
      context.handle(_imageRefsMeta,
          imageRefs.isAcceptableOrUnknown(data['image_refs']!, _imageRefsMeta));
    }
    if (data.containsKey('html_prefix')) {
      context.handle(
          _htmlPrefixMeta,
          htmlPrefix.isAcceptableOrUnknown(
              data['html_prefix']!, _htmlPrefixMeta));
    }
    if (data.containsKey('html_suffix')) {
      context.handle(
          _htmlSuffixMeta,
          htmlSuffix.isAcceptableOrUnknown(
              data['html_suffix']!, _htmlSuffixMeta));
    }
    if (data.containsKey('source_href')) {
      context.handle(
          _sourceHrefMeta,
          sourceHref.isAcceptableOrUnknown(
              data['source_href']!, _sourceHrefMeta));
    }
    if (data.containsKey('original_filename')) {
      context.handle(
          _originalFilenameMeta,
          originalFilename.isAcceptableOrUnknown(
              data['original_filename']!, _originalFilenameMeta));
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
      translatedTitle: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_title'])!,
      originalContent: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}original_content'])!,
      translatedContent: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_content'])!,
      isTranslated: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_translated'])!,
      imageRefs: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}image_refs'])!,
      htmlPrefix: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_prefix'])!,
      htmlSuffix: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_suffix'])!,
      sourceHref: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}source_href'])!,
      originalFilename: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}original_filename']),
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
  final String translatedTitle;
  final String originalContent;
  final String translatedContent;
  final bool isTranslated;
  final String imageRefs;
  final String htmlPrefix;
  final String htmlSuffix;
  final String sourceHref;
  final String? originalFilename;
  final DateTime translatedAt;
  final bool isExported;
  const TranslatedChapterData(
      {required this.id,
      required this.bookId,
      required this.chapterIndex,
      required this.chapterTitle,
      required this.translatedTitle,
      required this.originalContent,
      required this.translatedContent,
      required this.isTranslated,
      required this.imageRefs,
      required this.htmlPrefix,
      required this.htmlSuffix,
      required this.sourceHref,
      this.originalFilename,
      required this.translatedAt,
      required this.isExported});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['chapter_index'] = Variable<int>(chapterIndex);
    map['chapter_title'] = Variable<String>(chapterTitle);
    map['translated_title'] = Variable<String>(translatedTitle);
    map['original_content'] = Variable<String>(originalContent);
    map['translated_content'] = Variable<String>(translatedContent);
    map['is_translated'] = Variable<bool>(isTranslated);
    map['image_refs'] = Variable<String>(imageRefs);
    map['html_prefix'] = Variable<String>(htmlPrefix);
    map['html_suffix'] = Variable<String>(htmlSuffix);
    map['source_href'] = Variable<String>(sourceHref);
    if (!nullToAbsent || originalFilename != null) {
      map['original_filename'] = Variable<String>(originalFilename);
    }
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
      translatedTitle: Value(translatedTitle),
      originalContent: Value(originalContent),
      translatedContent: Value(translatedContent),
      isTranslated: Value(isTranslated),
      imageRefs: Value(imageRefs),
      htmlPrefix: Value(htmlPrefix),
      htmlSuffix: Value(htmlSuffix),
      sourceHref: Value(sourceHref),
      originalFilename: originalFilename == null && nullToAbsent
          ? const Value.absent()
          : Value(originalFilename),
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
      translatedTitle: serializer.fromJson<String>(json['translatedTitle']),
      originalContent: serializer.fromJson<String>(json['originalContent']),
      translatedContent: serializer.fromJson<String>(json['translatedContent']),
      isTranslated: serializer.fromJson<bool>(json['isTranslated']),
      imageRefs: serializer.fromJson<String>(json['imageRefs']),
      htmlPrefix: serializer.fromJson<String>(json['htmlPrefix']),
      htmlSuffix: serializer.fromJson<String>(json['htmlSuffix']),
      sourceHref: serializer.fromJson<String>(json['sourceHref']),
      originalFilename: serializer.fromJson<String?>(json['originalFilename']),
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
      'translatedTitle': serializer.toJson<String>(translatedTitle),
      'originalContent': serializer.toJson<String>(originalContent),
      'translatedContent': serializer.toJson<String>(translatedContent),
      'isTranslated': serializer.toJson<bool>(isTranslated),
      'imageRefs': serializer.toJson<String>(imageRefs),
      'htmlPrefix': serializer.toJson<String>(htmlPrefix),
      'htmlSuffix': serializer.toJson<String>(htmlSuffix),
      'sourceHref': serializer.toJson<String>(sourceHref),
      'originalFilename': serializer.toJson<String?>(originalFilename),
      'translatedAt': serializer.toJson<DateTime>(translatedAt),
      'isExported': serializer.toJson<bool>(isExported),
    };
  }

  TranslatedChapterData copyWith(
          {int? id,
          String? bookId,
          int? chapterIndex,
          String? chapterTitle,
          String? translatedTitle,
          String? originalContent,
          String? translatedContent,
          bool? isTranslated,
          String? imageRefs,
          String? htmlPrefix,
          String? htmlSuffix,
          String? sourceHref,
          Value<String?> originalFilename = const Value.absent(),
          DateTime? translatedAt,
          bool? isExported}) =>
      TranslatedChapterData(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        chapterTitle: chapterTitle ?? this.chapterTitle,
        translatedTitle: translatedTitle ?? this.translatedTitle,
        originalContent: originalContent ?? this.originalContent,
        translatedContent: translatedContent ?? this.translatedContent,
        isTranslated: isTranslated ?? this.isTranslated,
        imageRefs: imageRefs ?? this.imageRefs,
        htmlPrefix: htmlPrefix ?? this.htmlPrefix,
        htmlSuffix: htmlSuffix ?? this.htmlSuffix,
        sourceHref: sourceHref ?? this.sourceHref,
        originalFilename: originalFilename.present
            ? originalFilename.value
            : this.originalFilename,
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
      translatedTitle: data.translatedTitle.present
          ? data.translatedTitle.value
          : this.translatedTitle,
      originalContent: data.originalContent.present
          ? data.originalContent.value
          : this.originalContent,
      translatedContent: data.translatedContent.present
          ? data.translatedContent.value
          : this.translatedContent,
      isTranslated: data.isTranslated.present
          ? data.isTranslated.value
          : this.isTranslated,
      imageRefs: data.imageRefs.present ? data.imageRefs.value : this.imageRefs,
      htmlPrefix:
          data.htmlPrefix.present ? data.htmlPrefix.value : this.htmlPrefix,
      htmlSuffix:
          data.htmlSuffix.present ? data.htmlSuffix.value : this.htmlSuffix,
      sourceHref:
          data.sourceHref.present ? data.sourceHref.value : this.sourceHref,
      originalFilename: data.originalFilename.present
          ? data.originalFilename.value
          : this.originalFilename,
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
          ..write('translatedTitle: $translatedTitle, ')
          ..write('originalContent: $originalContent, ')
          ..write('translatedContent: $translatedContent, ')
          ..write('isTranslated: $isTranslated, ')
          ..write('imageRefs: $imageRefs, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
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
      translatedTitle,
      originalContent,
      translatedContent,
      isTranslated,
      imageRefs,
      htmlPrefix,
      htmlSuffix,
      sourceHref,
      originalFilename,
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
          other.translatedTitle == this.translatedTitle &&
          other.originalContent == this.originalContent &&
          other.translatedContent == this.translatedContent &&
          other.isTranslated == this.isTranslated &&
          other.imageRefs == this.imageRefs &&
          other.htmlPrefix == this.htmlPrefix &&
          other.htmlSuffix == this.htmlSuffix &&
          other.sourceHref == this.sourceHref &&
          other.originalFilename == this.originalFilename &&
          other.translatedAt == this.translatedAt &&
          other.isExported == this.isExported);
}

class TranslatedChaptersCompanion
    extends UpdateCompanion<TranslatedChapterData> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> chapterIndex;
  final Value<String> chapterTitle;
  final Value<String> translatedTitle;
  final Value<String> originalContent;
  final Value<String> translatedContent;
  final Value<bool> isTranslated;
  final Value<String> imageRefs;
  final Value<String> htmlPrefix;
  final Value<String> htmlSuffix;
  final Value<String> sourceHref;
  final Value<String?> originalFilename;
  final Value<DateTime> translatedAt;
  final Value<bool> isExported;
  const TranslatedChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.chapterTitle = const Value.absent(),
    this.translatedTitle = const Value.absent(),
    this.originalContent = const Value.absent(),
    this.translatedContent = const Value.absent(),
    this.isTranslated = const Value.absent(),
    this.imageRefs = const Value.absent(),
    this.htmlPrefix = const Value.absent(),
    this.htmlSuffix = const Value.absent(),
    this.sourceHref = const Value.absent(),
    this.originalFilename = const Value.absent(),
    this.translatedAt = const Value.absent(),
    this.isExported = const Value.absent(),
  });
  TranslatedChaptersCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int chapterIndex,
    required String chapterTitle,
    this.translatedTitle = const Value.absent(),
    this.originalContent = const Value.absent(),
    required String translatedContent,
    this.isTranslated = const Value.absent(),
    this.imageRefs = const Value.absent(),
    this.htmlPrefix = const Value.absent(),
    this.htmlSuffix = const Value.absent(),
    this.sourceHref = const Value.absent(),
    this.originalFilename = const Value.absent(),
    required DateTime translatedAt,
    this.isExported = const Value.absent(),
  })  : bookId = Value(bookId),
        chapterIndex = Value(chapterIndex),
        chapterTitle = Value(chapterTitle),
        translatedContent = Value(translatedContent),
        translatedAt = Value(translatedAt);
  static Insertable<TranslatedChapterData> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<int>? chapterIndex,
    Expression<String>? chapterTitle,
    Expression<String>? translatedTitle,
    Expression<String>? originalContent,
    Expression<String>? translatedContent,
    Expression<bool>? isTranslated,
    Expression<String>? imageRefs,
    Expression<String>? htmlPrefix,
    Expression<String>? htmlSuffix,
    Expression<String>? sourceHref,
    Expression<String>? originalFilename,
    Expression<DateTime>? translatedAt,
    Expression<bool>? isExported,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (chapterTitle != null) 'chapter_title': chapterTitle,
      if (translatedTitle != null) 'translated_title': translatedTitle,
      if (originalContent != null) 'original_content': originalContent,
      if (translatedContent != null) 'translated_content': translatedContent,
      if (isTranslated != null) 'is_translated': isTranslated,
      if (imageRefs != null) 'image_refs': imageRefs,
      if (htmlPrefix != null) 'html_prefix': htmlPrefix,
      if (htmlSuffix != null) 'html_suffix': htmlSuffix,
      if (sourceHref != null) 'source_href': sourceHref,
      if (originalFilename != null) 'original_filename': originalFilename,
      if (translatedAt != null) 'translated_at': translatedAt,
      if (isExported != null) 'is_exported': isExported,
    });
  }

  TranslatedChaptersCompanion copyWith(
      {Value<int>? id,
      Value<String>? bookId,
      Value<int>? chapterIndex,
      Value<String>? chapterTitle,
      Value<String>? translatedTitle,
      Value<String>? originalContent,
      Value<String>? translatedContent,
      Value<bool>? isTranslated,
      Value<String>? imageRefs,
      Value<String>? htmlPrefix,
      Value<String>? htmlSuffix,
      Value<String>? sourceHref,
      Value<String?>? originalFilename,
      Value<DateTime>? translatedAt,
      Value<bool>? isExported}) {
    return TranslatedChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      chapterTitle: chapterTitle ?? this.chapterTitle,
      translatedTitle: translatedTitle ?? this.translatedTitle,
      originalContent: originalContent ?? this.originalContent,
      translatedContent: translatedContent ?? this.translatedContent,
      isTranslated: isTranslated ?? this.isTranslated,
      imageRefs: imageRefs ?? this.imageRefs,
      htmlPrefix: htmlPrefix ?? this.htmlPrefix,
      htmlSuffix: htmlSuffix ?? this.htmlSuffix,
      sourceHref: sourceHref ?? this.sourceHref,
      originalFilename: originalFilename ?? this.originalFilename,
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
    if (translatedTitle.present) {
      map['translated_title'] = Variable<String>(translatedTitle.value);
    }
    if (originalContent.present) {
      map['original_content'] = Variable<String>(originalContent.value);
    }
    if (translatedContent.present) {
      map['translated_content'] = Variable<String>(translatedContent.value);
    }
    if (isTranslated.present) {
      map['is_translated'] = Variable<bool>(isTranslated.value);
    }
    if (imageRefs.present) {
      map['image_refs'] = Variable<String>(imageRefs.value);
    }
    if (htmlPrefix.present) {
      map['html_prefix'] = Variable<String>(htmlPrefix.value);
    }
    if (htmlSuffix.present) {
      map['html_suffix'] = Variable<String>(htmlSuffix.value);
    }
    if (sourceHref.present) {
      map['source_href'] = Variable<String>(sourceHref.value);
    }
    if (originalFilename.present) {
      map['original_filename'] = Variable<String>(originalFilename.value);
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
          ..write('translatedTitle: $translatedTitle, ')
          ..write('originalContent: $originalContent, ')
          ..write('translatedContent: $translatedContent, ')
          ..write('isTranslated: $isTranslated, ')
          ..write('imageRefs: $imageRefs, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
          ..write('translatedAt: $translatedAt, ')
          ..write('isExported: $isExported')
          ..write(')'))
        .toString();
  }
}

class $BooksTable extends Books with TableInfo<$BooksTable, Book> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BooksTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _translatedTitleMeta =
      const VerificationMeta('translatedTitle');
  @override
  late final GeneratedColumn<String> translatedTitle = GeneratedColumn<String>(
      'translated_title', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _translatedAuthorMeta =
      const VerificationMeta('translatedAuthor');
  @override
  late final GeneratedColumn<String> translatedAuthor = GeneratedColumn<String>(
      'translated_author', aliasedName, true,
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
        epubPath,
        yamlPath,
        translatedTitle,
        translatedAuthor,
        createdAt,
        lastAccessedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'books';
  @override
  VerificationContext validateIntegrity(Insertable<Book> instance,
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
    if (data.containsKey('epub_path')) {
      context.handle(_epubPathMeta,
          epubPath.isAcceptableOrUnknown(data['epub_path']!, _epubPathMeta));
    }
    if (data.containsKey('yaml_path')) {
      context.handle(_yamlPathMeta,
          yamlPath.isAcceptableOrUnknown(data['yaml_path']!, _yamlPathMeta));
    }
    if (data.containsKey('translated_title')) {
      context.handle(
          _translatedTitleMeta,
          translatedTitle.isAcceptableOrUnknown(
              data['translated_title']!, _translatedTitleMeta));
    }
    if (data.containsKey('translated_author')) {
      context.handle(
          _translatedAuthorMeta,
          translatedAuthor.isAcceptableOrUnknown(
              data['translated_author']!, _translatedAuthorMeta));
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
  Book map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Book(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      author: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}author']),
      language: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}language'])!,
      epubPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}epub_path']),
      yamlPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}yaml_path']),
      translatedTitle: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_title']),
      translatedAuthor: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_author']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      lastAccessedAt: attachedDatabase.typeMapping.read(
          DriftSqlType.dateTime, data['${effectivePrefix}last_accessed_at'])!,
    );
  }

  @override
  $BooksTable createAlias(String alias) {
    return $BooksTable(attachedDatabase, alias);
  }
}

class Book extends DataClass implements Insertable<Book> {
  /// Unique book identifier
  final String id;

  /// Book title
  final String title;

  /// Book author (nullable)
  final String? author;

  /// Source language
  final String language;

  /// Path to original EPUB file (nullable)
  final String? epubPath;

  /// Path to glossary YAML (nullable)
  final String? yamlPath;

  /// Translated book title (nullable)
  final String? translatedTitle;

  /// Translated book author (nullable)
  final String? translatedAuthor;

  /// Creation timestamp
  final DateTime createdAt;

  /// Last access timestamp
  final DateTime lastAccessedAt;
  const Book(
      {required this.id,
      required this.title,
      this.author,
      required this.language,
      this.epubPath,
      this.yamlPath,
      this.translatedTitle,
      this.translatedAuthor,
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
    if (!nullToAbsent || epubPath != null) {
      map['epub_path'] = Variable<String>(epubPath);
    }
    if (!nullToAbsent || yamlPath != null) {
      map['yaml_path'] = Variable<String>(yamlPath);
    }
    if (!nullToAbsent || translatedTitle != null) {
      map['translated_title'] = Variable<String>(translatedTitle);
    }
    if (!nullToAbsent || translatedAuthor != null) {
      map['translated_author'] = Variable<String>(translatedAuthor);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['last_accessed_at'] = Variable<DateTime>(lastAccessedAt);
    return map;
  }

  BooksCompanion toCompanion(bool nullToAbsent) {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author:
          author == null && nullToAbsent ? const Value.absent() : Value(author),
      language: Value(language),
      epubPath: epubPath == null && nullToAbsent
          ? const Value.absent()
          : Value(epubPath),
      yamlPath: yamlPath == null && nullToAbsent
          ? const Value.absent()
          : Value(yamlPath),
      translatedTitle: translatedTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedTitle),
      translatedAuthor: translatedAuthor == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedAuthor),
      createdAt: Value(createdAt),
      lastAccessedAt: Value(lastAccessedAt),
    );
  }

  factory Book.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Book(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String?>(json['author']),
      language: serializer.fromJson<String>(json['language']),
      epubPath: serializer.fromJson<String?>(json['epubPath']),
      yamlPath: serializer.fromJson<String?>(json['yamlPath']),
      translatedTitle: serializer.fromJson<String?>(json['translatedTitle']),
      translatedAuthor: serializer.fromJson<String?>(json['translatedAuthor']),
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
      'epubPath': serializer.toJson<String?>(epubPath),
      'yamlPath': serializer.toJson<String?>(yamlPath),
      'translatedTitle': serializer.toJson<String?>(translatedTitle),
      'translatedAuthor': serializer.toJson<String?>(translatedAuthor),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'lastAccessedAt': serializer.toJson<DateTime>(lastAccessedAt),
    };
  }

  Book copyWith(
          {String? id,
          String? title,
          Value<String?> author = const Value.absent(),
          String? language,
          Value<String?> epubPath = const Value.absent(),
          Value<String?> yamlPath = const Value.absent(),
          Value<String?> translatedTitle = const Value.absent(),
          Value<String?> translatedAuthor = const Value.absent(),
          DateTime? createdAt,
          DateTime? lastAccessedAt}) =>
      Book(
        id: id ?? this.id,
        title: title ?? this.title,
        author: author.present ? author.value : this.author,
        language: language ?? this.language,
        epubPath: epubPath.present ? epubPath.value : this.epubPath,
        yamlPath: yamlPath.present ? yamlPath.value : this.yamlPath,
        translatedTitle: translatedTitle.present
            ? translatedTitle.value
            : this.translatedTitle,
        translatedAuthor: translatedAuthor.present
            ? translatedAuthor.value
            : this.translatedAuthor,
        createdAt: createdAt ?? this.createdAt,
        lastAccessedAt: lastAccessedAt ?? this.lastAccessedAt,
      );
  Book copyWithCompanion(BooksCompanion data) {
    return Book(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      language: data.language.present ? data.language.value : this.language,
      epubPath: data.epubPath.present ? data.epubPath.value : this.epubPath,
      yamlPath: data.yamlPath.present ? data.yamlPath.value : this.yamlPath,
      translatedTitle: data.translatedTitle.present
          ? data.translatedTitle.value
          : this.translatedTitle,
      translatedAuthor: data.translatedAuthor.present
          ? data.translatedAuthor.value
          : this.translatedAuthor,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      lastAccessedAt: data.lastAccessedAt.present
          ? data.lastAccessedAt.value
          : this.lastAccessedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Book(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('language: $language, ')
          ..write('epubPath: $epubPath, ')
          ..write('yamlPath: $yamlPath, ')
          ..write('translatedTitle: $translatedTitle, ')
          ..write('translatedAuthor: $translatedAuthor, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastAccessedAt: $lastAccessedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title, author, language, epubPath,
      yamlPath, translatedTitle, translatedAuthor, createdAt, lastAccessedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Book &&
          other.id == this.id &&
          other.title == this.title &&
          other.author == this.author &&
          other.language == this.language &&
          other.epubPath == this.epubPath &&
          other.yamlPath == this.yamlPath &&
          other.translatedTitle == this.translatedTitle &&
          other.translatedAuthor == this.translatedAuthor &&
          other.createdAt == this.createdAt &&
          other.lastAccessedAt == this.lastAccessedAt);
}

class BooksCompanion extends UpdateCompanion<Book> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> author;
  final Value<String> language;
  final Value<String?> epubPath;
  final Value<String?> yamlPath;
  final Value<String?> translatedTitle;
  final Value<String?> translatedAuthor;
  final Value<DateTime> createdAt;
  final Value<DateTime> lastAccessedAt;
  final Value<int> rowid;
  const BooksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.language = const Value.absent(),
    this.epubPath = const Value.absent(),
    this.yamlPath = const Value.absent(),
    this.translatedTitle = const Value.absent(),
    this.translatedAuthor = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.lastAccessedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BooksCompanion.insert({
    required String id,
    required String title,
    this.author = const Value.absent(),
    required String language,
    this.epubPath = const Value.absent(),
    this.yamlPath = const Value.absent(),
    this.translatedTitle = const Value.absent(),
    this.translatedAuthor = const Value.absent(),
    required DateTime createdAt,
    required DateTime lastAccessedAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        title = Value(title),
        language = Value(language),
        createdAt = Value(createdAt),
        lastAccessedAt = Value(lastAccessedAt);
  static Insertable<Book> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? author,
    Expression<String>? language,
    Expression<String>? epubPath,
    Expression<String>? yamlPath,
    Expression<String>? translatedTitle,
    Expression<String>? translatedAuthor,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? lastAccessedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (language != null) 'language': language,
      if (epubPath != null) 'epub_path': epubPath,
      if (yamlPath != null) 'yaml_path': yamlPath,
      if (translatedTitle != null) 'translated_title': translatedTitle,
      if (translatedAuthor != null) 'translated_author': translatedAuthor,
      if (createdAt != null) 'created_at': createdAt,
      if (lastAccessedAt != null) 'last_accessed_at': lastAccessedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BooksCompanion copyWith(
      {Value<String>? id,
      Value<String>? title,
      Value<String?>? author,
      Value<String>? language,
      Value<String?>? epubPath,
      Value<String?>? yamlPath,
      Value<String?>? translatedTitle,
      Value<String?>? translatedAuthor,
      Value<DateTime>? createdAt,
      Value<DateTime>? lastAccessedAt,
      Value<int>? rowid}) {
    return BooksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      language: language ?? this.language,
      epubPath: epubPath ?? this.epubPath,
      yamlPath: yamlPath ?? this.yamlPath,
      translatedTitle: translatedTitle ?? this.translatedTitle,
      translatedAuthor: translatedAuthor ?? this.translatedAuthor,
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
    if (epubPath.present) {
      map['epub_path'] = Variable<String>(epubPath.value);
    }
    if (yamlPath.present) {
      map['yaml_path'] = Variable<String>(yamlPath.value);
    }
    if (translatedTitle.present) {
      map['translated_title'] = Variable<String>(translatedTitle.value);
    }
    if (translatedAuthor.present) {
      map['translated_author'] = Variable<String>(translatedAuthor.value);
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
    return (StringBuffer('BooksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('language: $language, ')
          ..write('epubPath: $epubPath, ')
          ..write('yamlPath: $yamlPath, ')
          ..write('translatedTitle: $translatedTitle, ')
          ..write('translatedAuthor: $translatedAuthor, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastAccessedAt: $lastAccessedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChaptersTable extends Chapters with TableInfo<$ChaptersTable, Chapter> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChaptersTable(this.attachedDatabase, [this._alias]);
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
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _chapterIndexMeta =
      const VerificationMeta('chapterIndex');
  @override
  late final GeneratedColumn<int> chapterIndex = GeneratedColumn<int>(
      'chapter_index', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _translatedTitleMeta =
      const VerificationMeta('translatedTitle');
  @override
  late final GeneratedColumn<String> translatedTitle = GeneratedColumn<String>(
      'translated_title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _htmlPrefixMeta =
      const VerificationMeta('htmlPrefix');
  @override
  late final GeneratedColumn<String> htmlPrefix = GeneratedColumn<String>(
      'html_prefix', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _htmlSuffixMeta =
      const VerificationMeta('htmlSuffix');
  @override
  late final GeneratedColumn<String> htmlSuffix = GeneratedColumn<String>(
      'html_suffix', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sourceHrefMeta =
      const VerificationMeta('sourceHref');
  @override
  late final GeneratedColumn<String> sourceHref = GeneratedColumn<String>(
      'source_href', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _originalFilenameMeta =
      const VerificationMeta('originalFilename');
  @override
  late final GeneratedColumn<String> originalFilename = GeneratedColumn<String>(
      'original_filename', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _imageRefsMeta =
      const VerificationMeta('imageRefs');
  @override
  late final GeneratedColumn<String> imageRefs = GeneratedColumn<String>(
      'image_refs', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        bookId,
        chapterIndex,
        title,
        translatedTitle,
        htmlPrefix,
        htmlSuffix,
        sourceHref,
        originalFilename,
        imageRefs
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapters';
  @override
  VerificationContext validateIntegrity(Insertable<Chapter> instance,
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
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('translated_title')) {
      context.handle(
          _translatedTitleMeta,
          translatedTitle.isAcceptableOrUnknown(
              data['translated_title']!, _translatedTitleMeta));
    } else if (isInserting) {
      context.missing(_translatedTitleMeta);
    }
    if (data.containsKey('html_prefix')) {
      context.handle(
          _htmlPrefixMeta,
          htmlPrefix.isAcceptableOrUnknown(
              data['html_prefix']!, _htmlPrefixMeta));
    } else if (isInserting) {
      context.missing(_htmlPrefixMeta);
    }
    if (data.containsKey('html_suffix')) {
      context.handle(
          _htmlSuffixMeta,
          htmlSuffix.isAcceptableOrUnknown(
              data['html_suffix']!, _htmlSuffixMeta));
    } else if (isInserting) {
      context.missing(_htmlSuffixMeta);
    }
    if (data.containsKey('source_href')) {
      context.handle(
          _sourceHrefMeta,
          sourceHref.isAcceptableOrUnknown(
              data['source_href']!, _sourceHrefMeta));
    } else if (isInserting) {
      context.missing(_sourceHrefMeta);
    }
    if (data.containsKey('original_filename')) {
      context.handle(
          _originalFilenameMeta,
          originalFilename.isAcceptableOrUnknown(
              data['original_filename']!, _originalFilenameMeta));
    }
    if (data.containsKey('image_refs')) {
      context.handle(_imageRefsMeta,
          imageRefs.isAcceptableOrUnknown(data['image_refs']!, _imageRefsMeta));
    } else if (isInserting) {
      context.missing(_imageRefsMeta);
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
  Chapter map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Chapter(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}book_id'])!,
      chapterIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chapter_index'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      translatedTitle: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_title'])!,
      htmlPrefix: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_prefix'])!,
      htmlSuffix: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_suffix'])!,
      sourceHref: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}source_href'])!,
      originalFilename: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}original_filename']),
      imageRefs: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}image_refs'])!,
    );
  }

  @override
  $ChaptersTable createAlias(String alias) {
    return $ChaptersTable(attachedDatabase, alias);
  }
}

class Chapter extends DataClass implements Insertable<Chapter> {
  /// Auto-increment primary key
  final int id;

  /// Foreign key to books table
  final String bookId;

  /// Sequential chapter number within book
  final int chapterIndex;

  /// Original chapter title
  final String title;

  /// Translated chapter title
  final String translatedTitle;

  /// HTML content before body
  final String htmlPrefix;

  /// HTML content after body
  final String htmlSuffix;

  /// Original EPUB file reference
  final String sourceHref;

  /// Original file name (nullable)
  final String? originalFilename;

  /// JSON array of image references
  final String imageRefs;
  const Chapter(
      {required this.id,
      required this.bookId,
      required this.chapterIndex,
      required this.title,
      required this.translatedTitle,
      required this.htmlPrefix,
      required this.htmlSuffix,
      required this.sourceHref,
      this.originalFilename,
      required this.imageRefs});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['chapter_index'] = Variable<int>(chapterIndex);
    map['title'] = Variable<String>(title);
    map['translated_title'] = Variable<String>(translatedTitle);
    map['html_prefix'] = Variable<String>(htmlPrefix);
    map['html_suffix'] = Variable<String>(htmlSuffix);
    map['source_href'] = Variable<String>(sourceHref);
    if (!nullToAbsent || originalFilename != null) {
      map['original_filename'] = Variable<String>(originalFilename);
    }
    map['image_refs'] = Variable<String>(imageRefs);
    return map;
  }

  ChaptersCompanion toCompanion(bool nullToAbsent) {
    return ChaptersCompanion(
      id: Value(id),
      bookId: Value(bookId),
      chapterIndex: Value(chapterIndex),
      title: Value(title),
      translatedTitle: Value(translatedTitle),
      htmlPrefix: Value(htmlPrefix),
      htmlSuffix: Value(htmlSuffix),
      sourceHref: Value(sourceHref),
      originalFilename: originalFilename == null && nullToAbsent
          ? const Value.absent()
          : Value(originalFilename),
      imageRefs: Value(imageRefs),
    );
  }

  factory Chapter.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Chapter(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      chapterIndex: serializer.fromJson<int>(json['chapterIndex']),
      title: serializer.fromJson<String>(json['title']),
      translatedTitle: serializer.fromJson<String>(json['translatedTitle']),
      htmlPrefix: serializer.fromJson<String>(json['htmlPrefix']),
      htmlSuffix: serializer.fromJson<String>(json['htmlSuffix']),
      sourceHref: serializer.fromJson<String>(json['sourceHref']),
      originalFilename: serializer.fromJson<String?>(json['originalFilename']),
      imageRefs: serializer.fromJson<String>(json['imageRefs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'chapterIndex': serializer.toJson<int>(chapterIndex),
      'title': serializer.toJson<String>(title),
      'translatedTitle': serializer.toJson<String>(translatedTitle),
      'htmlPrefix': serializer.toJson<String>(htmlPrefix),
      'htmlSuffix': serializer.toJson<String>(htmlSuffix),
      'sourceHref': serializer.toJson<String>(sourceHref),
      'originalFilename': serializer.toJson<String?>(originalFilename),
      'imageRefs': serializer.toJson<String>(imageRefs),
    };
  }

  Chapter copyWith(
          {int? id,
          String? bookId,
          int? chapterIndex,
          String? title,
          String? translatedTitle,
          String? htmlPrefix,
          String? htmlSuffix,
          String? sourceHref,
          Value<String?> originalFilename = const Value.absent(),
          String? imageRefs}) =>
      Chapter(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        chapterIndex: chapterIndex ?? this.chapterIndex,
        title: title ?? this.title,
        translatedTitle: translatedTitle ?? this.translatedTitle,
        htmlPrefix: htmlPrefix ?? this.htmlPrefix,
        htmlSuffix: htmlSuffix ?? this.htmlSuffix,
        sourceHref: sourceHref ?? this.sourceHref,
        originalFilename: originalFilename.present
            ? originalFilename.value
            : this.originalFilename,
        imageRefs: imageRefs ?? this.imageRefs,
      );
  Chapter copyWithCompanion(ChaptersCompanion data) {
    return Chapter(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      chapterIndex: data.chapterIndex.present
          ? data.chapterIndex.value
          : this.chapterIndex,
      title: data.title.present ? data.title.value : this.title,
      translatedTitle: data.translatedTitle.present
          ? data.translatedTitle.value
          : this.translatedTitle,
      htmlPrefix:
          data.htmlPrefix.present ? data.htmlPrefix.value : this.htmlPrefix,
      htmlSuffix:
          data.htmlSuffix.present ? data.htmlSuffix.value : this.htmlSuffix,
      sourceHref:
          data.sourceHref.present ? data.sourceHref.value : this.sourceHref,
      originalFilename: data.originalFilename.present
          ? data.originalFilename.value
          : this.originalFilename,
      imageRefs: data.imageRefs.present ? data.imageRefs.value : this.imageRefs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Chapter(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('title: $title, ')
          ..write('translatedTitle: $translatedTitle, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
          ..write('imageRefs: $imageRefs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      bookId,
      chapterIndex,
      title,
      translatedTitle,
      htmlPrefix,
      htmlSuffix,
      sourceHref,
      originalFilename,
      imageRefs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Chapter &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.chapterIndex == this.chapterIndex &&
          other.title == this.title &&
          other.translatedTitle == this.translatedTitle &&
          other.htmlPrefix == this.htmlPrefix &&
          other.htmlSuffix == this.htmlSuffix &&
          other.sourceHref == this.sourceHref &&
          other.originalFilename == this.originalFilename &&
          other.imageRefs == this.imageRefs);
}

class ChaptersCompanion extends UpdateCompanion<Chapter> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> chapterIndex;
  final Value<String> title;
  final Value<String> translatedTitle;
  final Value<String> htmlPrefix;
  final Value<String> htmlSuffix;
  final Value<String> sourceHref;
  final Value<String?> originalFilename;
  final Value<String> imageRefs;
  const ChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.title = const Value.absent(),
    this.translatedTitle = const Value.absent(),
    this.htmlPrefix = const Value.absent(),
    this.htmlSuffix = const Value.absent(),
    this.sourceHref = const Value.absent(),
    this.originalFilename = const Value.absent(),
    this.imageRefs = const Value.absent(),
  });
  ChaptersCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int chapterIndex,
    required String title,
    required String translatedTitle,
    required String htmlPrefix,
    required String htmlSuffix,
    required String sourceHref,
    this.originalFilename = const Value.absent(),
    required String imageRefs,
  })  : bookId = Value(bookId),
        chapterIndex = Value(chapterIndex),
        title = Value(title),
        translatedTitle = Value(translatedTitle),
        htmlPrefix = Value(htmlPrefix),
        htmlSuffix = Value(htmlSuffix),
        sourceHref = Value(sourceHref),
        imageRefs = Value(imageRefs);
  static Insertable<Chapter> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<int>? chapterIndex,
    Expression<String>? title,
    Expression<String>? translatedTitle,
    Expression<String>? htmlPrefix,
    Expression<String>? htmlSuffix,
    Expression<String>? sourceHref,
    Expression<String>? originalFilename,
    Expression<String>? imageRefs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (title != null) 'title': title,
      if (translatedTitle != null) 'translated_title': translatedTitle,
      if (htmlPrefix != null) 'html_prefix': htmlPrefix,
      if (htmlSuffix != null) 'html_suffix': htmlSuffix,
      if (sourceHref != null) 'source_href': sourceHref,
      if (originalFilename != null) 'original_filename': originalFilename,
      if (imageRefs != null) 'image_refs': imageRefs,
    });
  }

  ChaptersCompanion copyWith(
      {Value<int>? id,
      Value<String>? bookId,
      Value<int>? chapterIndex,
      Value<String>? title,
      Value<String>? translatedTitle,
      Value<String>? htmlPrefix,
      Value<String>? htmlSuffix,
      Value<String>? sourceHref,
      Value<String?>? originalFilename,
      Value<String>? imageRefs}) {
    return ChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      title: title ?? this.title,
      translatedTitle: translatedTitle ?? this.translatedTitle,
      htmlPrefix: htmlPrefix ?? this.htmlPrefix,
      htmlSuffix: htmlSuffix ?? this.htmlSuffix,
      sourceHref: sourceHref ?? this.sourceHref,
      originalFilename: originalFilename ?? this.originalFilename,
      imageRefs: imageRefs ?? this.imageRefs,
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
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (translatedTitle.present) {
      map['translated_title'] = Variable<String>(translatedTitle.value);
    }
    if (htmlPrefix.present) {
      map['html_prefix'] = Variable<String>(htmlPrefix.value);
    }
    if (htmlSuffix.present) {
      map['html_suffix'] = Variable<String>(htmlSuffix.value);
    }
    if (sourceHref.present) {
      map['source_href'] = Variable<String>(sourceHref.value);
    }
    if (originalFilename.present) {
      map['original_filename'] = Variable<String>(originalFilename.value);
    }
    if (imageRefs.present) {
      map['image_refs'] = Variable<String>(imageRefs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChaptersCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterIndex: $chapterIndex, ')
          ..write('title: $title, ')
          ..write('translatedTitle: $translatedTitle, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
          ..write('imageRefs: $imageRefs')
          ..write(')'))
        .toString();
  }
}

class $BatchesTable extends Batches
    with TableInfo<$BatchesTable, TranslationBatch> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BatchesTable(this.attachedDatabase, [this._alias]);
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
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES books (id) ON DELETE CASCADE'));
  static const VerificationMeta _batchIndexMeta =
      const VerificationMeta('batchIndex');
  @override
  late final GeneratedColumn<int> batchIndex = GeneratedColumn<int>(
      'batch_index', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _batchTypeMeta =
      const VerificationMeta('batchType');
  @override
  late final GeneratedColumn<String> batchType = GeneratedColumn<String>(
      'batch_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _originalTextMeta =
      const VerificationMeta('originalText');
  @override
  late final GeneratedColumn<String> originalText = GeneratedColumn<String>(
      'original_text', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _translatedTextMeta =
      const VerificationMeta('translatedText');
  @override
  late final GeneratedColumn<String> translatedText = GeneratedColumn<String>(
      'translated_text', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isTranslatedMeta =
      const VerificationMeta('isTranslated');
  @override
  late final GeneratedColumn<bool> isTranslated = GeneratedColumn<bool>(
      'is_translated', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("is_translated" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _translatedAtMeta =
      const VerificationMeta('translatedAt');
  @override
  late final GeneratedColumn<DateTime> translatedAt = GeneratedColumn<DateTime>(
      'translated_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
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
        batchIndex,
        batchType,
        originalText,
        translatedText,
        isTranslated,
        translatedAt,
        isExported
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'batches';
  @override
  VerificationContext validateIntegrity(Insertable<TranslationBatch> instance,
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
    if (data.containsKey('batch_index')) {
      context.handle(
          _batchIndexMeta,
          batchIndex.isAcceptableOrUnknown(
              data['batch_index']!, _batchIndexMeta));
    } else if (isInserting) {
      context.missing(_batchIndexMeta);
    }
    if (data.containsKey('batch_type')) {
      context.handle(_batchTypeMeta,
          batchType.isAcceptableOrUnknown(data['batch_type']!, _batchTypeMeta));
    } else if (isInserting) {
      context.missing(_batchTypeMeta);
    }
    if (data.containsKey('original_text')) {
      context.handle(
          _originalTextMeta,
          originalText.isAcceptableOrUnknown(
              data['original_text']!, _originalTextMeta));
    } else if (isInserting) {
      context.missing(_originalTextMeta);
    }
    if (data.containsKey('translated_text')) {
      context.handle(
          _translatedTextMeta,
          translatedText.isAcceptableOrUnknown(
              data['translated_text']!, _translatedTextMeta));
    } else if (isInserting) {
      context.missing(_translatedTextMeta);
    }
    if (data.containsKey('is_translated')) {
      context.handle(
          _isTranslatedMeta,
          isTranslated.isAcceptableOrUnknown(
              data['is_translated']!, _isTranslatedMeta));
    }
    if (data.containsKey('translated_at')) {
      context.handle(
          _translatedAtMeta,
          translatedAt.isAcceptableOrUnknown(
              data['translated_at']!, _translatedAtMeta));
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
        {bookId, batchIndex},
      ];
  @override
  TranslationBatch map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TranslationBatch(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      bookId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}book_id'])!,
      batchIndex: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}batch_index'])!,
      batchType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}batch_type'])!,
      originalText: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}original_text'])!,
      translatedText: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}translated_text'])!,
      isTranslated: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_translated'])!,
      translatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}translated_at']),
      isExported: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_exported'])!,
    );
  }

  @override
  $BatchesTable createAlias(String alias) {
    return $BatchesTable(attachedDatabase, alias);
  }
}

class TranslationBatch extends DataClass
    implements Insertable<TranslationBatch> {
  /// Auto-increment primary key
  final int id;

  /// Foreign key to books table
  final String bookId;

  /// Sequential batch number within book
  final int batchIndex;

  /// Batch type: 'metadata' or 'content'
  final String batchType;

  /// Original content to translate
  final String originalText;

  /// Translated content
  final String translatedText;

  /// Translation completion status
  final bool isTranslated;

  /// Translation timestamp (nullable)
  final DateTime? translatedAt;

  /// Export status
  final bool isExported;
  const TranslationBatch(
      {required this.id,
      required this.bookId,
      required this.batchIndex,
      required this.batchType,
      required this.originalText,
      required this.translatedText,
      required this.isTranslated,
      this.translatedAt,
      required this.isExported});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['batch_index'] = Variable<int>(batchIndex);
    map['batch_type'] = Variable<String>(batchType);
    map['original_text'] = Variable<String>(originalText);
    map['translated_text'] = Variable<String>(translatedText);
    map['is_translated'] = Variable<bool>(isTranslated);
    if (!nullToAbsent || translatedAt != null) {
      map['translated_at'] = Variable<DateTime>(translatedAt);
    }
    map['is_exported'] = Variable<bool>(isExported);
    return map;
  }

  BatchesCompanion toCompanion(bool nullToAbsent) {
    return BatchesCompanion(
      id: Value(id),
      bookId: Value(bookId),
      batchIndex: Value(batchIndex),
      batchType: Value(batchType),
      originalText: Value(originalText),
      translatedText: Value(translatedText),
      isTranslated: Value(isTranslated),
      translatedAt: translatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedAt),
      isExported: Value(isExported),
    );
  }

  factory TranslationBatch.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TranslationBatch(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      batchIndex: serializer.fromJson<int>(json['batchIndex']),
      batchType: serializer.fromJson<String>(json['batchType']),
      originalText: serializer.fromJson<String>(json['originalText']),
      translatedText: serializer.fromJson<String>(json['translatedText']),
      isTranslated: serializer.fromJson<bool>(json['isTranslated']),
      translatedAt: serializer.fromJson<DateTime?>(json['translatedAt']),
      isExported: serializer.fromJson<bool>(json['isExported']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'batchIndex': serializer.toJson<int>(batchIndex),
      'batchType': serializer.toJson<String>(batchType),
      'originalText': serializer.toJson<String>(originalText),
      'translatedText': serializer.toJson<String>(translatedText),
      'isTranslated': serializer.toJson<bool>(isTranslated),
      'translatedAt': serializer.toJson<DateTime?>(translatedAt),
      'isExported': serializer.toJson<bool>(isExported),
    };
  }

  TranslationBatch copyWith(
          {int? id,
          String? bookId,
          int? batchIndex,
          String? batchType,
          String? originalText,
          String? translatedText,
          bool? isTranslated,
          Value<DateTime?> translatedAt = const Value.absent(),
          bool? isExported}) =>
      TranslationBatch(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        batchIndex: batchIndex ?? this.batchIndex,
        batchType: batchType ?? this.batchType,
        originalText: originalText ?? this.originalText,
        translatedText: translatedText ?? this.translatedText,
        isTranslated: isTranslated ?? this.isTranslated,
        translatedAt:
            translatedAt.present ? translatedAt.value : this.translatedAt,
        isExported: isExported ?? this.isExported,
      );
  TranslationBatch copyWithCompanion(BatchesCompanion data) {
    return TranslationBatch(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      batchIndex:
          data.batchIndex.present ? data.batchIndex.value : this.batchIndex,
      batchType: data.batchType.present ? data.batchType.value : this.batchType,
      originalText: data.originalText.present
          ? data.originalText.value
          : this.originalText,
      translatedText: data.translatedText.present
          ? data.translatedText.value
          : this.translatedText,
      isTranslated: data.isTranslated.present
          ? data.isTranslated.value
          : this.isTranslated,
      translatedAt: data.translatedAt.present
          ? data.translatedAt.value
          : this.translatedAt,
      isExported:
          data.isExported.present ? data.isExported.value : this.isExported,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TranslationBatch(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('batchIndex: $batchIndex, ')
          ..write('batchType: $batchType, ')
          ..write('originalText: $originalText, ')
          ..write('translatedText: $translatedText, ')
          ..write('isTranslated: $isTranslated, ')
          ..write('translatedAt: $translatedAt, ')
          ..write('isExported: $isExported')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, batchIndex, batchType,
      originalText, translatedText, isTranslated, translatedAt, isExported);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TranslationBatch &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.batchIndex == this.batchIndex &&
          other.batchType == this.batchType &&
          other.originalText == this.originalText &&
          other.translatedText == this.translatedText &&
          other.isTranslated == this.isTranslated &&
          other.translatedAt == this.translatedAt &&
          other.isExported == this.isExported);
}

class BatchesCompanion extends UpdateCompanion<TranslationBatch> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> batchIndex;
  final Value<String> batchType;
  final Value<String> originalText;
  final Value<String> translatedText;
  final Value<bool> isTranslated;
  final Value<DateTime?> translatedAt;
  final Value<bool> isExported;
  const BatchesCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.batchIndex = const Value.absent(),
    this.batchType = const Value.absent(),
    this.originalText = const Value.absent(),
    this.translatedText = const Value.absent(),
    this.isTranslated = const Value.absent(),
    this.translatedAt = const Value.absent(),
    this.isExported = const Value.absent(),
  });
  BatchesCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int batchIndex,
    required String batchType,
    required String originalText,
    required String translatedText,
    this.isTranslated = const Value.absent(),
    this.translatedAt = const Value.absent(),
    this.isExported = const Value.absent(),
  })  : bookId = Value(bookId),
        batchIndex = Value(batchIndex),
        batchType = Value(batchType),
        originalText = Value(originalText),
        translatedText = Value(translatedText);
  static Insertable<TranslationBatch> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<int>? batchIndex,
    Expression<String>? batchType,
    Expression<String>? originalText,
    Expression<String>? translatedText,
    Expression<bool>? isTranslated,
    Expression<DateTime>? translatedAt,
    Expression<bool>? isExported,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (batchIndex != null) 'batch_index': batchIndex,
      if (batchType != null) 'batch_type': batchType,
      if (originalText != null) 'original_text': originalText,
      if (translatedText != null) 'translated_text': translatedText,
      if (isTranslated != null) 'is_translated': isTranslated,
      if (translatedAt != null) 'translated_at': translatedAt,
      if (isExported != null) 'is_exported': isExported,
    });
  }

  BatchesCompanion copyWith(
      {Value<int>? id,
      Value<String>? bookId,
      Value<int>? batchIndex,
      Value<String>? batchType,
      Value<String>? originalText,
      Value<String>? translatedText,
      Value<bool>? isTranslated,
      Value<DateTime?>? translatedAt,
      Value<bool>? isExported}) {
    return BatchesCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      batchIndex: batchIndex ?? this.batchIndex,
      batchType: batchType ?? this.batchType,
      originalText: originalText ?? this.originalText,
      translatedText: translatedText ?? this.translatedText,
      isTranslated: isTranslated ?? this.isTranslated,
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
    if (batchIndex.present) {
      map['batch_index'] = Variable<int>(batchIndex.value);
    }
    if (batchType.present) {
      map['batch_type'] = Variable<String>(batchType.value);
    }
    if (originalText.present) {
      map['original_text'] = Variable<String>(originalText.value);
    }
    if (translatedText.present) {
      map['translated_text'] = Variable<String>(translatedText.value);
    }
    if (isTranslated.present) {
      map['is_translated'] = Variable<bool>(isTranslated.value);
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
    return (StringBuffer('BatchesCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('batchIndex: $batchIndex, ')
          ..write('batchType: $batchType, ')
          ..write('originalText: $originalText, ')
          ..write('translatedText: $translatedText, ')
          ..write('isTranslated: $isTranslated, ')
          ..write('translatedAt: $translatedAt, ')
          ..write('isExported: $isExported')
          ..write(')'))
        .toString();
  }
}

class $ChapterBatchJunctionTable extends ChapterBatchJunction
    with TableInfo<$ChapterBatchJunctionTable, ChapterBatchJunctionData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChapterBatchJunctionTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _chapterIdMeta =
      const VerificationMeta('chapterId');
  @override
  late final GeneratedColumn<int> chapterId = GeneratedColumn<int>(
      'chapter_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES chapters (id) ON DELETE CASCADE'));
  static const VerificationMeta _batchIdMeta =
      const VerificationMeta('batchId');
  @override
  late final GeneratedColumn<int> batchId = GeneratedColumn<int>(
      'batch_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES batches (id) ON DELETE CASCADE'));
  static const VerificationMeta _sequenceOrderMeta =
      const VerificationMeta('sequenceOrder');
  @override
  late final GeneratedColumn<int> sequenceOrder = GeneratedColumn<int>(
      'sequence_order', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _partNumberMeta =
      const VerificationMeta('partNumber');
  @override
  late final GeneratedColumn<int> partNumber = GeneratedColumn<int>(
      'part_number', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, chapterId, batchId, sequenceOrder, partNumber];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapter_batch_junction';
  @override
  VerificationContext validateIntegrity(
      Insertable<ChapterBatchJunctionData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('chapter_id')) {
      context.handle(_chapterIdMeta,
          chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta));
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('batch_id')) {
      context.handle(_batchIdMeta,
          batchId.isAcceptableOrUnknown(data['batch_id']!, _batchIdMeta));
    } else if (isInserting) {
      context.missing(_batchIdMeta);
    }
    if (data.containsKey('sequence_order')) {
      context.handle(
          _sequenceOrderMeta,
          sequenceOrder.isAcceptableOrUnknown(
              data['sequence_order']!, _sequenceOrderMeta));
    } else if (isInserting) {
      context.missing(_sequenceOrderMeta);
    }
    if (data.containsKey('part_number')) {
      context.handle(
          _partNumberMeta,
          partNumber.isAcceptableOrUnknown(
              data['part_number']!, _partNumberMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {chapterId, batchId, partNumber},
      ];
  @override
  ChapterBatchJunctionData map(Map<String, dynamic> data,
      {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChapterBatchJunctionData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      chapterId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}chapter_id'])!,
      batchId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}batch_id'])!,
      sequenceOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sequence_order'])!,
      partNumber: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}part_number']),
    );
  }

  @override
  $ChapterBatchJunctionTable createAlias(String alias) {
    return $ChapterBatchJunctionTable(attachedDatabase, alias);
  }
}

class ChapterBatchJunctionData extends DataClass
    implements Insertable<ChapterBatchJunctionData> {
  /// Auto-increment primary key
  final int id;

  /// Foreign key to chapters table
  final int chapterId;

  /// Foreign key to batches table
  final int batchId;

  /// Order of this chapter within the batch (for multi-chapter batches)
  final int sequenceOrder;

  /// Part number if chapter is split (nullable)
  /// e.g., 1, 2, 3 for "Chapter 5 Part 1", "Chapter 5 Part 2", etc.
  final int? partNumber;
  const ChapterBatchJunctionData(
      {required this.id,
      required this.chapterId,
      required this.batchId,
      required this.sequenceOrder,
      this.partNumber});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['chapter_id'] = Variable<int>(chapterId);
    map['batch_id'] = Variable<int>(batchId);
    map['sequence_order'] = Variable<int>(sequenceOrder);
    if (!nullToAbsent || partNumber != null) {
      map['part_number'] = Variable<int>(partNumber);
    }
    return map;
  }

  ChapterBatchJunctionCompanion toCompanion(bool nullToAbsent) {
    return ChapterBatchJunctionCompanion(
      id: Value(id),
      chapterId: Value(chapterId),
      batchId: Value(batchId),
      sequenceOrder: Value(sequenceOrder),
      partNumber: partNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(partNumber),
    );
  }

  factory ChapterBatchJunctionData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChapterBatchJunctionData(
      id: serializer.fromJson<int>(json['id']),
      chapterId: serializer.fromJson<int>(json['chapterId']),
      batchId: serializer.fromJson<int>(json['batchId']),
      sequenceOrder: serializer.fromJson<int>(json['sequenceOrder']),
      partNumber: serializer.fromJson<int?>(json['partNumber']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'chapterId': serializer.toJson<int>(chapterId),
      'batchId': serializer.toJson<int>(batchId),
      'sequenceOrder': serializer.toJson<int>(sequenceOrder),
      'partNumber': serializer.toJson<int?>(partNumber),
    };
  }

  ChapterBatchJunctionData copyWith(
          {int? id,
          int? chapterId,
          int? batchId,
          int? sequenceOrder,
          Value<int?> partNumber = const Value.absent()}) =>
      ChapterBatchJunctionData(
        id: id ?? this.id,
        chapterId: chapterId ?? this.chapterId,
        batchId: batchId ?? this.batchId,
        sequenceOrder: sequenceOrder ?? this.sequenceOrder,
        partNumber: partNumber.present ? partNumber.value : this.partNumber,
      );
  ChapterBatchJunctionData copyWithCompanion(
      ChapterBatchJunctionCompanion data) {
    return ChapterBatchJunctionData(
      id: data.id.present ? data.id.value : this.id,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      batchId: data.batchId.present ? data.batchId.value : this.batchId,
      sequenceOrder: data.sequenceOrder.present
          ? data.sequenceOrder.value
          : this.sequenceOrder,
      partNumber:
          data.partNumber.present ? data.partNumber.value : this.partNumber,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChapterBatchJunctionData(')
          ..write('id: $id, ')
          ..write('chapterId: $chapterId, ')
          ..write('batchId: $batchId, ')
          ..write('sequenceOrder: $sequenceOrder, ')
          ..write('partNumber: $partNumber')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, chapterId, batchId, sequenceOrder, partNumber);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChapterBatchJunctionData &&
          other.id == this.id &&
          other.chapterId == this.chapterId &&
          other.batchId == this.batchId &&
          other.sequenceOrder == this.sequenceOrder &&
          other.partNumber == this.partNumber);
}

class ChapterBatchJunctionCompanion
    extends UpdateCompanion<ChapterBatchJunctionData> {
  final Value<int> id;
  final Value<int> chapterId;
  final Value<int> batchId;
  final Value<int> sequenceOrder;
  final Value<int?> partNumber;
  const ChapterBatchJunctionCompanion({
    this.id = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.batchId = const Value.absent(),
    this.sequenceOrder = const Value.absent(),
    this.partNumber = const Value.absent(),
  });
  ChapterBatchJunctionCompanion.insert({
    this.id = const Value.absent(),
    required int chapterId,
    required int batchId,
    required int sequenceOrder,
    this.partNumber = const Value.absent(),
  })  : chapterId = Value(chapterId),
        batchId = Value(batchId),
        sequenceOrder = Value(sequenceOrder);
  static Insertable<ChapterBatchJunctionData> custom({
    Expression<int>? id,
    Expression<int>? chapterId,
    Expression<int>? batchId,
    Expression<int>? sequenceOrder,
    Expression<int>? partNumber,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chapterId != null) 'chapter_id': chapterId,
      if (batchId != null) 'batch_id': batchId,
      if (sequenceOrder != null) 'sequence_order': sequenceOrder,
      if (partNumber != null) 'part_number': partNumber,
    });
  }

  ChapterBatchJunctionCompanion copyWith(
      {Value<int>? id,
      Value<int>? chapterId,
      Value<int>? batchId,
      Value<int>? sequenceOrder,
      Value<int?>? partNumber}) {
    return ChapterBatchJunctionCompanion(
      id: id ?? this.id,
      chapterId: chapterId ?? this.chapterId,
      batchId: batchId ?? this.batchId,
      sequenceOrder: sequenceOrder ?? this.sequenceOrder,
      partNumber: partNumber ?? this.partNumber,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (chapterId.present) {
      map['chapter_id'] = Variable<int>(chapterId.value);
    }
    if (batchId.present) {
      map['batch_id'] = Variable<int>(batchId.value);
    }
    if (sequenceOrder.present) {
      map['sequence_order'] = Variable<int>(sequenceOrder.value);
    }
    if (partNumber.present) {
      map['part_number'] = Variable<int>(partNumber.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChapterBatchJunctionCompanion(')
          ..write('id: $id, ')
          ..write('chapterId: $chapterId, ')
          ..write('batchId: $batchId, ')
          ..write('sequenceOrder: $sequenceOrder, ')
          ..write('partNumber: $partNumber')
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
  late final $BooksTable books = $BooksTable(this);
  late final $ChaptersTable chapters = $ChaptersTable(this);
  late final $BatchesTable batches = $BatchesTable(this);
  late final $ChapterBatchJunctionTable chapterBatchJunction =
      $ChapterBatchJunctionTable(this);
  late final GlossaryDao glossaryDao = GlossaryDao(this as AppDatabase);
  late final ChapterDao chapterDao = ChapterDao(this as AppDatabase);
  late final MetadataDao metadataDao = MetadataDao(this as AppDatabase);
  late final BooksDao booksDao = BooksDao(this as AppDatabase);
  late final ChaptersDao chaptersDao = ChaptersDao(this as AppDatabase);
  late final BatchesDao batchesDao = BatchesDao(this as AppDatabase);
  late final ChapterBatchJunctionDao chapterBatchJunctionDao =
      ChapterBatchJunctionDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        glossaryEntries,
        chapterSummaries,
        bookMetadata,
        translatedChapters,
        books,
        chapters,
        batches,
        chapterBatchJunction
      ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules(
        [
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('chapters', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('books',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('batches', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('chapters',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('chapter_batch_junction', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('batches',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('chapter_batch_junction', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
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
  Value<String> translatedTitle,
  Value<String> originalContent,
  required String translatedContent,
  Value<bool> isTranslated,
  Value<String> imageRefs,
  Value<String> htmlPrefix,
  Value<String> htmlSuffix,
  Value<String> sourceHref,
  Value<String?> originalFilename,
  required DateTime translatedAt,
  Value<bool> isExported,
});
typedef $$TranslatedChaptersTableUpdateCompanionBuilder
    = TranslatedChaptersCompanion Function({
  Value<int> id,
  Value<String> bookId,
  Value<int> chapterIndex,
  Value<String> chapterTitle,
  Value<String> translatedTitle,
  Value<String> originalContent,
  Value<String> translatedContent,
  Value<bool> isTranslated,
  Value<String> imageRefs,
  Value<String> htmlPrefix,
  Value<String> htmlSuffix,
  Value<String> sourceHref,
  Value<String?> originalFilename,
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

  ColumnFilters<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get originalContent => $composableBuilder(
      column: $table.originalContent,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get imageRefs => $composableBuilder(
      column: $table.imageRefs, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename,
      builder: (column) => ColumnFilters(column));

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

  ColumnOrderings<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get originalContent => $composableBuilder(
      column: $table.originalContent,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get imageRefs => $composableBuilder(
      column: $table.imageRefs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename,
      builder: (column) => ColumnOrderings(column));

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

  GeneratedColumn<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle, builder: (column) => column);

  GeneratedColumn<String> get originalContent => $composableBuilder(
      column: $table.originalContent, builder: (column) => column);

  GeneratedColumn<String> get translatedContent => $composableBuilder(
      column: $table.translatedContent, builder: (column) => column);

  GeneratedColumn<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated, builder: (column) => column);

  GeneratedColumn<String> get imageRefs =>
      $composableBuilder(column: $table.imageRefs, builder: (column) => column);

  GeneratedColumn<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => column);

  GeneratedColumn<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => column);

  GeneratedColumn<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => column);

  GeneratedColumn<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename, builder: (column) => column);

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
            Value<String> translatedTitle = const Value.absent(),
            Value<String> originalContent = const Value.absent(),
            Value<String> translatedContent = const Value.absent(),
            Value<bool> isTranslated = const Value.absent(),
            Value<String> imageRefs = const Value.absent(),
            Value<String> htmlPrefix = const Value.absent(),
            Value<String> htmlSuffix = const Value.absent(),
            Value<String> sourceHref = const Value.absent(),
            Value<String?> originalFilename = const Value.absent(),
            Value<DateTime> translatedAt = const Value.absent(),
            Value<bool> isExported = const Value.absent(),
          }) =>
              TranslatedChaptersCompanion(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            translatedTitle: translatedTitle,
            originalContent: originalContent,
            translatedContent: translatedContent,
            isTranslated: isTranslated,
            imageRefs: imageRefs,
            htmlPrefix: htmlPrefix,
            htmlSuffix: htmlSuffix,
            sourceHref: sourceHref,
            originalFilename: originalFilename,
            translatedAt: translatedAt,
            isExported: isExported,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String bookId,
            required int chapterIndex,
            required String chapterTitle,
            Value<String> translatedTitle = const Value.absent(),
            Value<String> originalContent = const Value.absent(),
            required String translatedContent,
            Value<bool> isTranslated = const Value.absent(),
            Value<String> imageRefs = const Value.absent(),
            Value<String> htmlPrefix = const Value.absent(),
            Value<String> htmlSuffix = const Value.absent(),
            Value<String> sourceHref = const Value.absent(),
            Value<String?> originalFilename = const Value.absent(),
            required DateTime translatedAt,
            Value<bool> isExported = const Value.absent(),
          }) =>
              TranslatedChaptersCompanion.insert(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            chapterTitle: chapterTitle,
            translatedTitle: translatedTitle,
            originalContent: originalContent,
            translatedContent: translatedContent,
            isTranslated: isTranslated,
            imageRefs: imageRefs,
            htmlPrefix: htmlPrefix,
            htmlSuffix: htmlSuffix,
            sourceHref: sourceHref,
            originalFilename: originalFilename,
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
typedef $$BooksTableCreateCompanionBuilder = BooksCompanion Function({
  required String id,
  required String title,
  Value<String?> author,
  required String language,
  Value<String?> epubPath,
  Value<String?> yamlPath,
  Value<String?> translatedTitle,
  Value<String?> translatedAuthor,
  required DateTime createdAt,
  required DateTime lastAccessedAt,
  Value<int> rowid,
});
typedef $$BooksTableUpdateCompanionBuilder = BooksCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String?> author,
  Value<String> language,
  Value<String?> epubPath,
  Value<String?> yamlPath,
  Value<String?> translatedTitle,
  Value<String?> translatedAuthor,
  Value<DateTime> createdAt,
  Value<DateTime> lastAccessedAt,
  Value<int> rowid,
});

final class $$BooksTableReferences
    extends BaseReferences<_$AppDatabase, $BooksTable, Book> {
  $$BooksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ChaptersTable, List<Chapter>> _chaptersRefsTable(
          _$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.chapters,
          aliasName: $_aliasNameGenerator(db.books.id, db.chapters.bookId));

  $$ChaptersTableProcessedTableManager get chaptersRefs {
    final manager = $$ChaptersTableTableManager($_db, $_db.chapters)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_chaptersRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$BatchesTable, List<TranslationBatch>>
      _batchesRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.batches,
              aliasName: $_aliasNameGenerator(db.books.id, db.batches.bookId));

  $$BatchesTableProcessedTableManager get batchesRefs {
    final manager = $$BatchesTableTableManager($_db, $_db.batches)
        .filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_batchesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BooksTableFilterComposer extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableFilterComposer({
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

  ColumnFilters<String> get epubPath => $composableBuilder(
      column: $table.epubPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get yamlPath => $composableBuilder(
      column: $table.yamlPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedAuthor => $composableBuilder(
      column: $table.translatedAuthor,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt,
      builder: (column) => ColumnFilters(column));

  Expression<bool> chaptersRefs(
      Expression<bool> Function($$ChaptersTableFilterComposer f) f) {
    final $$ChaptersTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.chapters,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChaptersTableFilterComposer(
              $db: $db,
              $table: $db.chapters,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> batchesRefs(
      Expression<bool> Function($$BatchesTableFilterComposer f) f) {
    final $$BatchesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.batches,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BatchesTableFilterComposer(
              $db: $db,
              $table: $db.batches,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BooksTableOrderingComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableOrderingComposer({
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

  ColumnOrderings<String> get epubPath => $composableBuilder(
      column: $table.epubPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get yamlPath => $composableBuilder(
      column: $table.yamlPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedAuthor => $composableBuilder(
      column: $table.translatedAuthor,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt,
      builder: (column) => ColumnOrderings(column));
}

class $$BooksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableAnnotationComposer({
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

  GeneratedColumn<String> get epubPath =>
      $composableBuilder(column: $table.epubPath, builder: (column) => column);

  GeneratedColumn<String> get yamlPath =>
      $composableBuilder(column: $table.yamlPath, builder: (column) => column);

  GeneratedColumn<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle, builder: (column) => column);

  GeneratedColumn<String> get translatedAuthor => $composableBuilder(
      column: $table.translatedAuthor, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastAccessedAt => $composableBuilder(
      column: $table.lastAccessedAt, builder: (column) => column);

  Expression<T> chaptersRefs<T extends Object>(
      Expression<T> Function($$ChaptersTableAnnotationComposer a) f) {
    final $$ChaptersTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.chapters,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChaptersTableAnnotationComposer(
              $db: $db,
              $table: $db.chapters,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> batchesRefs<T extends Object>(
      Expression<T> Function($$BatchesTableAnnotationComposer a) f) {
    final $$BatchesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.batches,
        getReferencedColumn: (t) => t.bookId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BatchesTableAnnotationComposer(
              $db: $db,
              $table: $db.batches,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BooksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BooksTable,
    Book,
    $$BooksTableFilterComposer,
    $$BooksTableOrderingComposer,
    $$BooksTableAnnotationComposer,
    $$BooksTableCreateCompanionBuilder,
    $$BooksTableUpdateCompanionBuilder,
    (Book, $$BooksTableReferences),
    Book,
    PrefetchHooks Function({bool chaptersRefs, bool batchesRefs})> {
  $$BooksTableTableManager(_$AppDatabase db, $BooksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String?> author = const Value.absent(),
            Value<String> language = const Value.absent(),
            Value<String?> epubPath = const Value.absent(),
            Value<String?> yamlPath = const Value.absent(),
            Value<String?> translatedTitle = const Value.absent(),
            Value<String?> translatedAuthor = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> lastAccessedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              BooksCompanion(
            id: id,
            title: title,
            author: author,
            language: language,
            epubPath: epubPath,
            yamlPath: yamlPath,
            translatedTitle: translatedTitle,
            translatedAuthor: translatedAuthor,
            createdAt: createdAt,
            lastAccessedAt: lastAccessedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String title,
            Value<String?> author = const Value.absent(),
            required String language,
            Value<String?> epubPath = const Value.absent(),
            Value<String?> yamlPath = const Value.absent(),
            Value<String?> translatedTitle = const Value.absent(),
            Value<String?> translatedAuthor = const Value.absent(),
            required DateTime createdAt,
            required DateTime lastAccessedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              BooksCompanion.insert(
            id: id,
            title: title,
            author: author,
            language: language,
            epubPath: epubPath,
            yamlPath: yamlPath,
            translatedTitle: translatedTitle,
            translatedAuthor: translatedAuthor,
            createdAt: createdAt,
            lastAccessedAt: lastAccessedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$BooksTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: ({chaptersRefs = false, batchesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (chaptersRefs) db.chapters,
                if (batchesRefs) db.batches
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (chaptersRefs)
                    await $_getPrefetchedData<Book, $BooksTable, Chapter>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._chaptersRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0).chaptersRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items),
                  if (batchesRefs)
                    await $_getPrefetchedData<Book, $BooksTable,
                            TranslationBatch>(
                        currentTable: table,
                        referencedTable:
                            $$BooksTableReferences._batchesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BooksTableReferences(db, table, p0).batchesRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.bookId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BooksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BooksTable,
    Book,
    $$BooksTableFilterComposer,
    $$BooksTableOrderingComposer,
    $$BooksTableAnnotationComposer,
    $$BooksTableCreateCompanionBuilder,
    $$BooksTableUpdateCompanionBuilder,
    (Book, $$BooksTableReferences),
    Book,
    PrefetchHooks Function({bool chaptersRefs, bool batchesRefs})>;
typedef $$ChaptersTableCreateCompanionBuilder = ChaptersCompanion Function({
  Value<int> id,
  required String bookId,
  required int chapterIndex,
  required String title,
  required String translatedTitle,
  required String htmlPrefix,
  required String htmlSuffix,
  required String sourceHref,
  Value<String?> originalFilename,
  required String imageRefs,
});
typedef $$ChaptersTableUpdateCompanionBuilder = ChaptersCompanion Function({
  Value<int> id,
  Value<String> bookId,
  Value<int> chapterIndex,
  Value<String> title,
  Value<String> translatedTitle,
  Value<String> htmlPrefix,
  Value<String> htmlSuffix,
  Value<String> sourceHref,
  Value<String?> originalFilename,
  Value<String> imageRefs,
});

final class $$ChaptersTableReferences
    extends BaseReferences<_$AppDatabase, $ChaptersTable, Chapter> {
  $$ChaptersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.chapters.bookId, db.books.id));

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$ChapterBatchJunctionTable,
      List<ChapterBatchJunctionData>> _chapterBatchJunctionRefsTable(
          _$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.chapterBatchJunction,
          aliasName: $_aliasNameGenerator(
              db.chapters.id, db.chapterBatchJunction.chapterId));

  $$ChapterBatchJunctionTableProcessedTableManager
      get chapterBatchJunctionRefs {
    final manager =
        $$ChapterBatchJunctionTableTableManager($_db, $_db.chapterBatchJunction)
            .filter((f) => f.chapterId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache =
        $_typedResult.readTableOrNull(_chapterBatchJunctionRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ChaptersTableFilterComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get imageRefs => $composableBuilder(
      column: $table.imageRefs, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> chapterBatchJunctionRefs(
      Expression<bool> Function($$ChapterBatchJunctionTableFilterComposer f)
          f) {
    final $$ChapterBatchJunctionTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.chapterBatchJunction,
        getReferencedColumn: (t) => t.chapterId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChapterBatchJunctionTableFilterComposer(
              $db: $db,
              $table: $db.chapterBatchJunction,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ChaptersTableOrderingComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get imageRefs => $composableBuilder(
      column: $table.imageRefs, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ChaptersTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get chapterIndex => $composableBuilder(
      column: $table.chapterIndex, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get translatedTitle => $composableBuilder(
      column: $table.translatedTitle, builder: (column) => column);

  GeneratedColumn<String> get htmlPrefix => $composableBuilder(
      column: $table.htmlPrefix, builder: (column) => column);

  GeneratedColumn<String> get htmlSuffix => $composableBuilder(
      column: $table.htmlSuffix, builder: (column) => column);

  GeneratedColumn<String> get sourceHref => $composableBuilder(
      column: $table.sourceHref, builder: (column) => column);

  GeneratedColumn<String> get originalFilename => $composableBuilder(
      column: $table.originalFilename, builder: (column) => column);

  GeneratedColumn<String> get imageRefs =>
      $composableBuilder(column: $table.imageRefs, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> chapterBatchJunctionRefs<T extends Object>(
      Expression<T> Function($$ChapterBatchJunctionTableAnnotationComposer a)
          f) {
    final $$ChapterBatchJunctionTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.chapterBatchJunction,
            getReferencedColumn: (t) => t.chapterId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$ChapterBatchJunctionTableAnnotationComposer(
                  $db: $db,
                  $table: $db.chapterBatchJunction,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$ChaptersTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ChaptersTable,
    Chapter,
    $$ChaptersTableFilterComposer,
    $$ChaptersTableOrderingComposer,
    $$ChaptersTableAnnotationComposer,
    $$ChaptersTableCreateCompanionBuilder,
    $$ChaptersTableUpdateCompanionBuilder,
    (Chapter, $$ChaptersTableReferences),
    Chapter,
    PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})> {
  $$ChaptersTableTableManager(_$AppDatabase db, $ChaptersTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChaptersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> bookId = const Value.absent(),
            Value<int> chapterIndex = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> translatedTitle = const Value.absent(),
            Value<String> htmlPrefix = const Value.absent(),
            Value<String> htmlSuffix = const Value.absent(),
            Value<String> sourceHref = const Value.absent(),
            Value<String?> originalFilename = const Value.absent(),
            Value<String> imageRefs = const Value.absent(),
          }) =>
              ChaptersCompanion(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            title: title,
            translatedTitle: translatedTitle,
            htmlPrefix: htmlPrefix,
            htmlSuffix: htmlSuffix,
            sourceHref: sourceHref,
            originalFilename: originalFilename,
            imageRefs: imageRefs,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String bookId,
            required int chapterIndex,
            required String title,
            required String translatedTitle,
            required String htmlPrefix,
            required String htmlSuffix,
            required String sourceHref,
            Value<String?> originalFilename = const Value.absent(),
            required String imageRefs,
          }) =>
              ChaptersCompanion.insert(
            id: id,
            bookId: bookId,
            chapterIndex: chapterIndex,
            title: title,
            translatedTitle: translatedTitle,
            htmlPrefix: htmlPrefix,
            htmlSuffix: htmlSuffix,
            sourceHref: sourceHref,
            originalFilename: originalFilename,
            imageRefs: imageRefs,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$ChaptersTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {bookId = false, chapterBatchJunctionRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (chapterBatchJunctionRefs) db.chapterBatchJunction
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable: $$ChaptersTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$ChaptersTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (chapterBatchJunctionRefs)
                    await $_getPrefetchedData<Chapter, $ChaptersTable, ChapterBatchJunctionData>(
                        currentTable: table,
                        referencedTable: $$ChaptersTableReferences
                            ._chapterBatchJunctionRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ChaptersTableReferences(db, table, p0)
                                .chapterBatchJunctionRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.chapterId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ChaptersTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ChaptersTable,
    Chapter,
    $$ChaptersTableFilterComposer,
    $$ChaptersTableOrderingComposer,
    $$ChaptersTableAnnotationComposer,
    $$ChaptersTableCreateCompanionBuilder,
    $$ChaptersTableUpdateCompanionBuilder,
    (Chapter, $$ChaptersTableReferences),
    Chapter,
    PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})>;
typedef $$BatchesTableCreateCompanionBuilder = BatchesCompanion Function({
  Value<int> id,
  required String bookId,
  required int batchIndex,
  required String batchType,
  required String originalText,
  required String translatedText,
  Value<bool> isTranslated,
  Value<DateTime?> translatedAt,
  Value<bool> isExported,
});
typedef $$BatchesTableUpdateCompanionBuilder = BatchesCompanion Function({
  Value<int> id,
  Value<String> bookId,
  Value<int> batchIndex,
  Value<String> batchType,
  Value<String> originalText,
  Value<String> translatedText,
  Value<bool> isTranslated,
  Value<DateTime?> translatedAt,
  Value<bool> isExported,
});

final class $$BatchesTableReferences
    extends BaseReferences<_$AppDatabase, $BatchesTable, TranslationBatch> {
  $$BatchesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) => db.books
      .createAlias($_aliasNameGenerator(db.batches.bookId, db.books.id));

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager($_db, $_db.books)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$ChapterBatchJunctionTable,
      List<ChapterBatchJunctionData>> _chapterBatchJunctionRefsTable(
          _$AppDatabase db) =>
      MultiTypedResultKey.fromTable(db.chapterBatchJunction,
          aliasName: $_aliasNameGenerator(
              db.batches.id, db.chapterBatchJunction.batchId));

  $$ChapterBatchJunctionTableProcessedTableManager
      get chapterBatchJunctionRefs {
    final manager =
        $$ChapterBatchJunctionTableTableManager($_db, $_db.chapterBatchJunction)
            .filter((f) => f.batchId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache =
        $_typedResult.readTableOrNull(_chapterBatchJunctionRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BatchesTableFilterComposer
    extends Composer<_$AppDatabase, $BatchesTable> {
  $$BatchesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get batchIndex => $composableBuilder(
      column: $table.batchIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get batchType => $composableBuilder(
      column: $table.batchType, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get originalText => $composableBuilder(
      column: $table.originalText, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get translatedText => $composableBuilder(
      column: $table.translatedText,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => ColumnFilters(column));

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableFilterComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> chapterBatchJunctionRefs(
      Expression<bool> Function($$ChapterBatchJunctionTableFilterComposer f)
          f) {
    final $$ChapterBatchJunctionTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.chapterBatchJunction,
        getReferencedColumn: (t) => t.batchId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChapterBatchJunctionTableFilterComposer(
              $db: $db,
              $table: $db.chapterBatchJunction,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BatchesTableOrderingComposer
    extends Composer<_$AppDatabase, $BatchesTable> {
  $$BatchesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get batchIndex => $composableBuilder(
      column: $table.batchIndex, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get batchType => $composableBuilder(
      column: $table.batchType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get originalText => $composableBuilder(
      column: $table.originalText,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get translatedText => $composableBuilder(
      column: $table.translatedText,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => ColumnOrderings(column));

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableOrderingComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BatchesTableAnnotationComposer
    extends Composer<_$AppDatabase, $BatchesTable> {
  $$BatchesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get batchIndex => $composableBuilder(
      column: $table.batchIndex, builder: (column) => column);

  GeneratedColumn<String> get batchType =>
      $composableBuilder(column: $table.batchType, builder: (column) => column);

  GeneratedColumn<String> get originalText => $composableBuilder(
      column: $table.originalText, builder: (column) => column);

  GeneratedColumn<String> get translatedText => $composableBuilder(
      column: $table.translatedText, builder: (column) => column);

  GeneratedColumn<bool> get isTranslated => $composableBuilder(
      column: $table.isTranslated, builder: (column) => column);

  GeneratedColumn<DateTime> get translatedAt => $composableBuilder(
      column: $table.translatedAt, builder: (column) => column);

  GeneratedColumn<bool> get isExported => $composableBuilder(
      column: $table.isExported, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookId,
        referencedTable: $db.books,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BooksTableAnnotationComposer(
              $db: $db,
              $table: $db.books,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> chapterBatchJunctionRefs<T extends Object>(
      Expression<T> Function($$ChapterBatchJunctionTableAnnotationComposer a)
          f) {
    final $$ChapterBatchJunctionTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.chapterBatchJunction,
            getReferencedColumn: (t) => t.batchId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$ChapterBatchJunctionTableAnnotationComposer(
                  $db: $db,
                  $table: $db.chapterBatchJunction,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$BatchesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $BatchesTable,
    TranslationBatch,
    $$BatchesTableFilterComposer,
    $$BatchesTableOrderingComposer,
    $$BatchesTableAnnotationComposer,
    $$BatchesTableCreateCompanionBuilder,
    $$BatchesTableUpdateCompanionBuilder,
    (TranslationBatch, $$BatchesTableReferences),
    TranslationBatch,
    PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})> {
  $$BatchesTableTableManager(_$AppDatabase db, $BatchesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BatchesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BatchesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BatchesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> bookId = const Value.absent(),
            Value<int> batchIndex = const Value.absent(),
            Value<String> batchType = const Value.absent(),
            Value<String> originalText = const Value.absent(),
            Value<String> translatedText = const Value.absent(),
            Value<bool> isTranslated = const Value.absent(),
            Value<DateTime?> translatedAt = const Value.absent(),
            Value<bool> isExported = const Value.absent(),
          }) =>
              BatchesCompanion(
            id: id,
            bookId: bookId,
            batchIndex: batchIndex,
            batchType: batchType,
            originalText: originalText,
            translatedText: translatedText,
            isTranslated: isTranslated,
            translatedAt: translatedAt,
            isExported: isExported,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String bookId,
            required int batchIndex,
            required String batchType,
            required String originalText,
            required String translatedText,
            Value<bool> isTranslated = const Value.absent(),
            Value<DateTime?> translatedAt = const Value.absent(),
            Value<bool> isExported = const Value.absent(),
          }) =>
              BatchesCompanion.insert(
            id: id,
            bookId: bookId,
            batchIndex: batchIndex,
            batchType: batchType,
            originalText: originalText,
            translatedText: translatedText,
            isTranslated: isTranslated,
            translatedAt: translatedAt,
            isExported: isExported,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$BatchesTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {bookId = false, chapterBatchJunctionRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (chapterBatchJunctionRefs) db.chapterBatchJunction
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (bookId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookId,
                    referencedTable: $$BatchesTableReferences._bookIdTable(db),
                    referencedColumn:
                        $$BatchesTableReferences._bookIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (chapterBatchJunctionRefs)
                    await $_getPrefetchedData<TranslationBatch, $BatchesTable,
                            ChapterBatchJunctionData>(
                        currentTable: table,
                        referencedTable: $$BatchesTableReferences
                            ._chapterBatchJunctionRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BatchesTableReferences(db, table, p0)
                                .chapterBatchJunctionRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.batchId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BatchesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $BatchesTable,
    TranslationBatch,
    $$BatchesTableFilterComposer,
    $$BatchesTableOrderingComposer,
    $$BatchesTableAnnotationComposer,
    $$BatchesTableCreateCompanionBuilder,
    $$BatchesTableUpdateCompanionBuilder,
    (TranslationBatch, $$BatchesTableReferences),
    TranslationBatch,
    PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})>;
typedef $$ChapterBatchJunctionTableCreateCompanionBuilder
    = ChapterBatchJunctionCompanion Function({
  Value<int> id,
  required int chapterId,
  required int batchId,
  required int sequenceOrder,
  Value<int?> partNumber,
});
typedef $$ChapterBatchJunctionTableUpdateCompanionBuilder
    = ChapterBatchJunctionCompanion Function({
  Value<int> id,
  Value<int> chapterId,
  Value<int> batchId,
  Value<int> sequenceOrder,
  Value<int?> partNumber,
});

final class $$ChapterBatchJunctionTableReferences extends BaseReferences<
    _$AppDatabase, $ChapterBatchJunctionTable, ChapterBatchJunctionData> {
  $$ChapterBatchJunctionTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $ChaptersTable _chapterIdTable(_$AppDatabase db) =>
      db.chapters.createAlias($_aliasNameGenerator(
          db.chapterBatchJunction.chapterId, db.chapters.id));

  $$ChaptersTableProcessedTableManager get chapterId {
    final $_column = $_itemColumn<int>('chapter_id')!;

    final manager = $$ChaptersTableTableManager($_db, $_db.chapters)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_chapterIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $BatchesTable _batchIdTable(_$AppDatabase db) =>
      db.batches.createAlias(
          $_aliasNameGenerator(db.chapterBatchJunction.batchId, db.batches.id));

  $$BatchesTableProcessedTableManager get batchId {
    final $_column = $_itemColumn<int>('batch_id')!;

    final manager = $$BatchesTableTableManager($_db, $_db.batches)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_batchIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$ChapterBatchJunctionTableFilterComposer
    extends Composer<_$AppDatabase, $ChapterBatchJunctionTable> {
  $$ChapterBatchJunctionTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sequenceOrder => $composableBuilder(
      column: $table.sequenceOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get partNumber => $composableBuilder(
      column: $table.partNumber, builder: (column) => ColumnFilters(column));

  $$ChaptersTableFilterComposer get chapterId {
    final $$ChaptersTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.chapterId,
        referencedTable: $db.chapters,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChaptersTableFilterComposer(
              $db: $db,
              $table: $db.chapters,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BatchesTableFilterComposer get batchId {
    final $$BatchesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.batchId,
        referencedTable: $db.batches,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BatchesTableFilterComposer(
              $db: $db,
              $table: $db.batches,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ChapterBatchJunctionTableOrderingComposer
    extends Composer<_$AppDatabase, $ChapterBatchJunctionTable> {
  $$ChapterBatchJunctionTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sequenceOrder => $composableBuilder(
      column: $table.sequenceOrder,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get partNumber => $composableBuilder(
      column: $table.partNumber, builder: (column) => ColumnOrderings(column));

  $$ChaptersTableOrderingComposer get chapterId {
    final $$ChaptersTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.chapterId,
        referencedTable: $db.chapters,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChaptersTableOrderingComposer(
              $db: $db,
              $table: $db.chapters,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BatchesTableOrderingComposer get batchId {
    final $$BatchesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.batchId,
        referencedTable: $db.batches,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BatchesTableOrderingComposer(
              $db: $db,
              $table: $db.batches,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ChapterBatchJunctionTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChapterBatchJunctionTable> {
  $$ChapterBatchJunctionTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get sequenceOrder => $composableBuilder(
      column: $table.sequenceOrder, builder: (column) => column);

  GeneratedColumn<int> get partNumber => $composableBuilder(
      column: $table.partNumber, builder: (column) => column);

  $$ChaptersTableAnnotationComposer get chapterId {
    final $$ChaptersTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.chapterId,
        referencedTable: $db.chapters,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ChaptersTableAnnotationComposer(
              $db: $db,
              $table: $db.chapters,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BatchesTableAnnotationComposer get batchId {
    final $$BatchesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.batchId,
        referencedTable: $db.batches,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BatchesTableAnnotationComposer(
              $db: $db,
              $table: $db.batches,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ChapterBatchJunctionTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ChapterBatchJunctionTable,
    ChapterBatchJunctionData,
    $$ChapterBatchJunctionTableFilterComposer,
    $$ChapterBatchJunctionTableOrderingComposer,
    $$ChapterBatchJunctionTableAnnotationComposer,
    $$ChapterBatchJunctionTableCreateCompanionBuilder,
    $$ChapterBatchJunctionTableUpdateCompanionBuilder,
    (ChapterBatchJunctionData, $$ChapterBatchJunctionTableReferences),
    ChapterBatchJunctionData,
    PrefetchHooks Function({bool chapterId, bool batchId})> {
  $$ChapterBatchJunctionTableTableManager(
      _$AppDatabase db, $ChapterBatchJunctionTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChapterBatchJunctionTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChapterBatchJunctionTableOrderingComposer(
                  $db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChapterBatchJunctionTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> chapterId = const Value.absent(),
            Value<int> batchId = const Value.absent(),
            Value<int> sequenceOrder = const Value.absent(),
            Value<int?> partNumber = const Value.absent(),
          }) =>
              ChapterBatchJunctionCompanion(
            id: id,
            chapterId: chapterId,
            batchId: batchId,
            sequenceOrder: sequenceOrder,
            partNumber: partNumber,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int chapterId,
            required int batchId,
            required int sequenceOrder,
            Value<int?> partNumber = const Value.absent(),
          }) =>
              ChapterBatchJunctionCompanion.insert(
            id: id,
            chapterId: chapterId,
            batchId: batchId,
            sequenceOrder: sequenceOrder,
            partNumber: partNumber,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$ChapterBatchJunctionTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({chapterId = false, batchId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (chapterId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.chapterId,
                    referencedTable: $$ChapterBatchJunctionTableReferences
                        ._chapterIdTable(db),
                    referencedColumn: $$ChapterBatchJunctionTableReferences
                        ._chapterIdTable(db)
                        .id,
                  ) as T;
                }
                if (batchId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.batchId,
                    referencedTable:
                        $$ChapterBatchJunctionTableReferences._batchIdTable(db),
                    referencedColumn: $$ChapterBatchJunctionTableReferences
                        ._batchIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$ChapterBatchJunctionTableProcessedTableManager
    = ProcessedTableManager<
        _$AppDatabase,
        $ChapterBatchJunctionTable,
        ChapterBatchJunctionData,
        $$ChapterBatchJunctionTableFilterComposer,
        $$ChapterBatchJunctionTableOrderingComposer,
        $$ChapterBatchJunctionTableAnnotationComposer,
        $$ChapterBatchJunctionTableCreateCompanionBuilder,
        $$ChapterBatchJunctionTableUpdateCompanionBuilder,
        (ChapterBatchJunctionData, $$ChapterBatchJunctionTableReferences),
        ChapterBatchJunctionData,
        PrefetchHooks Function({bool chapterId, bool batchId})>;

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
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db, _db.chapters);
  $$BatchesTableTableManager get batches =>
      $$BatchesTableTableManager(_db, _db.batches);
  $$ChapterBatchJunctionTableTableManager get chapterBatchJunction =>
      $$ChapterBatchJunctionTableTableManager(_db, _db.chapterBatchJunction);
}
