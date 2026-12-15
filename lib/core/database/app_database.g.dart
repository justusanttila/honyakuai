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
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _termMeta = const VerificationMeta('term');
  @override
  late final GeneratedColumn<String> term = GeneratedColumn<String>(
    'term',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _preferredEnMeta = const VerificationMeta(
    'preferredEn',
  );
  @override
  late final GeneratedColumn<String> preferredEn = GeneratedColumn<String>(
    'preferred_en',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _priorityMeta = const VerificationMeta(
    'priority',
  );
  @override
  late final GeneratedColumn<int> priority = GeneratedColumn<int>(
    'priority',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> aliases =
      GeneratedColumn<String>(
        'aliases',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<List<String>>($GlossaryEntriesTable.$converteraliases);
  static const VerificationMeta _lastSeenChapterMeta = const VerificationMeta(
    'lastSeenChapter',
  );
  @override
  late final GeneratedColumn<String> lastSeenChapter = GeneratedColumn<String>(
    'last_seen_chapter',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isSystemMeta = const VerificationMeta(
    'isSystem',
  );
  @override
  late final GeneratedColumn<bool> isSystem = GeneratedColumn<bool>(
    'is_system',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_system" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<int> projectId = GeneratedColumn<int>(
    'project_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    term,
    preferredEn,
    notes,
    priority,
    aliases,
    lastSeenChapter,
    isSystem,
    updatedAt,
    projectId,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'glossary_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<GlossaryEntryData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('term')) {
      context.handle(
        _termMeta,
        term.isAcceptableOrUnknown(data['term']!, _termMeta),
      );
    } else if (isInserting) {
      context.missing(_termMeta);
    }
    if (data.containsKey('preferred_en')) {
      context.handle(
        _preferredEnMeta,
        preferredEn.isAcceptableOrUnknown(
          data['preferred_en']!,
          _preferredEnMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_preferredEnMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('priority')) {
      context.handle(
        _priorityMeta,
        priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta),
      );
    }
    if (data.containsKey('last_seen_chapter')) {
      context.handle(
        _lastSeenChapterMeta,
        lastSeenChapter.isAcceptableOrUnknown(
          data['last_seen_chapter']!,
          _lastSeenChapterMeta,
        ),
      );
    }
    if (data.containsKey('is_system')) {
      context.handle(
        _isSystemMeta,
        isSystem.isAcceptableOrUnknown(data['is_system']!, _isSystemMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GlossaryEntryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GlossaryEntryData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      term: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}term'],
      )!,
      preferredEn: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preferred_en'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      priority: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}priority'],
      )!,
      aliases: $GlossaryEntriesTable.$converteraliases.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}aliases'],
        )!,
      ),
      lastSeenChapter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seen_chapter'],
      ),
      isSystem: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_system'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}project_id'],
      ),
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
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
  final String preferredEn;
  final String? notes;
  final int priority;
  final List<String> aliases;
  final String? lastSeenChapter;
  final bool isSystem;
  final DateTime updatedAt;

  /// The project the entry belongs to. Null for the built-in honorifics,
  /// which every project uses.
  final int? projectId;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then. A built-in honorific's is
  /// `honorific-<term>` on every device, so devices share one row each.
  final String? uid;
  const GlossaryEntryData({
    required this.id,
    required this.term,
    required this.preferredEn,
    this.notes,
    required this.priority,
    required this.aliases,
    this.lastSeenChapter,
    required this.isSystem,
    required this.updatedAt,
    this.projectId,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['term'] = Variable<String>(term);
    map['preferred_en'] = Variable<String>(preferredEn);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    map['priority'] = Variable<int>(priority);
    {
      map['aliases'] = Variable<String>(
        $GlossaryEntriesTable.$converteraliases.toSql(aliases),
      );
    }
    if (!nullToAbsent || lastSeenChapter != null) {
      map['last_seen_chapter'] = Variable<String>(lastSeenChapter);
    }
    map['is_system'] = Variable<bool>(isSystem);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || projectId != null) {
      map['project_id'] = Variable<int>(projectId);
    }
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  GlossaryEntriesCompanion toCompanion(bool nullToAbsent) {
    return GlossaryEntriesCompanion(
      id: Value(id),
      term: Value(term),
      preferredEn: Value(preferredEn),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      priority: Value(priority),
      aliases: Value(aliases),
      lastSeenChapter: lastSeenChapter == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSeenChapter),
      isSystem: Value(isSystem),
      updatedAt: Value(updatedAt),
      projectId: projectId == null && nullToAbsent
          ? const Value.absent()
          : Value(projectId),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory GlossaryEntryData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GlossaryEntryData(
      id: serializer.fromJson<int>(json['id']),
      term: serializer.fromJson<String>(json['term']),
      preferredEn: serializer.fromJson<String>(json['preferredEn']),
      notes: serializer.fromJson<String?>(json['notes']),
      priority: serializer.fromJson<int>(json['priority']),
      aliases: serializer.fromJson<List<String>>(json['aliases']),
      lastSeenChapter: serializer.fromJson<String?>(json['lastSeenChapter']),
      isSystem: serializer.fromJson<bool>(json['isSystem']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      projectId: serializer.fromJson<int?>(json['projectId']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'term': serializer.toJson<String>(term),
      'preferredEn': serializer.toJson<String>(preferredEn),
      'notes': serializer.toJson<String?>(notes),
      'priority': serializer.toJson<int>(priority),
      'aliases': serializer.toJson<List<String>>(aliases),
      'lastSeenChapter': serializer.toJson<String?>(lastSeenChapter),
      'isSystem': serializer.toJson<bool>(isSystem),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'projectId': serializer.toJson<int?>(projectId),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  GlossaryEntryData copyWith({
    int? id,
    String? term,
    String? preferredEn,
    Value<String?> notes = const Value.absent(),
    int? priority,
    List<String>? aliases,
    Value<String?> lastSeenChapter = const Value.absent(),
    bool? isSystem,
    DateTime? updatedAt,
    Value<int?> projectId = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => GlossaryEntryData(
    id: id ?? this.id,
    term: term ?? this.term,
    preferredEn: preferredEn ?? this.preferredEn,
    notes: notes.present ? notes.value : this.notes,
    priority: priority ?? this.priority,
    aliases: aliases ?? this.aliases,
    lastSeenChapter: lastSeenChapter.present
        ? lastSeenChapter.value
        : this.lastSeenChapter,
    isSystem: isSystem ?? this.isSystem,
    updatedAt: updatedAt ?? this.updatedAt,
    projectId: projectId.present ? projectId.value : this.projectId,
    uid: uid.present ? uid.value : this.uid,
  );
  GlossaryEntryData copyWithCompanion(GlossaryEntriesCompanion data) {
    return GlossaryEntryData(
      id: data.id.present ? data.id.value : this.id,
      term: data.term.present ? data.term.value : this.term,
      preferredEn: data.preferredEn.present
          ? data.preferredEn.value
          : this.preferredEn,
      notes: data.notes.present ? data.notes.value : this.notes,
      priority: data.priority.present ? data.priority.value : this.priority,
      aliases: data.aliases.present ? data.aliases.value : this.aliases,
      lastSeenChapter: data.lastSeenChapter.present
          ? data.lastSeenChapter.value
          : this.lastSeenChapter,
      isSystem: data.isSystem.present ? data.isSystem.value : this.isSystem,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GlossaryEntryData(')
          ..write('id: $id, ')
          ..write('term: $term, ')
          ..write('preferredEn: $preferredEn, ')
          ..write('notes: $notes, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
          ..write('lastSeenChapter: $lastSeenChapter, ')
          ..write('isSystem: $isSystem, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('projectId: $projectId, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    term,
    preferredEn,
    notes,
    priority,
    aliases,
    lastSeenChapter,
    isSystem,
    updatedAt,
    projectId,
    uid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GlossaryEntryData &&
          other.id == this.id &&
          other.term == this.term &&
          other.preferredEn == this.preferredEn &&
          other.notes == this.notes &&
          other.priority == this.priority &&
          other.aliases == this.aliases &&
          other.lastSeenChapter == this.lastSeenChapter &&
          other.isSystem == this.isSystem &&
          other.updatedAt == this.updatedAt &&
          other.projectId == this.projectId &&
          other.uid == this.uid);
}

class GlossaryEntriesCompanion extends UpdateCompanion<GlossaryEntryData> {
  final Value<int> id;
  final Value<String> term;
  final Value<String> preferredEn;
  final Value<String?> notes;
  final Value<int> priority;
  final Value<List<String>> aliases;
  final Value<String?> lastSeenChapter;
  final Value<bool> isSystem;
  final Value<DateTime> updatedAt;
  final Value<int?> projectId;
  final Value<String?> uid;
  const GlossaryEntriesCompanion({
    this.id = const Value.absent(),
    this.term = const Value.absent(),
    this.preferredEn = const Value.absent(),
    this.notes = const Value.absent(),
    this.priority = const Value.absent(),
    this.aliases = const Value.absent(),
    this.lastSeenChapter = const Value.absent(),
    this.isSystem = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.projectId = const Value.absent(),
    this.uid = const Value.absent(),
  });
  GlossaryEntriesCompanion.insert({
    this.id = const Value.absent(),
    required String term,
    required String preferredEn,
    this.notes = const Value.absent(),
    this.priority = const Value.absent(),
    required List<String> aliases,
    this.lastSeenChapter = const Value.absent(),
    this.isSystem = const Value.absent(),
    required DateTime updatedAt,
    this.projectId = const Value.absent(),
    this.uid = const Value.absent(),
  }) : term = Value(term),
       preferredEn = Value(preferredEn),
       aliases = Value(aliases),
       updatedAt = Value(updatedAt);
  static Insertable<GlossaryEntryData> custom({
    Expression<int>? id,
    Expression<String>? term,
    Expression<String>? preferredEn,
    Expression<String>? notes,
    Expression<int>? priority,
    Expression<String>? aliases,
    Expression<String>? lastSeenChapter,
    Expression<bool>? isSystem,
    Expression<DateTime>? updatedAt,
    Expression<int>? projectId,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (term != null) 'term': term,
      if (preferredEn != null) 'preferred_en': preferredEn,
      if (notes != null) 'notes': notes,
      if (priority != null) 'priority': priority,
      if (aliases != null) 'aliases': aliases,
      if (lastSeenChapter != null) 'last_seen_chapter': lastSeenChapter,
      if (isSystem != null) 'is_system': isSystem,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (projectId != null) 'project_id': projectId,
      if (uid != null) 'uid': uid,
    });
  }

  GlossaryEntriesCompanion copyWith({
    Value<int>? id,
    Value<String>? term,
    Value<String>? preferredEn,
    Value<String?>? notes,
    Value<int>? priority,
    Value<List<String>>? aliases,
    Value<String?>? lastSeenChapter,
    Value<bool>? isSystem,
    Value<DateTime>? updatedAt,
    Value<int?>? projectId,
    Value<String?>? uid,
  }) {
    return GlossaryEntriesCompanion(
      id: id ?? this.id,
      term: term ?? this.term,
      preferredEn: preferredEn ?? this.preferredEn,
      notes: notes ?? this.notes,
      priority: priority ?? this.priority,
      aliases: aliases ?? this.aliases,
      lastSeenChapter: lastSeenChapter ?? this.lastSeenChapter,
      isSystem: isSystem ?? this.isSystem,
      updatedAt: updatedAt ?? this.updatedAt,
      projectId: projectId ?? this.projectId,
      uid: uid ?? this.uid,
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
        $GlossaryEntriesTable.$converteraliases.toSql(aliases.value),
      );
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
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GlossaryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('term: $term, ')
          ..write('preferredEn: $preferredEn, ')
          ..write('notes: $notes, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
          ..write('lastSeenChapter: $lastSeenChapter, ')
          ..write('isSystem: $isSystem, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('projectId: $projectId, ')
          ..write('uid: $uid')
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
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _epubPathMeta = const VerificationMeta(
    'epubPath',
  );
  @override
  late final GeneratedColumn<String> epubPath = GeneratedColumn<String>(
    'epub_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _yamlPathMeta = const VerificationMeta(
    'yamlPath',
  );
  @override
  late final GeneratedColumn<String> yamlPath = GeneratedColumn<String>(
    'yaml_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _translatedTitleMeta = const VerificationMeta(
    'translatedTitle',
  );
  @override
  late final GeneratedColumn<String> translatedTitle = GeneratedColumn<String>(
    'translated_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _translatedAuthorMeta = const VerificationMeta(
    'translatedAuthor',
  );
  @override
  late final GeneratedColumn<String> translatedAuthor = GeneratedColumn<String>(
    'translated_author',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastAccessedAtMeta = const VerificationMeta(
    'lastAccessedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastAccessedAt =
      GeneratedColumn<DateTime>(
        'last_accessed_at',
        aliasedName,
        false,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<int> projectId = GeneratedColumn<int>(
    'project_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _inputStyleMeta = const VerificationMeta(
    'inputStyle',
  );
  @override
  late final GeneratedColumn<String> inputStyle = GeneratedColumn<String>(
    'input_style',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _synopsisMeta = const VerificationMeta(
    'synopsis',
  );
  @override
  late final GeneratedColumn<String> synopsis = GeneratedColumn<String>(
    'synopsis',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _translatedSynopsisMeta =
      const VerificationMeta('translatedSynopsis');
  @override
  late final GeneratedColumn<String> translatedSynopsis =
      GeneratedColumn<String>(
        'translated_synopsis',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _translatedTagsMeta = const VerificationMeta(
    'translatedTags',
  );
  @override
  late final GeneratedColumn<String> translatedTags = GeneratedColumn<String>(
    'translated_tags',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _totalChaptersMeta = const VerificationMeta(
    'totalChapters',
  );
  @override
  late final GeneratedColumn<int> totalChapters = GeneratedColumn<int>(
    'total_chapters',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _storyStatusMeta = const VerificationMeta(
    'storyStatus',
  );
  @override
  late final GeneratedColumn<String> storyStatus = GeneratedColumn<String>(
    'story_status',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverUrlMeta = const VerificationMeta(
    'coverUrl',
  );
  @override
  late final GeneratedColumn<String> coverUrl = GeneratedColumn<String>(
    'cover_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _detailsUpdatedAtMeta = const VerificationMeta(
    'detailsUpdatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> detailsUpdatedAt =
      GeneratedColumn<DateTime>(
        'details_updated_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _imagesStoredAtMeta = const VerificationMeta(
    'imagesStoredAt',
  );
  @override
  late final GeneratedColumn<DateTime> imagesStoredAt =
      GeneratedColumn<DateTime>(
        'images_stored_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _sourceUrlMeta = const VerificationMeta(
    'sourceUrl',
  );
  @override
  late final GeneratedColumn<String> sourceUrl = GeneratedColumn<String>(
    'source_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverPictureMeta = const VerificationMeta(
    'coverPicture',
  );
  @override
  late final GeneratedColumn<String> coverPicture = GeneratedColumn<String>(
    'cover_picture',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _storyStartedAtMeta = const VerificationMeta(
    'storyStartedAt',
  );
  @override
  late final GeneratedColumn<DateTime> storyStartedAt =
      GeneratedColumn<DateTime>(
        'story_started_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _latestChapterAtMeta = const VerificationMeta(
    'latestChapterAt',
  );
  @override
  late final GeneratedColumn<DateTime> latestChapterAt =
      GeneratedColumn<DateTime>(
        'latest_chapter_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _coverSha256Meta = const VerificationMeta(
    'coverSha256',
  );
  @override
  late final GeneratedColumn<String> coverSha256 = GeneratedColumn<String>(
    'cover_sha256',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readingPlaceMeta = const VerificationMeta(
    'readingPlace',
  );
  @override
  late final GeneratedColumn<String> readingPlace = GeneratedColumn<String>(
    'reading_place',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _downloadStateMeta = const VerificationMeta(
    'downloadState',
  );
  @override
  late final GeneratedColumn<String> downloadState = GeneratedColumn<String>(
    'download_state',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readAsIsMeta = const VerificationMeta(
    'readAsIs',
  );
  @override
  late final GeneratedColumn<bool> readAsIs = GeneratedColumn<bool>(
    'read_as_is',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read_as_is" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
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
    lastAccessedAt,
    projectId,
    inputStyle,
    synopsis,
    tags,
    translatedSynopsis,
    translatedTags,
    totalChapters,
    storyStatus,
    coverUrl,
    detailsUpdatedAt,
    imagesStoredAt,
    sourceUrl,
    coverPicture,
    storyStartedAt,
    latestChapterAt,
    coverSha256,
    readingPlace,
    downloadState,
    readAsIs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'books';
  @override
  VerificationContext validateIntegrity(
    Insertable<Book> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    } else if (isInserting) {
      context.missing(_languageMeta);
    }
    if (data.containsKey('epub_path')) {
      context.handle(
        _epubPathMeta,
        epubPath.isAcceptableOrUnknown(data['epub_path']!, _epubPathMeta),
      );
    }
    if (data.containsKey('yaml_path')) {
      context.handle(
        _yamlPathMeta,
        yamlPath.isAcceptableOrUnknown(data['yaml_path']!, _yamlPathMeta),
      );
    }
    if (data.containsKey('translated_title')) {
      context.handle(
        _translatedTitleMeta,
        translatedTitle.isAcceptableOrUnknown(
          data['translated_title']!,
          _translatedTitleMeta,
        ),
      );
    }
    if (data.containsKey('translated_author')) {
      context.handle(
        _translatedAuthorMeta,
        translatedAuthor.isAcceptableOrUnknown(
          data['translated_author']!,
          _translatedAuthorMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('last_accessed_at')) {
      context.handle(
        _lastAccessedAtMeta,
        lastAccessedAt.isAcceptableOrUnknown(
          data['last_accessed_at']!,
          _lastAccessedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastAccessedAtMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    }
    if (data.containsKey('input_style')) {
      context.handle(
        _inputStyleMeta,
        inputStyle.isAcceptableOrUnknown(data['input_style']!, _inputStyleMeta),
      );
    }
    if (data.containsKey('synopsis')) {
      context.handle(
        _synopsisMeta,
        synopsis.isAcceptableOrUnknown(data['synopsis']!, _synopsisMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('translated_synopsis')) {
      context.handle(
        _translatedSynopsisMeta,
        translatedSynopsis.isAcceptableOrUnknown(
          data['translated_synopsis']!,
          _translatedSynopsisMeta,
        ),
      );
    }
    if (data.containsKey('translated_tags')) {
      context.handle(
        _translatedTagsMeta,
        translatedTags.isAcceptableOrUnknown(
          data['translated_tags']!,
          _translatedTagsMeta,
        ),
      );
    }
    if (data.containsKey('total_chapters')) {
      context.handle(
        _totalChaptersMeta,
        totalChapters.isAcceptableOrUnknown(
          data['total_chapters']!,
          _totalChaptersMeta,
        ),
      );
    }
    if (data.containsKey('story_status')) {
      context.handle(
        _storyStatusMeta,
        storyStatus.isAcceptableOrUnknown(
          data['story_status']!,
          _storyStatusMeta,
        ),
      );
    }
    if (data.containsKey('cover_url')) {
      context.handle(
        _coverUrlMeta,
        coverUrl.isAcceptableOrUnknown(data['cover_url']!, _coverUrlMeta),
      );
    }
    if (data.containsKey('details_updated_at')) {
      context.handle(
        _detailsUpdatedAtMeta,
        detailsUpdatedAt.isAcceptableOrUnknown(
          data['details_updated_at']!,
          _detailsUpdatedAtMeta,
        ),
      );
    }
    if (data.containsKey('images_stored_at')) {
      context.handle(
        _imagesStoredAtMeta,
        imagesStoredAt.isAcceptableOrUnknown(
          data['images_stored_at']!,
          _imagesStoredAtMeta,
        ),
      );
    }
    if (data.containsKey('source_url')) {
      context.handle(
        _sourceUrlMeta,
        sourceUrl.isAcceptableOrUnknown(data['source_url']!, _sourceUrlMeta),
      );
    }
    if (data.containsKey('cover_picture')) {
      context.handle(
        _coverPictureMeta,
        coverPicture.isAcceptableOrUnknown(
          data['cover_picture']!,
          _coverPictureMeta,
        ),
      );
    }
    if (data.containsKey('story_started_at')) {
      context.handle(
        _storyStartedAtMeta,
        storyStartedAt.isAcceptableOrUnknown(
          data['story_started_at']!,
          _storyStartedAtMeta,
        ),
      );
    }
    if (data.containsKey('latest_chapter_at')) {
      context.handle(
        _latestChapterAtMeta,
        latestChapterAt.isAcceptableOrUnknown(
          data['latest_chapter_at']!,
          _latestChapterAtMeta,
        ),
      );
    }
    if (data.containsKey('cover_sha256')) {
      context.handle(
        _coverSha256Meta,
        coverSha256.isAcceptableOrUnknown(
          data['cover_sha256']!,
          _coverSha256Meta,
        ),
      );
    }
    if (data.containsKey('reading_place')) {
      context.handle(
        _readingPlaceMeta,
        readingPlace.isAcceptableOrUnknown(
          data['reading_place']!,
          _readingPlaceMeta,
        ),
      );
    }
    if (data.containsKey('download_state')) {
      context.handle(
        _downloadStateMeta,
        downloadState.isAcceptableOrUnknown(
          data['download_state']!,
          _downloadStateMeta,
        ),
      );
    }
    if (data.containsKey('read_as_is')) {
      context.handle(
        _readAsIsMeta,
        readAsIs.isAcceptableOrUnknown(data['read_as_is']!, _readAsIsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Book map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Book(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      ),
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      )!,
      epubPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}epub_path'],
      ),
      yamlPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}yaml_path'],
      ),
      translatedTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_title'],
      ),
      translatedAuthor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_author'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      lastAccessedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_accessed_at'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}project_id'],
      ),
      inputStyle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}input_style'],
      ),
      synopsis: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synopsis'],
      ),
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      ),
      translatedSynopsis: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_synopsis'],
      ),
      translatedTags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_tags'],
      ),
      totalChapters: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_chapters'],
      ),
      storyStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}story_status'],
      ),
      coverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_url'],
      ),
      detailsUpdatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}details_updated_at'],
      ),
      imagesStoredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}images_stored_at'],
      ),
      sourceUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_url'],
      ),
      coverPicture: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_picture'],
      ),
      storyStartedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}story_started_at'],
      ),
      latestChapterAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}latest_chapter_at'],
      ),
      coverSha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_sha256'],
      ),
      readingPlace: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading_place'],
      ),
      downloadState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}download_state'],
      ),
      readAsIs: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read_as_is'],
      )!,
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

  /// The project (series) the book belongs to. Null only until the app
  /// next starts, when such a book joins the first project.
  final int? projectId;

  /// The input format the file was added with (e.g. `epub`).
  final String? inputStyle;

  /// The story's synopsis as its site or file gives it.
  final String? synopsis;

  /// The story's tags, a JSON list of strings.
  final String? tags;

  /// The synopsis in English, once translated.
  final String? translatedSynopsis;

  /// The tags in English (a JSON list, in the order of [tags]).
  final String? translatedTags;

  /// Chapters the web novel has on its site, as last seen.
  final int? totalChapters;

  /// `finished`, `ongoing`, `on hiatus` or `short story`, when known.
  final String? storyStatus;

  /// A cover picture's address, when the site has one.
  final String? coverUrl;

  /// When the details above were last looked up on the site.
  final DateTime? detailsUpdatedAt;

  /// When the book's pictures were copied out of its file into
  /// `book_images`. Null until then (or for a book with nothing to copy,
  /// such as a web novel, whose pictures are on the web).
  final DateTime? imagesStoredAt;

  /// The web novel's page on its site (its table of contents), so the
  /// original can be opened. Null for a book from a file.
  final String? sourceUrl;

  /// The book's cover: the path of one of its pictures in `book_images`
  /// (an EPUB's own cover, a web novel illustration, or a picture file the
  /// user chose, stored under [BookImageStore.pickedCoverPrefix]). Empty
  /// when the book shows no cover; null until an EPUB's cover was looked
  /// for (a web novel then shows its site's [coverUrl], if any).
  final String? coverPicture;

  /// When a web novel's first chapter came out on its site.
  final DateTime? storyStartedAt;

  /// When a web novel's newest chapter came out on its site.
  final DateTime? latestChapterAt;

  /// The hash of the [coverPicture]'s bytes, kept by a trigger (see
  /// `LibrarySync`), so a device that hasn't downloaded the book still
  /// shows its cover: the library syncs to every device, the book's
  /// pictures only with the book.
  final String? coverSha256;

  /// Where the reader was, on whichever device read last: a
  /// `ReaderPosition` as JSON with `at`, its time in milliseconds.
  final String? readingPlace;

  /// Whether this device holds the book's chapters and batches: null when
  /// it does; `cloud` when they are only in the cloud (the book came from
  /// another device, or its download was removed here); `downloading`
  /// while they come. Never synced.
  final String? downloadState;

  /// The book is read in its own language, without translating it: the
  /// reader shows the original text and the library and book page don't
  /// ask for a translation. Translating later clears it.
  final bool readAsIs;
  const Book({
    required this.id,
    required this.title,
    this.author,
    required this.language,
    this.epubPath,
    this.yamlPath,
    this.translatedTitle,
    this.translatedAuthor,
    required this.createdAt,
    required this.lastAccessedAt,
    this.projectId,
    this.inputStyle,
    this.synopsis,
    this.tags,
    this.translatedSynopsis,
    this.translatedTags,
    this.totalChapters,
    this.storyStatus,
    this.coverUrl,
    this.detailsUpdatedAt,
    this.imagesStoredAt,
    this.sourceUrl,
    this.coverPicture,
    this.storyStartedAt,
    this.latestChapterAt,
    this.coverSha256,
    this.readingPlace,
    this.downloadState,
    required this.readAsIs,
  });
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
    if (!nullToAbsent || projectId != null) {
      map['project_id'] = Variable<int>(projectId);
    }
    if (!nullToAbsent || inputStyle != null) {
      map['input_style'] = Variable<String>(inputStyle);
    }
    if (!nullToAbsent || synopsis != null) {
      map['synopsis'] = Variable<String>(synopsis);
    }
    if (!nullToAbsent || tags != null) {
      map['tags'] = Variable<String>(tags);
    }
    if (!nullToAbsent || translatedSynopsis != null) {
      map['translated_synopsis'] = Variable<String>(translatedSynopsis);
    }
    if (!nullToAbsent || translatedTags != null) {
      map['translated_tags'] = Variable<String>(translatedTags);
    }
    if (!nullToAbsent || totalChapters != null) {
      map['total_chapters'] = Variable<int>(totalChapters);
    }
    if (!nullToAbsent || storyStatus != null) {
      map['story_status'] = Variable<String>(storyStatus);
    }
    if (!nullToAbsent || coverUrl != null) {
      map['cover_url'] = Variable<String>(coverUrl);
    }
    if (!nullToAbsent || detailsUpdatedAt != null) {
      map['details_updated_at'] = Variable<DateTime>(detailsUpdatedAt);
    }
    if (!nullToAbsent || imagesStoredAt != null) {
      map['images_stored_at'] = Variable<DateTime>(imagesStoredAt);
    }
    if (!nullToAbsent || sourceUrl != null) {
      map['source_url'] = Variable<String>(sourceUrl);
    }
    if (!nullToAbsent || coverPicture != null) {
      map['cover_picture'] = Variable<String>(coverPicture);
    }
    if (!nullToAbsent || storyStartedAt != null) {
      map['story_started_at'] = Variable<DateTime>(storyStartedAt);
    }
    if (!nullToAbsent || latestChapterAt != null) {
      map['latest_chapter_at'] = Variable<DateTime>(latestChapterAt);
    }
    if (!nullToAbsent || coverSha256 != null) {
      map['cover_sha256'] = Variable<String>(coverSha256);
    }
    if (!nullToAbsent || readingPlace != null) {
      map['reading_place'] = Variable<String>(readingPlace);
    }
    if (!nullToAbsent || downloadState != null) {
      map['download_state'] = Variable<String>(downloadState);
    }
    map['read_as_is'] = Variable<bool>(readAsIs);
    return map;
  }

  BooksCompanion toCompanion(bool nullToAbsent) {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author: author == null && nullToAbsent
          ? const Value.absent()
          : Value(author),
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
      projectId: projectId == null && nullToAbsent
          ? const Value.absent()
          : Value(projectId),
      inputStyle: inputStyle == null && nullToAbsent
          ? const Value.absent()
          : Value(inputStyle),
      synopsis: synopsis == null && nullToAbsent
          ? const Value.absent()
          : Value(synopsis),
      tags: tags == null && nullToAbsent ? const Value.absent() : Value(tags),
      translatedSynopsis: translatedSynopsis == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedSynopsis),
      translatedTags: translatedTags == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedTags),
      totalChapters: totalChapters == null && nullToAbsent
          ? const Value.absent()
          : Value(totalChapters),
      storyStatus: storyStatus == null && nullToAbsent
          ? const Value.absent()
          : Value(storyStatus),
      coverUrl: coverUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(coverUrl),
      detailsUpdatedAt: detailsUpdatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(detailsUpdatedAt),
      imagesStoredAt: imagesStoredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(imagesStoredAt),
      sourceUrl: sourceUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceUrl),
      coverPicture: coverPicture == null && nullToAbsent
          ? const Value.absent()
          : Value(coverPicture),
      storyStartedAt: storyStartedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(storyStartedAt),
      latestChapterAt: latestChapterAt == null && nullToAbsent
          ? const Value.absent()
          : Value(latestChapterAt),
      coverSha256: coverSha256 == null && nullToAbsent
          ? const Value.absent()
          : Value(coverSha256),
      readingPlace: readingPlace == null && nullToAbsent
          ? const Value.absent()
          : Value(readingPlace),
      downloadState: downloadState == null && nullToAbsent
          ? const Value.absent()
          : Value(downloadState),
      readAsIs: Value(readAsIs),
    );
  }

  factory Book.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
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
      projectId: serializer.fromJson<int?>(json['projectId']),
      inputStyle: serializer.fromJson<String?>(json['inputStyle']),
      synopsis: serializer.fromJson<String?>(json['synopsis']),
      tags: serializer.fromJson<String?>(json['tags']),
      translatedSynopsis: serializer.fromJson<String?>(
        json['translatedSynopsis'],
      ),
      translatedTags: serializer.fromJson<String?>(json['translatedTags']),
      totalChapters: serializer.fromJson<int?>(json['totalChapters']),
      storyStatus: serializer.fromJson<String?>(json['storyStatus']),
      coverUrl: serializer.fromJson<String?>(json['coverUrl']),
      detailsUpdatedAt: serializer.fromJson<DateTime?>(
        json['detailsUpdatedAt'],
      ),
      imagesStoredAt: serializer.fromJson<DateTime?>(json['imagesStoredAt']),
      sourceUrl: serializer.fromJson<String?>(json['sourceUrl']),
      coverPicture: serializer.fromJson<String?>(json['coverPicture']),
      storyStartedAt: serializer.fromJson<DateTime?>(json['storyStartedAt']),
      latestChapterAt: serializer.fromJson<DateTime?>(json['latestChapterAt']),
      coverSha256: serializer.fromJson<String?>(json['coverSha256']),
      readingPlace: serializer.fromJson<String?>(json['readingPlace']),
      downloadState: serializer.fromJson<String?>(json['downloadState']),
      readAsIs: serializer.fromJson<bool>(json['readAsIs']),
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
      'projectId': serializer.toJson<int?>(projectId),
      'inputStyle': serializer.toJson<String?>(inputStyle),
      'synopsis': serializer.toJson<String?>(synopsis),
      'tags': serializer.toJson<String?>(tags),
      'translatedSynopsis': serializer.toJson<String?>(translatedSynopsis),
      'translatedTags': serializer.toJson<String?>(translatedTags),
      'totalChapters': serializer.toJson<int?>(totalChapters),
      'storyStatus': serializer.toJson<String?>(storyStatus),
      'coverUrl': serializer.toJson<String?>(coverUrl),
      'detailsUpdatedAt': serializer.toJson<DateTime?>(detailsUpdatedAt),
      'imagesStoredAt': serializer.toJson<DateTime?>(imagesStoredAt),
      'sourceUrl': serializer.toJson<String?>(sourceUrl),
      'coverPicture': serializer.toJson<String?>(coverPicture),
      'storyStartedAt': serializer.toJson<DateTime?>(storyStartedAt),
      'latestChapterAt': serializer.toJson<DateTime?>(latestChapterAt),
      'coverSha256': serializer.toJson<String?>(coverSha256),
      'readingPlace': serializer.toJson<String?>(readingPlace),
      'downloadState': serializer.toJson<String?>(downloadState),
      'readAsIs': serializer.toJson<bool>(readAsIs),
    };
  }

  Book copyWith({
    String? id,
    String? title,
    Value<String?> author = const Value.absent(),
    String? language,
    Value<String?> epubPath = const Value.absent(),
    Value<String?> yamlPath = const Value.absent(),
    Value<String?> translatedTitle = const Value.absent(),
    Value<String?> translatedAuthor = const Value.absent(),
    DateTime? createdAt,
    DateTime? lastAccessedAt,
    Value<int?> projectId = const Value.absent(),
    Value<String?> inputStyle = const Value.absent(),
    Value<String?> synopsis = const Value.absent(),
    Value<String?> tags = const Value.absent(),
    Value<String?> translatedSynopsis = const Value.absent(),
    Value<String?> translatedTags = const Value.absent(),
    Value<int?> totalChapters = const Value.absent(),
    Value<String?> storyStatus = const Value.absent(),
    Value<String?> coverUrl = const Value.absent(),
    Value<DateTime?> detailsUpdatedAt = const Value.absent(),
    Value<DateTime?> imagesStoredAt = const Value.absent(),
    Value<String?> sourceUrl = const Value.absent(),
    Value<String?> coverPicture = const Value.absent(),
    Value<DateTime?> storyStartedAt = const Value.absent(),
    Value<DateTime?> latestChapterAt = const Value.absent(),
    Value<String?> coverSha256 = const Value.absent(),
    Value<String?> readingPlace = const Value.absent(),
    Value<String?> downloadState = const Value.absent(),
    bool? readAsIs,
  }) => Book(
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
    projectId: projectId.present ? projectId.value : this.projectId,
    inputStyle: inputStyle.present ? inputStyle.value : this.inputStyle,
    synopsis: synopsis.present ? synopsis.value : this.synopsis,
    tags: tags.present ? tags.value : this.tags,
    translatedSynopsis: translatedSynopsis.present
        ? translatedSynopsis.value
        : this.translatedSynopsis,
    translatedTags: translatedTags.present
        ? translatedTags.value
        : this.translatedTags,
    totalChapters: totalChapters.present
        ? totalChapters.value
        : this.totalChapters,
    storyStatus: storyStatus.present ? storyStatus.value : this.storyStatus,
    coverUrl: coverUrl.present ? coverUrl.value : this.coverUrl,
    detailsUpdatedAt: detailsUpdatedAt.present
        ? detailsUpdatedAt.value
        : this.detailsUpdatedAt,
    imagesStoredAt: imagesStoredAt.present
        ? imagesStoredAt.value
        : this.imagesStoredAt,
    sourceUrl: sourceUrl.present ? sourceUrl.value : this.sourceUrl,
    coverPicture: coverPicture.present ? coverPicture.value : this.coverPicture,
    storyStartedAt: storyStartedAt.present
        ? storyStartedAt.value
        : this.storyStartedAt,
    latestChapterAt: latestChapterAt.present
        ? latestChapterAt.value
        : this.latestChapterAt,
    coverSha256: coverSha256.present ? coverSha256.value : this.coverSha256,
    readingPlace: readingPlace.present ? readingPlace.value : this.readingPlace,
    downloadState: downloadState.present
        ? downloadState.value
        : this.downloadState,
    readAsIs: readAsIs ?? this.readAsIs,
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
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      inputStyle: data.inputStyle.present
          ? data.inputStyle.value
          : this.inputStyle,
      synopsis: data.synopsis.present ? data.synopsis.value : this.synopsis,
      tags: data.tags.present ? data.tags.value : this.tags,
      translatedSynopsis: data.translatedSynopsis.present
          ? data.translatedSynopsis.value
          : this.translatedSynopsis,
      translatedTags: data.translatedTags.present
          ? data.translatedTags.value
          : this.translatedTags,
      totalChapters: data.totalChapters.present
          ? data.totalChapters.value
          : this.totalChapters,
      storyStatus: data.storyStatus.present
          ? data.storyStatus.value
          : this.storyStatus,
      coverUrl: data.coverUrl.present ? data.coverUrl.value : this.coverUrl,
      detailsUpdatedAt: data.detailsUpdatedAt.present
          ? data.detailsUpdatedAt.value
          : this.detailsUpdatedAt,
      imagesStoredAt: data.imagesStoredAt.present
          ? data.imagesStoredAt.value
          : this.imagesStoredAt,
      sourceUrl: data.sourceUrl.present ? data.sourceUrl.value : this.sourceUrl,
      coverPicture: data.coverPicture.present
          ? data.coverPicture.value
          : this.coverPicture,
      storyStartedAt: data.storyStartedAt.present
          ? data.storyStartedAt.value
          : this.storyStartedAt,
      latestChapterAt: data.latestChapterAt.present
          ? data.latestChapterAt.value
          : this.latestChapterAt,
      coverSha256: data.coverSha256.present
          ? data.coverSha256.value
          : this.coverSha256,
      readingPlace: data.readingPlace.present
          ? data.readingPlace.value
          : this.readingPlace,
      downloadState: data.downloadState.present
          ? data.downloadState.value
          : this.downloadState,
      readAsIs: data.readAsIs.present ? data.readAsIs.value : this.readAsIs,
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
          ..write('lastAccessedAt: $lastAccessedAt, ')
          ..write('projectId: $projectId, ')
          ..write('inputStyle: $inputStyle, ')
          ..write('synopsis: $synopsis, ')
          ..write('tags: $tags, ')
          ..write('translatedSynopsis: $translatedSynopsis, ')
          ..write('translatedTags: $translatedTags, ')
          ..write('totalChapters: $totalChapters, ')
          ..write('storyStatus: $storyStatus, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('detailsUpdatedAt: $detailsUpdatedAt, ')
          ..write('imagesStoredAt: $imagesStoredAt, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('coverPicture: $coverPicture, ')
          ..write('storyStartedAt: $storyStartedAt, ')
          ..write('latestChapterAt: $latestChapterAt, ')
          ..write('coverSha256: $coverSha256, ')
          ..write('readingPlace: $readingPlace, ')
          ..write('downloadState: $downloadState, ')
          ..write('readAsIs: $readAsIs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    title,
    author,
    language,
    epubPath,
    yamlPath,
    translatedTitle,
    translatedAuthor,
    createdAt,
    lastAccessedAt,
    projectId,
    inputStyle,
    synopsis,
    tags,
    translatedSynopsis,
    translatedTags,
    totalChapters,
    storyStatus,
    coverUrl,
    detailsUpdatedAt,
    imagesStoredAt,
    sourceUrl,
    coverPicture,
    storyStartedAt,
    latestChapterAt,
    coverSha256,
    readingPlace,
    downloadState,
    readAsIs,
  ]);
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
          other.lastAccessedAt == this.lastAccessedAt &&
          other.projectId == this.projectId &&
          other.inputStyle == this.inputStyle &&
          other.synopsis == this.synopsis &&
          other.tags == this.tags &&
          other.translatedSynopsis == this.translatedSynopsis &&
          other.translatedTags == this.translatedTags &&
          other.totalChapters == this.totalChapters &&
          other.storyStatus == this.storyStatus &&
          other.coverUrl == this.coverUrl &&
          other.detailsUpdatedAt == this.detailsUpdatedAt &&
          other.imagesStoredAt == this.imagesStoredAt &&
          other.sourceUrl == this.sourceUrl &&
          other.coverPicture == this.coverPicture &&
          other.storyStartedAt == this.storyStartedAt &&
          other.latestChapterAt == this.latestChapterAt &&
          other.coverSha256 == this.coverSha256 &&
          other.readingPlace == this.readingPlace &&
          other.downloadState == this.downloadState &&
          other.readAsIs == this.readAsIs);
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
  final Value<int?> projectId;
  final Value<String?> inputStyle;
  final Value<String?> synopsis;
  final Value<String?> tags;
  final Value<String?> translatedSynopsis;
  final Value<String?> translatedTags;
  final Value<int?> totalChapters;
  final Value<String?> storyStatus;
  final Value<String?> coverUrl;
  final Value<DateTime?> detailsUpdatedAt;
  final Value<DateTime?> imagesStoredAt;
  final Value<String?> sourceUrl;
  final Value<String?> coverPicture;
  final Value<DateTime?> storyStartedAt;
  final Value<DateTime?> latestChapterAt;
  final Value<String?> coverSha256;
  final Value<String?> readingPlace;
  final Value<String?> downloadState;
  final Value<bool> readAsIs;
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
    this.projectId = const Value.absent(),
    this.inputStyle = const Value.absent(),
    this.synopsis = const Value.absent(),
    this.tags = const Value.absent(),
    this.translatedSynopsis = const Value.absent(),
    this.translatedTags = const Value.absent(),
    this.totalChapters = const Value.absent(),
    this.storyStatus = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.detailsUpdatedAt = const Value.absent(),
    this.imagesStoredAt = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.coverPicture = const Value.absent(),
    this.storyStartedAt = const Value.absent(),
    this.latestChapterAt = const Value.absent(),
    this.coverSha256 = const Value.absent(),
    this.readingPlace = const Value.absent(),
    this.downloadState = const Value.absent(),
    this.readAsIs = const Value.absent(),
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
    this.projectId = const Value.absent(),
    this.inputStyle = const Value.absent(),
    this.synopsis = const Value.absent(),
    this.tags = const Value.absent(),
    this.translatedSynopsis = const Value.absent(),
    this.translatedTags = const Value.absent(),
    this.totalChapters = const Value.absent(),
    this.storyStatus = const Value.absent(),
    this.coverUrl = const Value.absent(),
    this.detailsUpdatedAt = const Value.absent(),
    this.imagesStoredAt = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.coverPicture = const Value.absent(),
    this.storyStartedAt = const Value.absent(),
    this.latestChapterAt = const Value.absent(),
    this.coverSha256 = const Value.absent(),
    this.readingPlace = const Value.absent(),
    this.downloadState = const Value.absent(),
    this.readAsIs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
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
    Expression<int>? projectId,
    Expression<String>? inputStyle,
    Expression<String>? synopsis,
    Expression<String>? tags,
    Expression<String>? translatedSynopsis,
    Expression<String>? translatedTags,
    Expression<int>? totalChapters,
    Expression<String>? storyStatus,
    Expression<String>? coverUrl,
    Expression<DateTime>? detailsUpdatedAt,
    Expression<DateTime>? imagesStoredAt,
    Expression<String>? sourceUrl,
    Expression<String>? coverPicture,
    Expression<DateTime>? storyStartedAt,
    Expression<DateTime>? latestChapterAt,
    Expression<String>? coverSha256,
    Expression<String>? readingPlace,
    Expression<String>? downloadState,
    Expression<bool>? readAsIs,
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
      if (projectId != null) 'project_id': projectId,
      if (inputStyle != null) 'input_style': inputStyle,
      if (synopsis != null) 'synopsis': synopsis,
      if (tags != null) 'tags': tags,
      if (translatedSynopsis != null) 'translated_synopsis': translatedSynopsis,
      if (translatedTags != null) 'translated_tags': translatedTags,
      if (totalChapters != null) 'total_chapters': totalChapters,
      if (storyStatus != null) 'story_status': storyStatus,
      if (coverUrl != null) 'cover_url': coverUrl,
      if (detailsUpdatedAt != null) 'details_updated_at': detailsUpdatedAt,
      if (imagesStoredAt != null) 'images_stored_at': imagesStoredAt,
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (coverPicture != null) 'cover_picture': coverPicture,
      if (storyStartedAt != null) 'story_started_at': storyStartedAt,
      if (latestChapterAt != null) 'latest_chapter_at': latestChapterAt,
      if (coverSha256 != null) 'cover_sha256': coverSha256,
      if (readingPlace != null) 'reading_place': readingPlace,
      if (downloadState != null) 'download_state': downloadState,
      if (readAsIs != null) 'read_as_is': readAsIs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BooksCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String?>? author,
    Value<String>? language,
    Value<String?>? epubPath,
    Value<String?>? yamlPath,
    Value<String?>? translatedTitle,
    Value<String?>? translatedAuthor,
    Value<DateTime>? createdAt,
    Value<DateTime>? lastAccessedAt,
    Value<int?>? projectId,
    Value<String?>? inputStyle,
    Value<String?>? synopsis,
    Value<String?>? tags,
    Value<String?>? translatedSynopsis,
    Value<String?>? translatedTags,
    Value<int?>? totalChapters,
    Value<String?>? storyStatus,
    Value<String?>? coverUrl,
    Value<DateTime?>? detailsUpdatedAt,
    Value<DateTime?>? imagesStoredAt,
    Value<String?>? sourceUrl,
    Value<String?>? coverPicture,
    Value<DateTime?>? storyStartedAt,
    Value<DateTime?>? latestChapterAt,
    Value<String?>? coverSha256,
    Value<String?>? readingPlace,
    Value<String?>? downloadState,
    Value<bool>? readAsIs,
    Value<int>? rowid,
  }) {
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
      projectId: projectId ?? this.projectId,
      inputStyle: inputStyle ?? this.inputStyle,
      synopsis: synopsis ?? this.synopsis,
      tags: tags ?? this.tags,
      translatedSynopsis: translatedSynopsis ?? this.translatedSynopsis,
      translatedTags: translatedTags ?? this.translatedTags,
      totalChapters: totalChapters ?? this.totalChapters,
      storyStatus: storyStatus ?? this.storyStatus,
      coverUrl: coverUrl ?? this.coverUrl,
      detailsUpdatedAt: detailsUpdatedAt ?? this.detailsUpdatedAt,
      imagesStoredAt: imagesStoredAt ?? this.imagesStoredAt,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      coverPicture: coverPicture ?? this.coverPicture,
      storyStartedAt: storyStartedAt ?? this.storyStartedAt,
      latestChapterAt: latestChapterAt ?? this.latestChapterAt,
      coverSha256: coverSha256 ?? this.coverSha256,
      readingPlace: readingPlace ?? this.readingPlace,
      downloadState: downloadState ?? this.downloadState,
      readAsIs: readAsIs ?? this.readAsIs,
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
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (inputStyle.present) {
      map['input_style'] = Variable<String>(inputStyle.value);
    }
    if (synopsis.present) {
      map['synopsis'] = Variable<String>(synopsis.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (translatedSynopsis.present) {
      map['translated_synopsis'] = Variable<String>(translatedSynopsis.value);
    }
    if (translatedTags.present) {
      map['translated_tags'] = Variable<String>(translatedTags.value);
    }
    if (totalChapters.present) {
      map['total_chapters'] = Variable<int>(totalChapters.value);
    }
    if (storyStatus.present) {
      map['story_status'] = Variable<String>(storyStatus.value);
    }
    if (coverUrl.present) {
      map['cover_url'] = Variable<String>(coverUrl.value);
    }
    if (detailsUpdatedAt.present) {
      map['details_updated_at'] = Variable<DateTime>(detailsUpdatedAt.value);
    }
    if (imagesStoredAt.present) {
      map['images_stored_at'] = Variable<DateTime>(imagesStoredAt.value);
    }
    if (sourceUrl.present) {
      map['source_url'] = Variable<String>(sourceUrl.value);
    }
    if (coverPicture.present) {
      map['cover_picture'] = Variable<String>(coverPicture.value);
    }
    if (storyStartedAt.present) {
      map['story_started_at'] = Variable<DateTime>(storyStartedAt.value);
    }
    if (latestChapterAt.present) {
      map['latest_chapter_at'] = Variable<DateTime>(latestChapterAt.value);
    }
    if (coverSha256.present) {
      map['cover_sha256'] = Variable<String>(coverSha256.value);
    }
    if (readingPlace.present) {
      map['reading_place'] = Variable<String>(readingPlace.value);
    }
    if (downloadState.present) {
      map['download_state'] = Variable<String>(downloadState.value);
    }
    if (readAsIs.present) {
      map['read_as_is'] = Variable<bool>(readAsIs.value);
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
          ..write('projectId: $projectId, ')
          ..write('inputStyle: $inputStyle, ')
          ..write('synopsis: $synopsis, ')
          ..write('tags: $tags, ')
          ..write('translatedSynopsis: $translatedSynopsis, ')
          ..write('translatedTags: $translatedTags, ')
          ..write('totalChapters: $totalChapters, ')
          ..write('storyStatus: $storyStatus, ')
          ..write('coverUrl: $coverUrl, ')
          ..write('detailsUpdatedAt: $detailsUpdatedAt, ')
          ..write('imagesStoredAt: $imagesStoredAt, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('coverPicture: $coverPicture, ')
          ..write('storyStartedAt: $storyStartedAt, ')
          ..write('latestChapterAt: $latestChapterAt, ')
          ..write('coverSha256: $coverSha256, ')
          ..write('readingPlace: $readingPlace, ')
          ..write('downloadState: $downloadState, ')
          ..write('readAsIs: $readAsIs, ')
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
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES books (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _chapterIndexMeta = const VerificationMeta(
    'chapterIndex',
  );
  @override
  late final GeneratedColumn<int> chapterIndex = GeneratedColumn<int>(
    'chapter_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _translatedTitleMeta = const VerificationMeta(
    'translatedTitle',
  );
  @override
  late final GeneratedColumn<String> translatedTitle = GeneratedColumn<String>(
    'translated_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _htmlPrefixMeta = const VerificationMeta(
    'htmlPrefix',
  );
  @override
  late final GeneratedColumn<String> htmlPrefix = GeneratedColumn<String>(
    'html_prefix',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _htmlSuffixMeta = const VerificationMeta(
    'htmlSuffix',
  );
  @override
  late final GeneratedColumn<String> htmlSuffix = GeneratedColumn<String>(
    'html_suffix',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceHrefMeta = const VerificationMeta(
    'sourceHref',
  );
  @override
  late final GeneratedColumn<String> sourceHref = GeneratedColumn<String>(
    'source_href',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalFilenameMeta = const VerificationMeta(
    'originalFilename',
  );
  @override
  late final GeneratedColumn<String> originalFilename = GeneratedColumn<String>(
    'original_filename',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _imageRefsMeta = const VerificationMeta(
    'imageRefs',
  );
  @override
  late final GeneratedColumn<String> imageRefs = GeneratedColumn<String>(
    'image_refs',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceUrlMeta = const VerificationMeta(
    'sourceUrl',
  );
  @override
  late final GeneratedColumn<String> sourceUrl = GeneratedColumn<String>(
    'source_url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _translatedHtmlMeta = const VerificationMeta(
    'translatedHtml',
  );
  @override
  late final GeneratedColumn<String> translatedHtml = GeneratedColumn<String>(
    'translated_html',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(null),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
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
    imageRefs,
    sourceUrl,
    translatedHtml,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapters';
  @override
  VerificationContext validateIntegrity(
    Insertable<Chapter> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('chapter_index')) {
      context.handle(
        _chapterIndexMeta,
        chapterIndex.isAcceptableOrUnknown(
          data['chapter_index']!,
          _chapterIndexMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_chapterIndexMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('translated_title')) {
      context.handle(
        _translatedTitleMeta,
        translatedTitle.isAcceptableOrUnknown(
          data['translated_title']!,
          _translatedTitleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_translatedTitleMeta);
    }
    if (data.containsKey('html_prefix')) {
      context.handle(
        _htmlPrefixMeta,
        htmlPrefix.isAcceptableOrUnknown(data['html_prefix']!, _htmlPrefixMeta),
      );
    } else if (isInserting) {
      context.missing(_htmlPrefixMeta);
    }
    if (data.containsKey('html_suffix')) {
      context.handle(
        _htmlSuffixMeta,
        htmlSuffix.isAcceptableOrUnknown(data['html_suffix']!, _htmlSuffixMeta),
      );
    } else if (isInserting) {
      context.missing(_htmlSuffixMeta);
    }
    if (data.containsKey('source_href')) {
      context.handle(
        _sourceHrefMeta,
        sourceHref.isAcceptableOrUnknown(data['source_href']!, _sourceHrefMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceHrefMeta);
    }
    if (data.containsKey('original_filename')) {
      context.handle(
        _originalFilenameMeta,
        originalFilename.isAcceptableOrUnknown(
          data['original_filename']!,
          _originalFilenameMeta,
        ),
      );
    }
    if (data.containsKey('image_refs')) {
      context.handle(
        _imageRefsMeta,
        imageRefs.isAcceptableOrUnknown(data['image_refs']!, _imageRefsMeta),
      );
    } else if (isInserting) {
      context.missing(_imageRefsMeta);
    }
    if (data.containsKey('source_url')) {
      context.handle(
        _sourceUrlMeta,
        sourceUrl.isAcceptableOrUnknown(data['source_url']!, _sourceUrlMeta),
      );
    }
    if (data.containsKey('translated_html')) {
      context.handle(
        _translatedHtmlMeta,
        translatedHtml.isAcceptableOrUnknown(
          data['translated_html']!,
          _translatedHtmlMeta,
        ),
      );
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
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
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      chapterIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapter_index'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      translatedTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_title'],
      )!,
      htmlPrefix: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}html_prefix'],
      )!,
      htmlSuffix: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}html_suffix'],
      )!,
      sourceHref: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_href'],
      )!,
      originalFilename: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_filename'],
      ),
      imageRefs: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}image_refs'],
      )!,
      sourceUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_url'],
      ),
      translatedHtml: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_html'],
      ),
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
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

  /// A web novel chapter's page on its site, so the original can be
  /// opened. Null for a chapter from a file.
  final String? sourceUrl;

  /// Translated chapter body HTML.
  ///
  /// Optional chapter-scoped storage for translated body content.
  ///
  /// The current Markdown batch workflow primarily stores translated content
  /// in [Batches.translatedText] and uses [ChapterBatchJunction] for mapping.
  final String? translatedHtml;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const Chapter({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    required this.htmlPrefix,
    required this.htmlSuffix,
    required this.sourceHref,
    this.originalFilename,
    required this.imageRefs,
    this.sourceUrl,
    this.translatedHtml,
    this.uid,
  });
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
    if (!nullToAbsent || sourceUrl != null) {
      map['source_url'] = Variable<String>(sourceUrl);
    }
    if (!nullToAbsent || translatedHtml != null) {
      map['translated_html'] = Variable<String>(translatedHtml);
    }
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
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
      sourceUrl: sourceUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceUrl),
      translatedHtml: translatedHtml == null && nullToAbsent
          ? const Value.absent()
          : Value(translatedHtml),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory Chapter.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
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
      sourceUrl: serializer.fromJson<String?>(json['sourceUrl']),
      translatedHtml: serializer.fromJson<String?>(json['translatedHtml']),
      uid: serializer.fromJson<String?>(json['uid']),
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
      'sourceUrl': serializer.toJson<String?>(sourceUrl),
      'translatedHtml': serializer.toJson<String?>(translatedHtml),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  Chapter copyWith({
    int? id,
    String? bookId,
    int? chapterIndex,
    String? title,
    String? translatedTitle,
    String? htmlPrefix,
    String? htmlSuffix,
    String? sourceHref,
    Value<String?> originalFilename = const Value.absent(),
    String? imageRefs,
    Value<String?> sourceUrl = const Value.absent(),
    Value<String?> translatedHtml = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => Chapter(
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
    sourceUrl: sourceUrl.present ? sourceUrl.value : this.sourceUrl,
    translatedHtml: translatedHtml.present
        ? translatedHtml.value
        : this.translatedHtml,
    uid: uid.present ? uid.value : this.uid,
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
      htmlPrefix: data.htmlPrefix.present
          ? data.htmlPrefix.value
          : this.htmlPrefix,
      htmlSuffix: data.htmlSuffix.present
          ? data.htmlSuffix.value
          : this.htmlSuffix,
      sourceHref: data.sourceHref.present
          ? data.sourceHref.value
          : this.sourceHref,
      originalFilename: data.originalFilename.present
          ? data.originalFilename.value
          : this.originalFilename,
      imageRefs: data.imageRefs.present ? data.imageRefs.value : this.imageRefs,
      sourceUrl: data.sourceUrl.present ? data.sourceUrl.value : this.sourceUrl,
      translatedHtml: data.translatedHtml.present
          ? data.translatedHtml.value
          : this.translatedHtml,
      uid: data.uid.present ? data.uid.value : this.uid,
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
          ..write('imageRefs: $imageRefs, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('translatedHtml: $translatedHtml, ')
          ..write('uid: $uid')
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
    imageRefs,
    sourceUrl,
    translatedHtml,
    uid,
  );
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
          other.imageRefs == this.imageRefs &&
          other.sourceUrl == this.sourceUrl &&
          other.translatedHtml == this.translatedHtml &&
          other.uid == this.uid);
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
  final Value<String?> sourceUrl;
  final Value<String?> translatedHtml;
  final Value<String?> uid;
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
    this.sourceUrl = const Value.absent(),
    this.translatedHtml = const Value.absent(),
    this.uid = const Value.absent(),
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
    this.sourceUrl = const Value.absent(),
    this.translatedHtml = const Value.absent(),
    this.uid = const Value.absent(),
  }) : bookId = Value(bookId),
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
    Expression<String>? sourceUrl,
    Expression<String>? translatedHtml,
    Expression<String>? uid,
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
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (translatedHtml != null) 'translated_html': translatedHtml,
      if (uid != null) 'uid': uid,
    });
  }

  ChaptersCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<int>? chapterIndex,
    Value<String>? title,
    Value<String>? translatedTitle,
    Value<String>? htmlPrefix,
    Value<String>? htmlSuffix,
    Value<String>? sourceHref,
    Value<String?>? originalFilename,
    Value<String>? imageRefs,
    Value<String?>? sourceUrl,
    Value<String?>? translatedHtml,
    Value<String?>? uid,
  }) {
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
      sourceUrl: sourceUrl ?? this.sourceUrl,
      translatedHtml: translatedHtml ?? this.translatedHtml,
      uid: uid ?? this.uid,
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
    if (sourceUrl.present) {
      map['source_url'] = Variable<String>(sourceUrl.value);
    }
    if (translatedHtml.present) {
      map['translated_html'] = Variable<String>(translatedHtml.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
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
          ..write('imageRefs: $imageRefs, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('translatedHtml: $translatedHtml, ')
          ..write('uid: $uid')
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
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES books (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _batchIndexMeta = const VerificationMeta(
    'batchIndex',
  );
  @override
  late final GeneratedColumn<int> batchIndex = GeneratedColumn<int>(
    'batch_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _batchTypeMeta = const VerificationMeta(
    'batchType',
  );
  @override
  late final GeneratedColumn<String> batchType = GeneratedColumn<String>(
    'batch_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalTextMeta = const VerificationMeta(
    'originalText',
  );
  @override
  late final GeneratedColumn<String> originalText = GeneratedColumn<String>(
    'original_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _translatedTextMeta = const VerificationMeta(
    'translatedText',
  );
  @override
  late final GeneratedColumn<String> translatedText = GeneratedColumn<String>(
    'translated_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isTranslatedMeta = const VerificationMeta(
    'isTranslated',
  );
  @override
  late final GeneratedColumn<bool> isTranslated = GeneratedColumn<bool>(
    'is_translated',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_translated" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _translatedAtMeta = const VerificationMeta(
    'translatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> translatedAt = GeneratedColumn<DateTime>(
    'translated_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isExportedMeta = const VerificationMeta(
    'isExported',
  );
  @override
  late final GeneratedColumn<bool> isExported = GeneratedColumn<bool>(
    'is_exported',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_exported" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _chapterTitlesMeta = const VerificationMeta(
    'chapterTitles',
  );
  @override
  late final GeneratedColumn<String> chapterTitles = GeneratedColumn<String>(
    'chapter_titles',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _sourceMarkdownMeta = const VerificationMeta(
    'sourceMarkdown',
  );
  @override
  late final GeneratedColumn<String> sourceMarkdown = GeneratedColumn<String>(
    'source_markdown',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _translatedMarkdownMeta =
      const VerificationMeta('translatedMarkdown');
  @override
  late final GeneratedColumn<String> translatedMarkdown =
      GeneratedColumn<String>(
        'translated_markdown',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _reviewStatusMeta = const VerificationMeta(
    'reviewStatus',
  );
  @override
  late final GeneratedColumn<String> reviewStatus = GeneratedColumn<String>(
    'review_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _issuesMeta = const VerificationMeta('issues');
  @override
  late final GeneratedColumn<String> issues = GeneratedColumn<String>(
    'issues',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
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
    isExported,
    summary,
    chapterTitles,
    sourceMarkdown,
    translatedMarkdown,
    reviewStatus,
    issues,
    revision,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'batches';
  @override
  VerificationContext validateIntegrity(
    Insertable<TranslationBatch> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('batch_index')) {
      context.handle(
        _batchIndexMeta,
        batchIndex.isAcceptableOrUnknown(data['batch_index']!, _batchIndexMeta),
      );
    } else if (isInserting) {
      context.missing(_batchIndexMeta);
    }
    if (data.containsKey('batch_type')) {
      context.handle(
        _batchTypeMeta,
        batchType.isAcceptableOrUnknown(data['batch_type']!, _batchTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_batchTypeMeta);
    }
    if (data.containsKey('original_text')) {
      context.handle(
        _originalTextMeta,
        originalText.isAcceptableOrUnknown(
          data['original_text']!,
          _originalTextMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_originalTextMeta);
    }
    if (data.containsKey('translated_text')) {
      context.handle(
        _translatedTextMeta,
        translatedText.isAcceptableOrUnknown(
          data['translated_text']!,
          _translatedTextMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_translatedTextMeta);
    }
    if (data.containsKey('is_translated')) {
      context.handle(
        _isTranslatedMeta,
        isTranslated.isAcceptableOrUnknown(
          data['is_translated']!,
          _isTranslatedMeta,
        ),
      );
    }
    if (data.containsKey('translated_at')) {
      context.handle(
        _translatedAtMeta,
        translatedAt.isAcceptableOrUnknown(
          data['translated_at']!,
          _translatedAtMeta,
        ),
      );
    }
    if (data.containsKey('is_exported')) {
      context.handle(
        _isExportedMeta,
        isExported.isAcceptableOrUnknown(data['is_exported']!, _isExportedMeta),
      );
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('chapter_titles')) {
      context.handle(
        _chapterTitlesMeta,
        chapterTitles.isAcceptableOrUnknown(
          data['chapter_titles']!,
          _chapterTitlesMeta,
        ),
      );
    }
    if (data.containsKey('source_markdown')) {
      context.handle(
        _sourceMarkdownMeta,
        sourceMarkdown.isAcceptableOrUnknown(
          data['source_markdown']!,
          _sourceMarkdownMeta,
        ),
      );
    }
    if (data.containsKey('translated_markdown')) {
      context.handle(
        _translatedMarkdownMeta,
        translatedMarkdown.isAcceptableOrUnknown(
          data['translated_markdown']!,
          _translatedMarkdownMeta,
        ),
      );
    }
    if (data.containsKey('review_status')) {
      context.handle(
        _reviewStatusMeta,
        reviewStatus.isAcceptableOrUnknown(
          data['review_status']!,
          _reviewStatusMeta,
        ),
      );
    }
    if (data.containsKey('issues')) {
      context.handle(
        _issuesMeta,
        issues.isAcceptableOrUnknown(data['issues']!, _issuesMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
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
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      batchIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}batch_index'],
      )!,
      batchType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}batch_type'],
      )!,
      originalText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_text'],
      )!,
      translatedText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_text'],
      )!,
      isTranslated: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_translated'],
      )!,
      translatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}translated_at'],
      ),
      isExported: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_exported'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      )!,
      chapterTitles: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_titles'],
      )!,
      sourceMarkdown: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_markdown'],
      )!,
      translatedMarkdown: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translated_markdown'],
      )!,
      reviewStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}review_status'],
      )!,
      issues: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}issues'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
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

  /// Batch summary (2-3 sentence summary of the batch content)
  final String summary;

  /// Chapter titles included in this batch (JSON array)
  final String chapterTitles;

  /// Source Markdown sent to the model, one entry per page (JSON array).
  /// Empty until the batch is translated.
  final String sourceMarkdown;

  /// Translated Markdown, one entry per page (JSON array). A null entry is a
  /// page kept as the original (image-only or empty). [translatedText] is
  /// rendered from this, so edits change this and re-render.
  final String translatedMarkdown;

  /// Review status: pending, clean, needs_review or failed.
  final String reviewStatus;

  /// Problems found by the checks, the AI review and notes (JSON array).
  final String issues;

  /// Bumped on every change to the translation, so a stale edit can be
  /// detected.
  final int revision;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const TranslationBatch({
    required this.id,
    required this.bookId,
    required this.batchIndex,
    required this.batchType,
    required this.originalText,
    required this.translatedText,
    required this.isTranslated,
    this.translatedAt,
    required this.isExported,
    required this.summary,
    required this.chapterTitles,
    required this.sourceMarkdown,
    required this.translatedMarkdown,
    required this.reviewStatus,
    required this.issues,
    required this.revision,
    this.uid,
  });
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
    map['summary'] = Variable<String>(summary);
    map['chapter_titles'] = Variable<String>(chapterTitles);
    map['source_markdown'] = Variable<String>(sourceMarkdown);
    map['translated_markdown'] = Variable<String>(translatedMarkdown);
    map['review_status'] = Variable<String>(reviewStatus);
    map['issues'] = Variable<String>(issues);
    map['revision'] = Variable<int>(revision);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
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
      summary: Value(summary),
      chapterTitles: Value(chapterTitles),
      sourceMarkdown: Value(sourceMarkdown),
      translatedMarkdown: Value(translatedMarkdown),
      reviewStatus: Value(reviewStatus),
      issues: Value(issues),
      revision: Value(revision),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory TranslationBatch.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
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
      summary: serializer.fromJson<String>(json['summary']),
      chapterTitles: serializer.fromJson<String>(json['chapterTitles']),
      sourceMarkdown: serializer.fromJson<String>(json['sourceMarkdown']),
      translatedMarkdown: serializer.fromJson<String>(
        json['translatedMarkdown'],
      ),
      reviewStatus: serializer.fromJson<String>(json['reviewStatus']),
      issues: serializer.fromJson<String>(json['issues']),
      revision: serializer.fromJson<int>(json['revision']),
      uid: serializer.fromJson<String?>(json['uid']),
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
      'summary': serializer.toJson<String>(summary),
      'chapterTitles': serializer.toJson<String>(chapterTitles),
      'sourceMarkdown': serializer.toJson<String>(sourceMarkdown),
      'translatedMarkdown': serializer.toJson<String>(translatedMarkdown),
      'reviewStatus': serializer.toJson<String>(reviewStatus),
      'issues': serializer.toJson<String>(issues),
      'revision': serializer.toJson<int>(revision),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  TranslationBatch copyWith({
    int? id,
    String? bookId,
    int? batchIndex,
    String? batchType,
    String? originalText,
    String? translatedText,
    bool? isTranslated,
    Value<DateTime?> translatedAt = const Value.absent(),
    bool? isExported,
    String? summary,
    String? chapterTitles,
    String? sourceMarkdown,
    String? translatedMarkdown,
    String? reviewStatus,
    String? issues,
    int? revision,
    Value<String?> uid = const Value.absent(),
  }) => TranslationBatch(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    batchIndex: batchIndex ?? this.batchIndex,
    batchType: batchType ?? this.batchType,
    originalText: originalText ?? this.originalText,
    translatedText: translatedText ?? this.translatedText,
    isTranslated: isTranslated ?? this.isTranslated,
    translatedAt: translatedAt.present ? translatedAt.value : this.translatedAt,
    isExported: isExported ?? this.isExported,
    summary: summary ?? this.summary,
    chapterTitles: chapterTitles ?? this.chapterTitles,
    sourceMarkdown: sourceMarkdown ?? this.sourceMarkdown,
    translatedMarkdown: translatedMarkdown ?? this.translatedMarkdown,
    reviewStatus: reviewStatus ?? this.reviewStatus,
    issues: issues ?? this.issues,
    revision: revision ?? this.revision,
    uid: uid.present ? uid.value : this.uid,
  );
  TranslationBatch copyWithCompanion(BatchesCompanion data) {
    return TranslationBatch(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      batchIndex: data.batchIndex.present
          ? data.batchIndex.value
          : this.batchIndex,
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
      isExported: data.isExported.present
          ? data.isExported.value
          : this.isExported,
      summary: data.summary.present ? data.summary.value : this.summary,
      chapterTitles: data.chapterTitles.present
          ? data.chapterTitles.value
          : this.chapterTitles,
      sourceMarkdown: data.sourceMarkdown.present
          ? data.sourceMarkdown.value
          : this.sourceMarkdown,
      translatedMarkdown: data.translatedMarkdown.present
          ? data.translatedMarkdown.value
          : this.translatedMarkdown,
      reviewStatus: data.reviewStatus.present
          ? data.reviewStatus.value
          : this.reviewStatus,
      issues: data.issues.present ? data.issues.value : this.issues,
      revision: data.revision.present ? data.revision.value : this.revision,
      uid: data.uid.present ? data.uid.value : this.uid,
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
          ..write('isExported: $isExported, ')
          ..write('summary: $summary, ')
          ..write('chapterTitles: $chapterTitles, ')
          ..write('sourceMarkdown: $sourceMarkdown, ')
          ..write('translatedMarkdown: $translatedMarkdown, ')
          ..write('reviewStatus: $reviewStatus, ')
          ..write('issues: $issues, ')
          ..write('revision: $revision, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    batchIndex,
    batchType,
    originalText,
    translatedText,
    isTranslated,
    translatedAt,
    isExported,
    summary,
    chapterTitles,
    sourceMarkdown,
    translatedMarkdown,
    reviewStatus,
    issues,
    revision,
    uid,
  );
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
          other.isExported == this.isExported &&
          other.summary == this.summary &&
          other.chapterTitles == this.chapterTitles &&
          other.sourceMarkdown == this.sourceMarkdown &&
          other.translatedMarkdown == this.translatedMarkdown &&
          other.reviewStatus == this.reviewStatus &&
          other.issues == this.issues &&
          other.revision == this.revision &&
          other.uid == this.uid);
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
  final Value<String> summary;
  final Value<String> chapterTitles;
  final Value<String> sourceMarkdown;
  final Value<String> translatedMarkdown;
  final Value<String> reviewStatus;
  final Value<String> issues;
  final Value<int> revision;
  final Value<String?> uid;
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
    this.summary = const Value.absent(),
    this.chapterTitles = const Value.absent(),
    this.sourceMarkdown = const Value.absent(),
    this.translatedMarkdown = const Value.absent(),
    this.reviewStatus = const Value.absent(),
    this.issues = const Value.absent(),
    this.revision = const Value.absent(),
    this.uid = const Value.absent(),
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
    this.summary = const Value.absent(),
    this.chapterTitles = const Value.absent(),
    this.sourceMarkdown = const Value.absent(),
    this.translatedMarkdown = const Value.absent(),
    this.reviewStatus = const Value.absent(),
    this.issues = const Value.absent(),
    this.revision = const Value.absent(),
    this.uid = const Value.absent(),
  }) : bookId = Value(bookId),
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
    Expression<String>? summary,
    Expression<String>? chapterTitles,
    Expression<String>? sourceMarkdown,
    Expression<String>? translatedMarkdown,
    Expression<String>? reviewStatus,
    Expression<String>? issues,
    Expression<int>? revision,
    Expression<String>? uid,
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
      if (summary != null) 'summary': summary,
      if (chapterTitles != null) 'chapter_titles': chapterTitles,
      if (sourceMarkdown != null) 'source_markdown': sourceMarkdown,
      if (translatedMarkdown != null) 'translated_markdown': translatedMarkdown,
      if (reviewStatus != null) 'review_status': reviewStatus,
      if (issues != null) 'issues': issues,
      if (revision != null) 'revision': revision,
      if (uid != null) 'uid': uid,
    });
  }

  BatchesCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<int>? batchIndex,
    Value<String>? batchType,
    Value<String>? originalText,
    Value<String>? translatedText,
    Value<bool>? isTranslated,
    Value<DateTime?>? translatedAt,
    Value<bool>? isExported,
    Value<String>? summary,
    Value<String>? chapterTitles,
    Value<String>? sourceMarkdown,
    Value<String>? translatedMarkdown,
    Value<String>? reviewStatus,
    Value<String>? issues,
    Value<int>? revision,
    Value<String?>? uid,
  }) {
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
      summary: summary ?? this.summary,
      chapterTitles: chapterTitles ?? this.chapterTitles,
      sourceMarkdown: sourceMarkdown ?? this.sourceMarkdown,
      translatedMarkdown: translatedMarkdown ?? this.translatedMarkdown,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      issues: issues ?? this.issues,
      revision: revision ?? this.revision,
      uid: uid ?? this.uid,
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
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (chapterTitles.present) {
      map['chapter_titles'] = Variable<String>(chapterTitles.value);
    }
    if (sourceMarkdown.present) {
      map['source_markdown'] = Variable<String>(sourceMarkdown.value);
    }
    if (translatedMarkdown.present) {
      map['translated_markdown'] = Variable<String>(translatedMarkdown.value);
    }
    if (reviewStatus.present) {
      map['review_status'] = Variable<String>(reviewStatus.value);
    }
    if (issues.present) {
      map['issues'] = Variable<String>(issues.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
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
          ..write('isExported: $isExported, ')
          ..write('summary: $summary, ')
          ..write('chapterTitles: $chapterTitles, ')
          ..write('sourceMarkdown: $sourceMarkdown, ')
          ..write('translatedMarkdown: $translatedMarkdown, ')
          ..write('reviewStatus: $reviewStatus, ')
          ..write('issues: $issues, ')
          ..write('revision: $revision, ')
          ..write('uid: $uid')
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
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<int> chapterId = GeneratedColumn<int>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES chapters (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _batchIdMeta = const VerificationMeta(
    'batchId',
  );
  @override
  late final GeneratedColumn<int> batchId = GeneratedColumn<int>(
    'batch_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES batches (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _sequenceOrderMeta = const VerificationMeta(
    'sequenceOrder',
  );
  @override
  late final GeneratedColumn<int> sequenceOrder = GeneratedColumn<int>(
    'sequence_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _partNumberMeta = const VerificationMeta(
    'partNumber',
  );
  @override
  late final GeneratedColumn<int> partNumber = GeneratedColumn<int>(
    'part_number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    chapterId,
    batchId,
    sequenceOrder,
    partNumber,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapter_batch_junction';
  @override
  VerificationContext validateIntegrity(
    Insertable<ChapterBatchJunctionData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('batch_id')) {
      context.handle(
        _batchIdMeta,
        batchId.isAcceptableOrUnknown(data['batch_id']!, _batchIdMeta),
      );
    } else if (isInserting) {
      context.missing(_batchIdMeta);
    }
    if (data.containsKey('sequence_order')) {
      context.handle(
        _sequenceOrderMeta,
        sequenceOrder.isAcceptableOrUnknown(
          data['sequence_order']!,
          _sequenceOrderMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sequenceOrderMeta);
    }
    if (data.containsKey('part_number')) {
      context.handle(
        _partNumberMeta,
        partNumber.isAcceptableOrUnknown(data['part_number']!, _partNumberMeta),
      );
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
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
  ChapterBatchJunctionData map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ChapterBatchJunctionData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapter_id'],
      )!,
      batchId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}batch_id'],
      )!,
      sequenceOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence_order'],
      )!,
      partNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}part_number'],
      ),
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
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

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const ChapterBatchJunctionData({
    required this.id,
    required this.chapterId,
    required this.batchId,
    required this.sequenceOrder,
    this.partNumber,
    this.uid,
  });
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
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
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
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory ChapterBatchJunctionData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ChapterBatchJunctionData(
      id: serializer.fromJson<int>(json['id']),
      chapterId: serializer.fromJson<int>(json['chapterId']),
      batchId: serializer.fromJson<int>(json['batchId']),
      sequenceOrder: serializer.fromJson<int>(json['sequenceOrder']),
      partNumber: serializer.fromJson<int?>(json['partNumber']),
      uid: serializer.fromJson<String?>(json['uid']),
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
      'uid': serializer.toJson<String?>(uid),
    };
  }

  ChapterBatchJunctionData copyWith({
    int? id,
    int? chapterId,
    int? batchId,
    int? sequenceOrder,
    Value<int?> partNumber = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => ChapterBatchJunctionData(
    id: id ?? this.id,
    chapterId: chapterId ?? this.chapterId,
    batchId: batchId ?? this.batchId,
    sequenceOrder: sequenceOrder ?? this.sequenceOrder,
    partNumber: partNumber.present ? partNumber.value : this.partNumber,
    uid: uid.present ? uid.value : this.uid,
  );
  ChapterBatchJunctionData copyWithCompanion(
    ChapterBatchJunctionCompanion data,
  ) {
    return ChapterBatchJunctionData(
      id: data.id.present ? data.id.value : this.id,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      batchId: data.batchId.present ? data.batchId.value : this.batchId,
      sequenceOrder: data.sequenceOrder.present
          ? data.sequenceOrder.value
          : this.sequenceOrder,
      partNumber: data.partNumber.present
          ? data.partNumber.value
          : this.partNumber,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ChapterBatchJunctionData(')
          ..write('id: $id, ')
          ..write('chapterId: $chapterId, ')
          ..write('batchId: $batchId, ')
          ..write('sequenceOrder: $sequenceOrder, ')
          ..write('partNumber: $partNumber, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, chapterId, batchId, sequenceOrder, partNumber, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ChapterBatchJunctionData &&
          other.id == this.id &&
          other.chapterId == this.chapterId &&
          other.batchId == this.batchId &&
          other.sequenceOrder == this.sequenceOrder &&
          other.partNumber == this.partNumber &&
          other.uid == this.uid);
}

class ChapterBatchJunctionCompanion
    extends UpdateCompanion<ChapterBatchJunctionData> {
  final Value<int> id;
  final Value<int> chapterId;
  final Value<int> batchId;
  final Value<int> sequenceOrder;
  final Value<int?> partNumber;
  final Value<String?> uid;
  const ChapterBatchJunctionCompanion({
    this.id = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.batchId = const Value.absent(),
    this.sequenceOrder = const Value.absent(),
    this.partNumber = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ChapterBatchJunctionCompanion.insert({
    this.id = const Value.absent(),
    required int chapterId,
    required int batchId,
    required int sequenceOrder,
    this.partNumber = const Value.absent(),
    this.uid = const Value.absent(),
  }) : chapterId = Value(chapterId),
       batchId = Value(batchId),
       sequenceOrder = Value(sequenceOrder);
  static Insertable<ChapterBatchJunctionData> custom({
    Expression<int>? id,
    Expression<int>? chapterId,
    Expression<int>? batchId,
    Expression<int>? sequenceOrder,
    Expression<int>? partNumber,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chapterId != null) 'chapter_id': chapterId,
      if (batchId != null) 'batch_id': batchId,
      if (sequenceOrder != null) 'sequence_order': sequenceOrder,
      if (partNumber != null) 'part_number': partNumber,
      if (uid != null) 'uid': uid,
    });
  }

  ChapterBatchJunctionCompanion copyWith({
    Value<int>? id,
    Value<int>? chapterId,
    Value<int>? batchId,
    Value<int>? sequenceOrder,
    Value<int?>? partNumber,
    Value<String?>? uid,
  }) {
    return ChapterBatchJunctionCompanion(
      id: id ?? this.id,
      chapterId: chapterId ?? this.chapterId,
      batchId: batchId ?? this.batchId,
      sequenceOrder: sequenceOrder ?? this.sequenceOrder,
      partNumber: partNumber ?? this.partNumber,
      uid: uid ?? this.uid,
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
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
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
          ..write('partNumber: $partNumber, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $AiSessionsTable extends AiSessions
    with TableInfo<$AiSessionsTable, AiSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES books (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messagesMeta = const VerificationMeta(
    'messages',
  );
  @override
  late final GeneratedColumn<String> messages = GeneratedColumn<String>(
    'messages',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<bool> active = GeneratedColumn<bool>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("active" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    kind,
    messages,
    state,
    active,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('messages')) {
      context.handle(
        _messagesMeta,
        messages.isAcceptableOrUnknown(data['messages']!, _messagesMeta),
      );
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiSessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      messages: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}messages'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}active'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AiSessionsTable createAlias(String alias) {
    return $AiSessionsTable(attachedDatabase, alias);
  }
}

class AiSessionRow extends DataClass implements Insertable<AiSessionRow> {
  final int id;
  final String bookId;

  /// `translator` or `editor`.
  final String kind;

  /// The conversation as a JSON array of multi_provider_ai chat messages.
  final String messages;

  /// Extra state the owner keeps beside the messages (JSON object).
  final String state;

  /// Only one session of a kind is active per book; older ones are kept
  /// closed for reference.
  final bool active;
  final DateTime updatedAt;
  const AiSessionRow({
    required this.id,
    required this.bookId,
    required this.kind,
    required this.messages,
    required this.state,
    required this.active,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['kind'] = Variable<String>(kind);
    map['messages'] = Variable<String>(messages);
    map['state'] = Variable<String>(state);
    map['active'] = Variable<bool>(active);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  AiSessionsCompanion toCompanion(bool nullToAbsent) {
    return AiSessionsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      kind: Value(kind),
      messages: Value(messages),
      state: Value(state),
      active: Value(active),
      updatedAt: Value(updatedAt),
    );
  }

  factory AiSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiSessionRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      kind: serializer.fromJson<String>(json['kind']),
      messages: serializer.fromJson<String>(json['messages']),
      state: serializer.fromJson<String>(json['state']),
      active: serializer.fromJson<bool>(json['active']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'kind': serializer.toJson<String>(kind),
      'messages': serializer.toJson<String>(messages),
      'state': serializer.toJson<String>(state),
      'active': serializer.toJson<bool>(active),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AiSessionRow copyWith({
    int? id,
    String? bookId,
    String? kind,
    String? messages,
    String? state,
    bool? active,
    DateTime? updatedAt,
  }) => AiSessionRow(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    kind: kind ?? this.kind,
    messages: messages ?? this.messages,
    state: state ?? this.state,
    active: active ?? this.active,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AiSessionRow copyWithCompanion(AiSessionsCompanion data) {
    return AiSessionRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      kind: data.kind.present ? data.kind.value : this.kind,
      messages: data.messages.present ? data.messages.value : this.messages,
      state: data.state.present ? data.state.value : this.state,
      active: data.active.present ? data.active.value : this.active,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiSessionRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('kind: $kind, ')
          ..write('messages: $messages, ')
          ..write('state: $state, ')
          ..write('active: $active, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, bookId, kind, messages, state, active, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiSessionRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.kind == this.kind &&
          other.messages == this.messages &&
          other.state == this.state &&
          other.active == this.active &&
          other.updatedAt == this.updatedAt);
}

class AiSessionsCompanion extends UpdateCompanion<AiSessionRow> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<String> kind;
  final Value<String> messages;
  final Value<String> state;
  final Value<bool> active;
  final Value<DateTime> updatedAt;
  const AiSessionsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.kind = const Value.absent(),
    this.messages = const Value.absent(),
    this.state = const Value.absent(),
    this.active = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  AiSessionsCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required String kind,
    this.messages = const Value.absent(),
    this.state = const Value.absent(),
    this.active = const Value.absent(),
    required DateTime updatedAt,
  }) : bookId = Value(bookId),
       kind = Value(kind),
       updatedAt = Value(updatedAt);
  static Insertable<AiSessionRow> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<String>? kind,
    Expression<String>? messages,
    Expression<String>? state,
    Expression<bool>? active,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (kind != null) 'kind': kind,
      if (messages != null) 'messages': messages,
      if (state != null) 'state': state,
      if (active != null) 'active': active,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  AiSessionsCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<String>? kind,
    Value<String>? messages,
    Value<String>? state,
    Value<bool>? active,
    Value<DateTime>? updatedAt,
  }) {
    return AiSessionsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      kind: kind ?? this.kind,
      messages: messages ?? this.messages,
      state: state ?? this.state,
      active: active ?? this.active,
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
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (messages.present) {
      map['messages'] = Variable<String>(messages.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (active.present) {
      map['active'] = Variable<bool>(active.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiSessionsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('kind: $kind, ')
          ..write('messages: $messages, ')
          ..write('state: $state, ')
          ..write('active: $active, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ProjectsTable extends Projects with TableInfo<$ProjectsTable, Project> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProjectsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, createdAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'projects';
  @override
  VerificationContext validateIntegrity(
    Insertable<Project> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Project map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Project(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $ProjectsTable createAlias(String alias) {
    return $ProjectsTable(attachedDatabase, alias);
  }
}

class Project extends DataClass implements Insertable<Project> {
  final int id;
  final String name;
  final DateTime createdAt;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      name: Value(name),
      createdAt: Value(createdAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory Project.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Project(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  Project copyWith({
    int? id,
    String? name,
    DateTime? createdAt,
    Value<String?> uid = const Value.absent(),
  }) => Project(
    id: id ?? this.id,
    name: name ?? this.name,
    createdAt: createdAt ?? this.createdAt,
    uid: uid.present ? uid.value : this.uid,
  );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, createdAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.name == this.name &&
          other.createdAt == this.createdAt &&
          other.uid == this.uid);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<int> id;
  final Value<String> name;
  final Value<DateTime> createdAt;
  final Value<String?> uid;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ProjectsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required DateTime createdAt,
    this.uid = const Value.absent(),
  }) : name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<Project> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
      if (uid != null) 'uid': uid,
    });
  }

  ProjectsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<DateTime>? createdAt,
    Value<String?>? uid,
  }) {
    return ProjectsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProjectsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $BookImagesTable extends BookImages
    with TableInfo<$BookImagesTable, BookImage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookImagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES books (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sha256Meta = const VerificationMeta('sha256');
  @override
  late final GeneratedColumn<String> sha256 = GeneratedColumn<String>(
    'sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaTypeMeta = const VerificationMeta(
    'mediaType',
  );
  @override
  late final GeneratedColumn<String> mediaType = GeneratedColumn<String>(
    'media_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _byteSizeMeta = const VerificationMeta(
    'byteSize',
  );
  @override
  late final GeneratedColumn<int> byteSize = GeneratedColumn<int>(
    'byte_size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    path,
    sha256,
    mediaType,
    byteSize,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'book_images';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookImage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('sha256')) {
      context.handle(
        _sha256Meta,
        sha256.isAcceptableOrUnknown(data['sha256']!, _sha256Meta),
      );
    } else if (isInserting) {
      context.missing(_sha256Meta);
    }
    if (data.containsKey('media_type')) {
      context.handle(
        _mediaTypeMeta,
        mediaType.isAcceptableOrUnknown(data['media_type']!, _mediaTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaTypeMeta);
    }
    if (data.containsKey('byte_size')) {
      context.handle(
        _byteSizeMeta,
        byteSize.isAcceptableOrUnknown(data['byte_size']!, _byteSizeMeta),
      );
    } else if (isInserting) {
      context.missing(_byteSizeMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {bookId, path},
  ];
  @override
  BookImage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookImage(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      sha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sha256'],
      )!,
      mediaType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_type'],
      )!,
      byteSize: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}byte_size'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $BookImagesTable createAlias(String alias) {
    return $BookImagesTable(attachedDatabase, alias);
  }
}

class BookImage extends DataClass implements Insertable<BookImage> {
  final int id;
  final String bookId;

  /// The picture's path in the book, relative to the EPUB's package
  /// document (`Images/cover.jpg`), as the chapters refer to it.
  final String path;

  /// SHA-256 of the bytes, in hex: names the file holding them.
  final String sha256;
  final String mediaType;
  final int byteSize;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const BookImage({
    required this.id,
    required this.bookId,
    required this.path,
    required this.sha256,
    required this.mediaType,
    required this.byteSize,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['path'] = Variable<String>(path);
    map['sha256'] = Variable<String>(sha256);
    map['media_type'] = Variable<String>(mediaType);
    map['byte_size'] = Variable<int>(byteSize);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  BookImagesCompanion toCompanion(bool nullToAbsent) {
    return BookImagesCompanion(
      id: Value(id),
      bookId: Value(bookId),
      path: Value(path),
      sha256: Value(sha256),
      mediaType: Value(mediaType),
      byteSize: Value(byteSize),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory BookImage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookImage(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      path: serializer.fromJson<String>(json['path']),
      sha256: serializer.fromJson<String>(json['sha256']),
      mediaType: serializer.fromJson<String>(json['mediaType']),
      byteSize: serializer.fromJson<int>(json['byteSize']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'path': serializer.toJson<String>(path),
      'sha256': serializer.toJson<String>(sha256),
      'mediaType': serializer.toJson<String>(mediaType),
      'byteSize': serializer.toJson<int>(byteSize),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  BookImage copyWith({
    int? id,
    String? bookId,
    String? path,
    String? sha256,
    String? mediaType,
    int? byteSize,
    Value<String?> uid = const Value.absent(),
  }) => BookImage(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    path: path ?? this.path,
    sha256: sha256 ?? this.sha256,
    mediaType: mediaType ?? this.mediaType,
    byteSize: byteSize ?? this.byteSize,
    uid: uid.present ? uid.value : this.uid,
  );
  BookImage copyWithCompanion(BookImagesCompanion data) {
    return BookImage(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      path: data.path.present ? data.path.value : this.path,
      sha256: data.sha256.present ? data.sha256.value : this.sha256,
      mediaType: data.mediaType.present ? data.mediaType.value : this.mediaType,
      byteSize: data.byteSize.present ? data.byteSize.value : this.byteSize,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookImage(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('path: $path, ')
          ..write('sha256: $sha256, ')
          ..write('mediaType: $mediaType, ')
          ..write('byteSize: $byteSize, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, bookId, path, sha256, mediaType, byteSize, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookImage &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.path == this.path &&
          other.sha256 == this.sha256 &&
          other.mediaType == this.mediaType &&
          other.byteSize == this.byteSize &&
          other.uid == this.uid);
}

class BookImagesCompanion extends UpdateCompanion<BookImage> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<String> path;
  final Value<String> sha256;
  final Value<String> mediaType;
  final Value<int> byteSize;
  final Value<String?> uid;
  const BookImagesCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.path = const Value.absent(),
    this.sha256 = const Value.absent(),
    this.mediaType = const Value.absent(),
    this.byteSize = const Value.absent(),
    this.uid = const Value.absent(),
  });
  BookImagesCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required String path,
    required String sha256,
    required String mediaType,
    required int byteSize,
    this.uid = const Value.absent(),
  }) : bookId = Value(bookId),
       path = Value(path),
       sha256 = Value(sha256),
       mediaType = Value(mediaType),
       byteSize = Value(byteSize);
  static Insertable<BookImage> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<String>? path,
    Expression<String>? sha256,
    Expression<String>? mediaType,
    Expression<int>? byteSize,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (path != null) 'path': path,
      if (sha256 != null) 'sha256': sha256,
      if (mediaType != null) 'media_type': mediaType,
      if (byteSize != null) 'byte_size': byteSize,
      if (uid != null) 'uid': uid,
    });
  }

  BookImagesCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<String>? path,
    Value<String>? sha256,
    Value<String>? mediaType,
    Value<int>? byteSize,
    Value<String?>? uid,
  }) {
    return BookImagesCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      path: path ?? this.path,
      sha256: sha256 ?? this.sha256,
      mediaType: mediaType ?? this.mediaType,
      byteSize: byteSize ?? this.byteSize,
      uid: uid ?? this.uid,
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
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (sha256.present) {
      map['sha256'] = Variable<String>(sha256.value);
    }
    if (mediaType.present) {
      map['media_type'] = Variable<String>(mediaType.value);
    }
    if (byteSize.present) {
      map['byte_size'] = Variable<int>(byteSize.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookImagesCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('path: $path, ')
          ..write('sha256: $sha256, ')
          ..write('mediaType: $mediaType, ')
          ..write('byteSize: $byteSize, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $ShelvesTable extends Shelves with TableInfo<$ShelvesTable, Shelf> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShelvesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, position, createdAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shelves';
  @override
  VerificationContext validateIntegrity(
    Insertable<Shelf> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Shelf map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Shelf(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $ShelvesTable createAlias(String alias) {
    return $ShelvesTable(attachedDatabase, alias);
  }
}

class Shelf extends DataClass implements Insertable<Shelf> {
  final int id;
  final String name;

  /// Where the shelf comes in the library's row of shelves, lowest first.
  final int position;
  final DateTime createdAt;

  /// The row's id on every device, for sync (`drift_row_sync`): made from
  /// the name the shelf was created with, so a "Reading" shelf made on two
  /// devices before they synced is one shelf.
  final String? uid;
  const Shelf({
    required this.id,
    required this.name,
    required this.position,
    required this.createdAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['position'] = Variable<int>(position);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  ShelvesCompanion toCompanion(bool nullToAbsent) {
    return ShelvesCompanion(
      id: Value(id),
      name: Value(name),
      position: Value(position),
      createdAt: Value(createdAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory Shelf.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Shelf(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      position: serializer.fromJson<int>(json['position']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'position': serializer.toJson<int>(position),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  Shelf copyWith({
    int? id,
    String? name,
    int? position,
    DateTime? createdAt,
    Value<String?> uid = const Value.absent(),
  }) => Shelf(
    id: id ?? this.id,
    name: name ?? this.name,
    position: position ?? this.position,
    createdAt: createdAt ?? this.createdAt,
    uid: uid.present ? uid.value : this.uid,
  );
  Shelf copyWithCompanion(ShelvesCompanion data) {
    return Shelf(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      position: data.position.present ? data.position.value : this.position,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Shelf(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('position: $position, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, position, createdAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Shelf &&
          other.id == this.id &&
          other.name == this.name &&
          other.position == this.position &&
          other.createdAt == this.createdAt &&
          other.uid == this.uid);
}

class ShelvesCompanion extends UpdateCompanion<Shelf> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> position;
  final Value<DateTime> createdAt;
  final Value<String?> uid;
  const ShelvesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.position = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ShelvesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.position = const Value.absent(),
    required DateTime createdAt,
    this.uid = const Value.absent(),
  }) : name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<Shelf> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? position,
    Expression<DateTime>? createdAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (position != null) 'position': position,
      if (createdAt != null) 'created_at': createdAt,
      if (uid != null) 'uid': uid,
    });
  }

  ShelvesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? position,
    Value<DateTime>? createdAt,
    Value<String?>? uid,
  }) {
    return ShelvesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShelvesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('position: $position, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $ShelfSeriesTable extends ShelfSeries
    with TableInfo<$ShelfSeriesTable, ShelfSeriesEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShelfSeriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _shelfIdMeta = const VerificationMeta(
    'shelfId',
  );
  @override
  late final GeneratedColumn<int> shelfId = GeneratedColumn<int>(
    'shelf_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _projectIdMeta = const VerificationMeta(
    'projectId',
  );
  @override
  late final GeneratedColumn<int> projectId = GeneratedColumn<int>(
    'project_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<String> uid = GeneratedColumn<String>(
    'uid',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, shelfId, projectId, addedAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shelf_series';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShelfSeriesEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('shelf_id')) {
      context.handle(
        _shelfIdMeta,
        shelfId.isAcceptableOrUnknown(data['shelf_id']!, _shelfIdMeta),
      );
    } else if (isInserting) {
      context.missing(_shelfIdMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {shelfId, projectId},
  ];
  @override
  ShelfSeriesEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShelfSeriesEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      shelfId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}shelf_id'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}project_id'],
      )!,
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $ShelfSeriesTable createAlias(String alias) {
    return $ShelfSeriesTable(attachedDatabase, alias);
  }
}

class ShelfSeriesEntry extends DataClass
    implements Insertable<ShelfSeriesEntry> {
  final int id;
  final int shelfId;
  final int projectId;

  /// When the series was put on the shelf.
  final DateTime addedAt;

  /// The row's id on every device, for sync.
  final String? uid;
  const ShelfSeriesEntry({
    required this.id,
    required this.shelfId,
    required this.projectId,
    required this.addedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['shelf_id'] = Variable<int>(shelfId);
    map['project_id'] = Variable<int>(projectId);
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  ShelfSeriesCompanion toCompanion(bool nullToAbsent) {
    return ShelfSeriesCompanion(
      id: Value(id),
      shelfId: Value(shelfId),
      projectId: Value(projectId),
      addedAt: Value(addedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory ShelfSeriesEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShelfSeriesEntry(
      id: serializer.fromJson<int>(json['id']),
      shelfId: serializer.fromJson<int>(json['shelfId']),
      projectId: serializer.fromJson<int>(json['projectId']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'shelfId': serializer.toJson<int>(shelfId),
      'projectId': serializer.toJson<int>(projectId),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  ShelfSeriesEntry copyWith({
    int? id,
    int? shelfId,
    int? projectId,
    DateTime? addedAt,
    Value<String?> uid = const Value.absent(),
  }) => ShelfSeriesEntry(
    id: id ?? this.id,
    shelfId: shelfId ?? this.shelfId,
    projectId: projectId ?? this.projectId,
    addedAt: addedAt ?? this.addedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  ShelfSeriesEntry copyWithCompanion(ShelfSeriesCompanion data) {
    return ShelfSeriesEntry(
      id: data.id.present ? data.id.value : this.id,
      shelfId: data.shelfId.present ? data.shelfId.value : this.shelfId,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShelfSeriesEntry(')
          ..write('id: $id, ')
          ..write('shelfId: $shelfId, ')
          ..write('projectId: $projectId, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, shelfId, projectId, addedAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShelfSeriesEntry &&
          other.id == this.id &&
          other.shelfId == this.shelfId &&
          other.projectId == this.projectId &&
          other.addedAt == this.addedAt &&
          other.uid == this.uid);
}

class ShelfSeriesCompanion extends UpdateCompanion<ShelfSeriesEntry> {
  final Value<int> id;
  final Value<int> shelfId;
  final Value<int> projectId;
  final Value<DateTime> addedAt;
  final Value<String?> uid;
  const ShelfSeriesCompanion({
    this.id = const Value.absent(),
    this.shelfId = const Value.absent(),
    this.projectId = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ShelfSeriesCompanion.insert({
    this.id = const Value.absent(),
    required int shelfId,
    required int projectId,
    required DateTime addedAt,
    this.uid = const Value.absent(),
  }) : shelfId = Value(shelfId),
       projectId = Value(projectId),
       addedAt = Value(addedAt);
  static Insertable<ShelfSeriesEntry> custom({
    Expression<int>? id,
    Expression<int>? shelfId,
    Expression<int>? projectId,
    Expression<DateTime>? addedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (shelfId != null) 'shelf_id': shelfId,
      if (projectId != null) 'project_id': projectId,
      if (addedAt != null) 'added_at': addedAt,
      if (uid != null) 'uid': uid,
    });
  }

  ShelfSeriesCompanion copyWith({
    Value<int>? id,
    Value<int>? shelfId,
    Value<int>? projectId,
    Value<DateTime>? addedAt,
    Value<String?>? uid,
  }) {
    return ShelfSeriesCompanion(
      id: id ?? this.id,
      shelfId: shelfId ?? this.shelfId,
      projectId: projectId ?? this.projectId,
      addedAt: addedAt ?? this.addedAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (shelfId.present) {
      map['shelf_id'] = Variable<int>(shelfId.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShelfSeriesCompanion(')
          ..write('id: $id, ')
          ..write('shelfId: $shelfId, ')
          ..write('projectId: $projectId, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  _$AppDatabase.connect(DatabaseConnection c) : super.connect(c);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $GlossaryEntriesTable glossaryEntries = $GlossaryEntriesTable(
    this,
  );
  late final $BooksTable books = $BooksTable(this);
  late final $ChaptersTable chapters = $ChaptersTable(this);
  late final $BatchesTable batches = $BatchesTable(this);
  late final $ChapterBatchJunctionTable chapterBatchJunction =
      $ChapterBatchJunctionTable(this);
  late final $AiSessionsTable aiSessions = $AiSessionsTable(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final $BookImagesTable bookImages = $BookImagesTable(this);
  late final $ShelvesTable shelves = $ShelvesTable(this);
  late final $ShelfSeriesTable shelfSeries = $ShelfSeriesTable(this);
  late final GlossaryDao glossaryDao = GlossaryDao(this as AppDatabase);
  late final BooksDao booksDao = BooksDao(this as AppDatabase);
  late final ChaptersDao chaptersDao = ChaptersDao(this as AppDatabase);
  late final BatchesDao batchesDao = BatchesDao(this as AppDatabase);
  late final ChapterBatchJunctionDao chapterBatchJunctionDao =
      ChapterBatchJunctionDao(this as AppDatabase);
  late final AiSessionsDao aiSessionsDao = AiSessionsDao(this as AppDatabase);
  late final ProjectsDao projectsDao = ProjectsDao(this as AppDatabase);
  late final ShelvesDao shelvesDao = ShelvesDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    glossaryEntries,
    books,
    chapters,
    batches,
    chapterBatchJunction,
    aiSessions,
    projects,
    bookImages,
    shelves,
    shelfSeries,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('chapters', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('batches', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'chapters',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('chapter_batch_junction', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'batches',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('chapter_batch_junction', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('ai_sessions', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('book_images', kind: UpdateKind.delete)],
    ),
  ]);
  @override
  DriftDatabaseOptions get options =>
      const DriftDatabaseOptions(storeDateTimeAsText: true);
}

typedef $$GlossaryEntriesTableCreateCompanionBuilder =
    GlossaryEntriesCompanion Function({
      Value<int> id,
      required String term,
      required String preferredEn,
      Value<String?> notes,
      Value<int> priority,
      required List<String> aliases,
      Value<String?> lastSeenChapter,
      Value<bool> isSystem,
      required DateTime updatedAt,
      Value<int?> projectId,
      Value<String?> uid,
    });
typedef $$GlossaryEntriesTableUpdateCompanionBuilder =
    GlossaryEntriesCompanion Function({
      Value<int> id,
      Value<String> term,
      Value<String> preferredEn,
      Value<String?> notes,
      Value<int> priority,
      Value<List<String>> aliases,
      Value<String?> lastSeenChapter,
      Value<bool> isSystem,
      Value<DateTime> updatedAt,
      Value<int?> projectId,
      Value<String?> uid,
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
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get term => $composableBuilder(
    column: $table.term,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get preferredEn => $composableBuilder(
    column: $table.preferredEn,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<List<String>, List<String>, String>
  get aliases => $composableBuilder(
    column: $table.aliases,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get lastSeenChapter => $composableBuilder(
    column: $table.lastSeenChapter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSystem => $composableBuilder(
    column: $table.isSystem,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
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
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get term => $composableBuilder(
    column: $table.term,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get preferredEn => $composableBuilder(
    column: $table.preferredEn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get aliases => $composableBuilder(
    column: $table.aliases,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeenChapter => $composableBuilder(
    column: $table.lastSeenChapter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSystem => $composableBuilder(
    column: $table.isSystem,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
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

  GeneratedColumn<String> get preferredEn => $composableBuilder(
    column: $table.preferredEn,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get aliases =>
      $composableBuilder(column: $table.aliases, builder: (column) => column);

  GeneratedColumn<String> get lastSeenChapter => $composableBuilder(
    column: $table.lastSeenChapter,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isSystem =>
      $composableBuilder(column: $table.isSystem, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get projectId =>
      $composableBuilder(column: $table.projectId, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$GlossaryEntriesTableTableManager
    extends
        RootTableManager<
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
            BaseReferences<
              _$AppDatabase,
              $GlossaryEntriesTable,
              GlossaryEntryData
            >,
          ),
          GlossaryEntryData,
          PrefetchHooks Function()
        > {
  $$GlossaryEntriesTableTableManager(
    _$AppDatabase db,
    $GlossaryEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GlossaryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GlossaryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$GlossaryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> term = const Value.absent(),
                Value<String> preferredEn = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<int> priority = const Value.absent(),
                Value<List<String>> aliases = const Value.absent(),
                Value<String?> lastSeenChapter = const Value.absent(),
                Value<bool> isSystem = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int?> projectId = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => GlossaryEntriesCompanion(
                id: id,
                term: term,
                preferredEn: preferredEn,
                notes: notes,
                priority: priority,
                aliases: aliases,
                lastSeenChapter: lastSeenChapter,
                isSystem: isSystem,
                updatedAt: updatedAt,
                projectId: projectId,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String term,
                required String preferredEn,
                Value<String?> notes = const Value.absent(),
                Value<int> priority = const Value.absent(),
                required List<String> aliases,
                Value<String?> lastSeenChapter = const Value.absent(),
                Value<bool> isSystem = const Value.absent(),
                required DateTime updatedAt,
                Value<int?> projectId = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => GlossaryEntriesCompanion.insert(
                id: id,
                term: term,
                preferredEn: preferredEn,
                notes: notes,
                priority: priority,
                aliases: aliases,
                lastSeenChapter: lastSeenChapter,
                isSystem: isSystem,
                updatedAt: updatedAt,
                projectId: projectId,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GlossaryEntriesTable, GlossaryEntryData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $GlossaryEntriesTable,
                    GlossaryEntryData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GlossaryEntriesTableProcessedTableManager =
    ProcessedTableManager<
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
        BaseReferences<_$AppDatabase, $GlossaryEntriesTable, GlossaryEntryData>,
      ),
      GlossaryEntryData,
      PrefetchHooks Function()
    >;
typedef $$BooksTableCreateCompanionBuilder =
    BooksCompanion Function({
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
      Value<int?> projectId,
      Value<String?> inputStyle,
      Value<String?> synopsis,
      Value<String?> tags,
      Value<String?> translatedSynopsis,
      Value<String?> translatedTags,
      Value<int?> totalChapters,
      Value<String?> storyStatus,
      Value<String?> coverUrl,
      Value<DateTime?> detailsUpdatedAt,
      Value<DateTime?> imagesStoredAt,
      Value<String?> sourceUrl,
      Value<String?> coverPicture,
      Value<DateTime?> storyStartedAt,
      Value<DateTime?> latestChapterAt,
      Value<String?> coverSha256,
      Value<String?> readingPlace,
      Value<String?> downloadState,
      Value<bool> readAsIs,
      Value<int> rowid,
    });
typedef $$BooksTableUpdateCompanionBuilder =
    BooksCompanion Function({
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
      Value<int?> projectId,
      Value<String?> inputStyle,
      Value<String?> synopsis,
      Value<String?> tags,
      Value<String?> translatedSynopsis,
      Value<String?> translatedTags,
      Value<int?> totalChapters,
      Value<String?> storyStatus,
      Value<String?> coverUrl,
      Value<DateTime?> detailsUpdatedAt,
      Value<DateTime?> imagesStoredAt,
      Value<String?> sourceUrl,
      Value<String?> coverPicture,
      Value<DateTime?> storyStartedAt,
      Value<DateTime?> latestChapterAt,
      Value<String?> coverSha256,
      Value<String?> readingPlace,
      Value<String?> downloadState,
      Value<bool> readAsIs,
      Value<int> rowid,
    });

final class $$BooksTableReferences
    extends BaseReferences<_$AppDatabase, $BooksTable, Book> {
  $$BooksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ChaptersTable, List<Chapter>> _chaptersRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.chapters,
    aliasName: 'books__id__chapters__book_id',
  );

  $$ChaptersTableProcessedTableManager get chaptersRefs {
    final manager = $$ChaptersTableTableManager(
      $_db,
      $_db.chapters,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_chaptersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BatchesTable, List<TranslationBatch>>
  _batchesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.batches,
    aliasName: 'books__id__batches__book_id',
  );

  $$BatchesTableProcessedTableManager get batchesRefs {
    final manager = $$BatchesTableTableManager(
      $_db,
      $_db.batches,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_batchesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AiSessionsTable, List<AiSessionRow>>
  _aiSessionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.aiSessions,
    aliasName: 'books__id__ai_sessions__book_id',
  );

  $$AiSessionsTableProcessedTableManager get aiSessionsRefs {
    final manager = $$AiSessionsTableTableManager(
      $_db,
      $_db.aiSessions,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_aiSessionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BookImagesTable, List<BookImage>>
  _bookImagesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.bookImages,
    aliasName: 'books__id__book_images__book_id',
  );

  $$BookImagesTableProcessedTableManager get bookImagesRefs {
    final manager = $$BookImagesTableTableManager(
      $_db,
      $_db.bookImages,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookImagesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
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
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get epubPath => $composableBuilder(
    column: $table.epubPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get yamlPath => $composableBuilder(
    column: $table.yamlPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedTitle => $composableBuilder(
    column: $table.translatedTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedAuthor => $composableBuilder(
    column: $table.translatedAuthor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inputStyle => $composableBuilder(
    column: $table.inputStyle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get synopsis => $composableBuilder(
    column: $table.synopsis,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedSynopsis => $composableBuilder(
    column: $table.translatedSynopsis,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedTags => $composableBuilder(
    column: $table.translatedTags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalChapters => $composableBuilder(
    column: $table.totalChapters,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get storyStatus => $composableBuilder(
    column: $table.storyStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get detailsUpdatedAt => $composableBuilder(
    column: $table.detailsUpdatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get imagesStoredAt => $composableBuilder(
    column: $table.imagesStoredAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverPicture => $composableBuilder(
    column: $table.coverPicture,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get storyStartedAt => $composableBuilder(
    column: $table.storyStartedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverSha256 => $composableBuilder(
    column: $table.coverSha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get readingPlace => $composableBuilder(
    column: $table.readingPlace,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get readAsIs => $composableBuilder(
    column: $table.readAsIs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> chaptersRefs(
    Expression<bool> Function($$ChaptersTableFilterComposer f) f,
  ) {
    final $$ChaptersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chapters,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChaptersTableFilterComposer(
            $db: $db,
            $table: $db.chapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> batchesRefs(
    Expression<bool> Function($$BatchesTableFilterComposer f) f,
  ) {
    final $$BatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.batches,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BatchesTableFilterComposer(
            $db: $db,
            $table: $db.batches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> aiSessionsRefs(
    Expression<bool> Function($$AiSessionsTableFilterComposer f) f,
  ) {
    final $$AiSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.aiSessions,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiSessionsTableFilterComposer(
            $db: $db,
            $table: $db.aiSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> bookImagesRefs(
    Expression<bool> Function($$BookImagesTableFilterComposer f) f,
  ) {
    final $$BookImagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookImages,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BookImagesTableFilterComposer(
            $db: $db,
            $table: $db.bookImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get epubPath => $composableBuilder(
    column: $table.epubPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get yamlPath => $composableBuilder(
    column: $table.yamlPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedTitle => $composableBuilder(
    column: $table.translatedTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedAuthor => $composableBuilder(
    column: $table.translatedAuthor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inputStyle => $composableBuilder(
    column: $table.inputStyle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get synopsis => $composableBuilder(
    column: $table.synopsis,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedSynopsis => $composableBuilder(
    column: $table.translatedSynopsis,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedTags => $composableBuilder(
    column: $table.translatedTags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalChapters => $composableBuilder(
    column: $table.totalChapters,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get storyStatus => $composableBuilder(
    column: $table.storyStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverUrl => $composableBuilder(
    column: $table.coverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get detailsUpdatedAt => $composableBuilder(
    column: $table.detailsUpdatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get imagesStoredAt => $composableBuilder(
    column: $table.imagesStoredAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverPicture => $composableBuilder(
    column: $table.coverPicture,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get storyStartedAt => $composableBuilder(
    column: $table.storyStartedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverSha256 => $composableBuilder(
    column: $table.coverSha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get readingPlace => $composableBuilder(
    column: $table.readingPlace,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get readAsIs => $composableBuilder(
    column: $table.readAsIs,
    builder: (column) => ColumnOrderings(column),
  );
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
    column: $table.translatedTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get translatedAuthor => $composableBuilder(
    column: $table.translatedAuthor,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastAccessedAt => $composableBuilder(
    column: $table.lastAccessedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get projectId =>
      $composableBuilder(column: $table.projectId, builder: (column) => column);

  GeneratedColumn<String> get inputStyle => $composableBuilder(
    column: $table.inputStyle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get synopsis =>
      $composableBuilder(column: $table.synopsis, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get translatedSynopsis => $composableBuilder(
    column: $table.translatedSynopsis,
    builder: (column) => column,
  );

  GeneratedColumn<String> get translatedTags => $composableBuilder(
    column: $table.translatedTags,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalChapters => $composableBuilder(
    column: $table.totalChapters,
    builder: (column) => column,
  );

  GeneratedColumn<String> get storyStatus => $composableBuilder(
    column: $table.storyStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get coverUrl =>
      $composableBuilder(column: $table.coverUrl, builder: (column) => column);

  GeneratedColumn<DateTime> get detailsUpdatedAt => $composableBuilder(
    column: $table.detailsUpdatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get imagesStoredAt => $composableBuilder(
    column: $table.imagesStoredAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => column);

  GeneratedColumn<String> get coverPicture => $composableBuilder(
    column: $table.coverPicture,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get storyStartedAt => $composableBuilder(
    column: $table.storyStartedAt,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get latestChapterAt => $composableBuilder(
    column: $table.latestChapterAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get coverSha256 => $composableBuilder(
    column: $table.coverSha256,
    builder: (column) => column,
  );

  GeneratedColumn<String> get readingPlace => $composableBuilder(
    column: $table.readingPlace,
    builder: (column) => column,
  );

  GeneratedColumn<String> get downloadState => $composableBuilder(
    column: $table.downloadState,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get readAsIs =>
      $composableBuilder(column: $table.readAsIs, builder: (column) => column);

  Expression<T> chaptersRefs<T extends Object>(
    Expression<T> Function($$ChaptersTableAnnotationComposer a) f,
  ) {
    final $$ChaptersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chapters,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChaptersTableAnnotationComposer(
            $db: $db,
            $table: $db.chapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> batchesRefs<T extends Object>(
    Expression<T> Function($$BatchesTableAnnotationComposer a) f,
  ) {
    final $$BatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.batches,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.batches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> aiSessionsRefs<T extends Object>(
    Expression<T> Function($$AiSessionsTableAnnotationComposer a) f,
  ) {
    final $$AiSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.aiSessions,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AiSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.aiSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> bookImagesRefs<T extends Object>(
    Expression<T> Function($$BookImagesTableAnnotationComposer a) f,
  ) {
    final $$BookImagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookImages,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BookImagesTableAnnotationComposer(
            $db: $db,
            $table: $db.bookImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$BooksTableTableManager
    extends
        RootTableManager<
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
          PrefetchHooks Function({
            bool chaptersRefs,
            bool batchesRefs,
            bool aiSessionsRefs,
            bool bookImagesRefs,
          })
        > {
  $$BooksTableTableManager(_$AppDatabase db, $BooksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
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
                Value<int?> projectId = const Value.absent(),
                Value<String?> inputStyle = const Value.absent(),
                Value<String?> synopsis = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                Value<String?> translatedSynopsis = const Value.absent(),
                Value<String?> translatedTags = const Value.absent(),
                Value<int?> totalChapters = const Value.absent(),
                Value<String?> storyStatus = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<DateTime?> detailsUpdatedAt = const Value.absent(),
                Value<DateTime?> imagesStoredAt = const Value.absent(),
                Value<String?> sourceUrl = const Value.absent(),
                Value<String?> coverPicture = const Value.absent(),
                Value<DateTime?> storyStartedAt = const Value.absent(),
                Value<DateTime?> latestChapterAt = const Value.absent(),
                Value<String?> coverSha256 = const Value.absent(),
                Value<String?> readingPlace = const Value.absent(),
                Value<String?> downloadState = const Value.absent(),
                Value<bool> readAsIs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BooksCompanion(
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
                projectId: projectId,
                inputStyle: inputStyle,
                synopsis: synopsis,
                tags: tags,
                translatedSynopsis: translatedSynopsis,
                translatedTags: translatedTags,
                totalChapters: totalChapters,
                storyStatus: storyStatus,
                coverUrl: coverUrl,
                detailsUpdatedAt: detailsUpdatedAt,
                imagesStoredAt: imagesStoredAt,
                sourceUrl: sourceUrl,
                coverPicture: coverPicture,
                storyStartedAt: storyStartedAt,
                latestChapterAt: latestChapterAt,
                coverSha256: coverSha256,
                readingPlace: readingPlace,
                downloadState: downloadState,
                readAsIs: readAsIs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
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
                Value<int?> projectId = const Value.absent(),
                Value<String?> inputStyle = const Value.absent(),
                Value<String?> synopsis = const Value.absent(),
                Value<String?> tags = const Value.absent(),
                Value<String?> translatedSynopsis = const Value.absent(),
                Value<String?> translatedTags = const Value.absent(),
                Value<int?> totalChapters = const Value.absent(),
                Value<String?> storyStatus = const Value.absent(),
                Value<String?> coverUrl = const Value.absent(),
                Value<DateTime?> detailsUpdatedAt = const Value.absent(),
                Value<DateTime?> imagesStoredAt = const Value.absent(),
                Value<String?> sourceUrl = const Value.absent(),
                Value<String?> coverPicture = const Value.absent(),
                Value<DateTime?> storyStartedAt = const Value.absent(),
                Value<DateTime?> latestChapterAt = const Value.absent(),
                Value<String?> coverSha256 = const Value.absent(),
                Value<String?> readingPlace = const Value.absent(),
                Value<String?> downloadState = const Value.absent(),
                Value<bool> readAsIs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BooksCompanion.insert(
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
                projectId: projectId,
                inputStyle: inputStyle,
                synopsis: synopsis,
                tags: tags,
                translatedSynopsis: translatedSynopsis,
                translatedTags: translatedTags,
                totalChapters: totalChapters,
                storyStatus: storyStatus,
                coverUrl: coverUrl,
                detailsUpdatedAt: detailsUpdatedAt,
                imagesStoredAt: imagesStoredAt,
                sourceUrl: sourceUrl,
                coverPicture: coverPicture,
                storyStartedAt: storyStartedAt,
                latestChapterAt: latestChapterAt,
                coverSha256: coverSha256,
                readingPlace: readingPlace,
                downloadState: downloadState,
                readAsIs: readAsIs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BooksTable, Book>(table),
                  $$BooksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                chaptersRefs = false,
                batchesRefs = false,
                aiSessionsRefs = false,
                bookImagesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (chaptersRefs) db.chapters,
                    if (batchesRefs) db.batches,
                    if (aiSessionsRefs) db.aiSessions,
                    if (bookImagesRefs) db.bookImages,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (chaptersRefs)
                        await $_getPrefetchedDataByColumns<
                          Book,
                          $BooksTable,
                          Chapter,
                          $ChaptersTable
                        >(
                          currentTable: table,
                          referencedTable: $$BooksTableReferences
                              ._chaptersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BooksTableReferences(
                                db,
                                table,
                                p0,
                              ).chaptersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'book_id',
                          typedResults: items,
                        ),
                      if (batchesRefs)
                        await $_getPrefetchedDataByColumns<
                          Book,
                          $BooksTable,
                          TranslationBatch,
                          $BatchesTable
                        >(
                          currentTable: table,
                          referencedTable: $$BooksTableReferences
                              ._batchesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BooksTableReferences(db, table, p0).batchesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'book_id',
                          typedResults: items,
                        ),
                      if (aiSessionsRefs)
                        await $_getPrefetchedDataByColumns<
                          Book,
                          $BooksTable,
                          AiSessionRow,
                          $AiSessionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$BooksTableReferences
                              ._aiSessionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BooksTableReferences(
                                db,
                                table,
                                p0,
                              ).aiSessionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'book_id',
                          typedResults: items,
                        ),
                      if (bookImagesRefs)
                        await $_getPrefetchedDataByColumns<
                          Book,
                          $BooksTable,
                          BookImage,
                          $BookImagesTable
                        >(
                          currentTable: table,
                          referencedTable: $$BooksTableReferences
                              ._bookImagesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BooksTableReferences(
                                db,
                                table,
                                p0,
                              ).bookImagesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'book_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$BooksTableProcessedTableManager =
    ProcessedTableManager<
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
      PrefetchHooks Function({
        bool chaptersRefs,
        bool batchesRefs,
        bool aiSessionsRefs,
        bool bookImagesRefs,
      })
    >;
typedef $$ChaptersTableCreateCompanionBuilder =
    ChaptersCompanion Function({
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
      Value<String?> sourceUrl,
      Value<String?> translatedHtml,
      Value<String?> uid,
    });
typedef $$ChaptersTableUpdateCompanionBuilder =
    ChaptersCompanion Function({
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
      Value<String?> sourceUrl,
      Value<String?> translatedHtml,
      Value<String?> uid,
    });

final class $$ChaptersTableReferences
    extends BaseReferences<_$AppDatabase, $ChaptersTable, Chapter> {
  $$ChaptersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) =>
      db.books.createAlias('chapters__book_id__books__id');

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager(
      $_db,
      $_db.books,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $ChapterBatchJunctionTable,
    List<ChapterBatchJunctionData>
  >
  _chapterBatchJunctionRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.chapterBatchJunction,
        aliasName: 'chapters__id__chapter_batch_junction__chapter_id',
      );

  $$ChapterBatchJunctionTableProcessedTableManager
  get chapterBatchJunctionRefs {
    final manager = $$ChapterBatchJunctionTableTableManager(
      $_db,
      $_db.chapterBatchJunction,
    ).filter((f) => f.chapterId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _chapterBatchJunctionRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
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
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chapterIndex => $composableBuilder(
    column: $table.chapterIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedTitle => $composableBuilder(
    column: $table.translatedTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get htmlPrefix => $composableBuilder(
    column: $table.htmlPrefix,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get htmlSuffix => $composableBuilder(
    column: $table.htmlSuffix,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceHref => $composableBuilder(
    column: $table.sourceHref,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalFilename => $composableBuilder(
    column: $table.originalFilename,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imageRefs => $composableBuilder(
    column: $table.imageRefs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedHtml => $composableBuilder(
    column: $table.translatedHtml,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> chapterBatchJunctionRefs(
    Expression<bool> Function($$ChapterBatchJunctionTableFilterComposer f) f,
  ) {
    final $$ChapterBatchJunctionTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chapterBatchJunction,
      getReferencedColumn: (t) => t.chapterId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChapterBatchJunctionTableFilterComposer(
            $db: $db,
            $table: $db.chapterBatchJunction,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chapterIndex => $composableBuilder(
    column: $table.chapterIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedTitle => $composableBuilder(
    column: $table.translatedTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get htmlPrefix => $composableBuilder(
    column: $table.htmlPrefix,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get htmlSuffix => $composableBuilder(
    column: $table.htmlSuffix,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceHref => $composableBuilder(
    column: $table.sourceHref,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalFilename => $composableBuilder(
    column: $table.originalFilename,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imageRefs => $composableBuilder(
    column: $table.imageRefs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceUrl => $composableBuilder(
    column: $table.sourceUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedHtml => $composableBuilder(
    column: $table.translatedHtml,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.chapterIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get translatedTitle => $composableBuilder(
    column: $table.translatedTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get htmlPrefix => $composableBuilder(
    column: $table.htmlPrefix,
    builder: (column) => column,
  );

  GeneratedColumn<String> get htmlSuffix => $composableBuilder(
    column: $table.htmlSuffix,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceHref => $composableBuilder(
    column: $table.sourceHref,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originalFilename => $composableBuilder(
    column: $table.originalFilename,
    builder: (column) => column,
  );

  GeneratedColumn<String> get imageRefs =>
      $composableBuilder(column: $table.imageRefs, builder: (column) => column);

  GeneratedColumn<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => column);

  GeneratedColumn<String> get translatedHtml => $composableBuilder(
    column: $table.translatedHtml,
    builder: (column) => column,
  );

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> chapterBatchJunctionRefs<T extends Object>(
    Expression<T> Function($$ChapterBatchJunctionTableAnnotationComposer a) f,
  ) {
    final $$ChapterBatchJunctionTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.chapterBatchJunction,
          getReferencedColumn: (t) => t.chapterId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ChapterBatchJunctionTableAnnotationComposer(
                $db: $db,
                $table: $db.chapterBatchJunction,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$ChaptersTableTableManager
    extends
        RootTableManager<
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
          PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})
        > {
  $$ChaptersTableTableManager(_$AppDatabase db, $ChaptersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChaptersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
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
                Value<String?> sourceUrl = const Value.absent(),
                Value<String?> translatedHtml = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChaptersCompanion(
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
                sourceUrl: sourceUrl,
                translatedHtml: translatedHtml,
                uid: uid,
              ),
          createCompanionCallback:
              ({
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
                Value<String?> sourceUrl = const Value.absent(),
                Value<String?> translatedHtml = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChaptersCompanion.insert(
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
                sourceUrl: sourceUrl,
                translatedHtml: translatedHtml,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ChaptersTable, Chapter>(table),
                  $$ChaptersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({bookId = false, chapterBatchJunctionRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (chapterBatchJunctionRefs) db.chapterBatchJunction,
                  ],
                  addJoins:
                      <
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
                          dynamic
                        >
                      >(state) {
                        if (bookId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.bookId,
                                    referencedTable: $$ChaptersTableReferences
                                        ._bookIdTable(db),
                                    referencedColumn: $$ChaptersTableReferences
                                        ._bookIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (chapterBatchJunctionRefs)
                        await $_getPrefetchedDataByColumns<
                          Chapter,
                          $ChaptersTable,
                          ChapterBatchJunctionData,
                          $ChapterBatchJunctionTable
                        >(
                          currentTable: table,
                          referencedTable: $$ChaptersTableReferences
                              ._chapterBatchJunctionRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ChaptersTableReferences(
                                db,
                                table,
                                p0,
                              ).chapterBatchJunctionRefs,
                          currentColumn: 'id',
                          referencedColumn: 'chapter_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ChaptersTableProcessedTableManager =
    ProcessedTableManager<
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
      PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})
    >;
typedef $$BatchesTableCreateCompanionBuilder =
    BatchesCompanion Function({
      Value<int> id,
      required String bookId,
      required int batchIndex,
      required String batchType,
      required String originalText,
      required String translatedText,
      Value<bool> isTranslated,
      Value<DateTime?> translatedAt,
      Value<bool> isExported,
      Value<String> summary,
      Value<String> chapterTitles,
      Value<String> sourceMarkdown,
      Value<String> translatedMarkdown,
      Value<String> reviewStatus,
      Value<String> issues,
      Value<int> revision,
      Value<String?> uid,
    });
typedef $$BatchesTableUpdateCompanionBuilder =
    BatchesCompanion Function({
      Value<int> id,
      Value<String> bookId,
      Value<int> batchIndex,
      Value<String> batchType,
      Value<String> originalText,
      Value<String> translatedText,
      Value<bool> isTranslated,
      Value<DateTime?> translatedAt,
      Value<bool> isExported,
      Value<String> summary,
      Value<String> chapterTitles,
      Value<String> sourceMarkdown,
      Value<String> translatedMarkdown,
      Value<String> reviewStatus,
      Value<String> issues,
      Value<int> revision,
      Value<String?> uid,
    });

final class $$BatchesTableReferences
    extends BaseReferences<_$AppDatabase, $BatchesTable, TranslationBatch> {
  $$BatchesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) =>
      db.books.createAlias('batches__book_id__books__id');

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager(
      $_db,
      $_db.books,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<
    $ChapterBatchJunctionTable,
    List<ChapterBatchJunctionData>
  >
  _chapterBatchJunctionRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.chapterBatchJunction,
        aliasName: 'batches__id__chapter_batch_junction__batch_id',
      );

  $$ChapterBatchJunctionTableProcessedTableManager
  get chapterBatchJunctionRefs {
    final manager = $$ChapterBatchJunctionTableTableManager(
      $_db,
      $_db.chapterBatchJunction,
    ).filter((f) => f.batchId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _chapterBatchJunctionRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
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
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get batchIndex => $composableBuilder(
    column: $table.batchIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get batchType => $composableBuilder(
    column: $table.batchType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalText => $composableBuilder(
    column: $table.originalText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedText => $composableBuilder(
    column: $table.translatedText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isTranslated => $composableBuilder(
    column: $table.isTranslated,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get translatedAt => $composableBuilder(
    column: $table.translatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isExported => $composableBuilder(
    column: $table.isExported,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterTitles => $composableBuilder(
    column: $table.chapterTitles,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceMarkdown => $composableBuilder(
    column: $table.sourceMarkdown,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translatedMarkdown => $composableBuilder(
    column: $table.translatedMarkdown,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reviewStatus => $composableBuilder(
    column: $table.reviewStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get issues => $composableBuilder(
    column: $table.issues,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> chapterBatchJunctionRefs(
    Expression<bool> Function($$ChapterBatchJunctionTableFilterComposer f) f,
  ) {
    final $$ChapterBatchJunctionTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.chapterBatchJunction,
      getReferencedColumn: (t) => t.batchId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChapterBatchJunctionTableFilterComposer(
            $db: $db,
            $table: $db.chapterBatchJunction,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get batchIndex => $composableBuilder(
    column: $table.batchIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get batchType => $composableBuilder(
    column: $table.batchType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalText => $composableBuilder(
    column: $table.originalText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedText => $composableBuilder(
    column: $table.translatedText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isTranslated => $composableBuilder(
    column: $table.isTranslated,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get translatedAt => $composableBuilder(
    column: $table.translatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isExported => $composableBuilder(
    column: $table.isExported,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterTitles => $composableBuilder(
    column: $table.chapterTitles,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceMarkdown => $composableBuilder(
    column: $table.sourceMarkdown,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translatedMarkdown => $composableBuilder(
    column: $table.translatedMarkdown,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reviewStatus => $composableBuilder(
    column: $table.reviewStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get issues => $composableBuilder(
    column: $table.issues,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.batchIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get batchType =>
      $composableBuilder(column: $table.batchType, builder: (column) => column);

  GeneratedColumn<String> get originalText => $composableBuilder(
    column: $table.originalText,
    builder: (column) => column,
  );

  GeneratedColumn<String> get translatedText => $composableBuilder(
    column: $table.translatedText,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isTranslated => $composableBuilder(
    column: $table.isTranslated,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get translatedAt => $composableBuilder(
    column: $table.translatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isExported => $composableBuilder(
    column: $table.isExported,
    builder: (column) => column,
  );

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get chapterTitles => $composableBuilder(
    column: $table.chapterTitles,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceMarkdown => $composableBuilder(
    column: $table.sourceMarkdown,
    builder: (column) => column,
  );

  GeneratedColumn<String> get translatedMarkdown => $composableBuilder(
    column: $table.translatedMarkdown,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reviewStatus => $composableBuilder(
    column: $table.reviewStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get issues =>
      $composableBuilder(column: $table.issues, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> chapterBatchJunctionRefs<T extends Object>(
    Expression<T> Function($$ChapterBatchJunctionTableAnnotationComposer a) f,
  ) {
    final $$ChapterBatchJunctionTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.chapterBatchJunction,
          getReferencedColumn: (t) => t.batchId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ChapterBatchJunctionTableAnnotationComposer(
                $db: $db,
                $table: $db.chapterBatchJunction,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$BatchesTableTableManager
    extends
        RootTableManager<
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
          PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})
        > {
  $$BatchesTableTableManager(_$AppDatabase db, $BatchesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BatchesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BatchesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BatchesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<int> batchIndex = const Value.absent(),
                Value<String> batchType = const Value.absent(),
                Value<String> originalText = const Value.absent(),
                Value<String> translatedText = const Value.absent(),
                Value<bool> isTranslated = const Value.absent(),
                Value<DateTime?> translatedAt = const Value.absent(),
                Value<bool> isExported = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<String> chapterTitles = const Value.absent(),
                Value<String> sourceMarkdown = const Value.absent(),
                Value<String> translatedMarkdown = const Value.absent(),
                Value<String> reviewStatus = const Value.absent(),
                Value<String> issues = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => BatchesCompanion(
                id: id,
                bookId: bookId,
                batchIndex: batchIndex,
                batchType: batchType,
                originalText: originalText,
                translatedText: translatedText,
                isTranslated: isTranslated,
                translatedAt: translatedAt,
                isExported: isExported,
                summary: summary,
                chapterTitles: chapterTitles,
                sourceMarkdown: sourceMarkdown,
                translatedMarkdown: translatedMarkdown,
                reviewStatus: reviewStatus,
                issues: issues,
                revision: revision,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bookId,
                required int batchIndex,
                required String batchType,
                required String originalText,
                required String translatedText,
                Value<bool> isTranslated = const Value.absent(),
                Value<DateTime?> translatedAt = const Value.absent(),
                Value<bool> isExported = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<String> chapterTitles = const Value.absent(),
                Value<String> sourceMarkdown = const Value.absent(),
                Value<String> translatedMarkdown = const Value.absent(),
                Value<String> reviewStatus = const Value.absent(),
                Value<String> issues = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => BatchesCompanion.insert(
                id: id,
                bookId: bookId,
                batchIndex: batchIndex,
                batchType: batchType,
                originalText: originalText,
                translatedText: translatedText,
                isTranslated: isTranslated,
                translatedAt: translatedAt,
                isExported: isExported,
                summary: summary,
                chapterTitles: chapterTitles,
                sourceMarkdown: sourceMarkdown,
                translatedMarkdown: translatedMarkdown,
                reviewStatus: reviewStatus,
                issues: issues,
                revision: revision,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BatchesTable, TranslationBatch>(table),
                  $$BatchesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({bookId = false, chapterBatchJunctionRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (chapterBatchJunctionRefs) db.chapterBatchJunction,
                  ],
                  addJoins:
                      <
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
                          dynamic
                        >
                      >(state) {
                        if (bookId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.bookId,
                                    referencedTable: $$BatchesTableReferences
                                        ._bookIdTable(db),
                                    referencedColumn: $$BatchesTableReferences
                                        ._bookIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (chapterBatchJunctionRefs)
                        await $_getPrefetchedDataByColumns<
                          TranslationBatch,
                          $BatchesTable,
                          ChapterBatchJunctionData,
                          $ChapterBatchJunctionTable
                        >(
                          currentTable: table,
                          referencedTable: $$BatchesTableReferences
                              ._chapterBatchJunctionRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BatchesTableReferences(
                                db,
                                table,
                                p0,
                              ).chapterBatchJunctionRefs,
                          currentColumn: 'id',
                          referencedColumn: 'batch_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$BatchesTableProcessedTableManager =
    ProcessedTableManager<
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
      PrefetchHooks Function({bool bookId, bool chapterBatchJunctionRefs})
    >;
typedef $$ChapterBatchJunctionTableCreateCompanionBuilder =
    ChapterBatchJunctionCompanion Function({
      Value<int> id,
      required int chapterId,
      required int batchId,
      required int sequenceOrder,
      Value<int?> partNumber,
      Value<String?> uid,
    });
typedef $$ChapterBatchJunctionTableUpdateCompanionBuilder =
    ChapterBatchJunctionCompanion Function({
      Value<int> id,
      Value<int> chapterId,
      Value<int> batchId,
      Value<int> sequenceOrder,
      Value<int?> partNumber,
      Value<String?> uid,
    });

final class $$ChapterBatchJunctionTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ChapterBatchJunctionTable,
          ChapterBatchJunctionData
        > {
  $$ChapterBatchJunctionTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ChaptersTable _chapterIdTable(_$AppDatabase db) => db.chapters
      .createAlias('chapter_batch_junction__chapter_id__chapters__id');

  $$ChaptersTableProcessedTableManager get chapterId {
    final $_column = $_itemColumn<int>('chapter_id')!;

    final manager = $$ChaptersTableTableManager(
      $_db,
      $_db.chapters,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_chapterIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $BatchesTable _batchIdTable(_$AppDatabase db) =>
      db.batches.createAlias('chapter_batch_junction__batch_id__batches__id');

  $$BatchesTableProcessedTableManager get batchId {
    final $_column = $_itemColumn<int>('batch_id')!;

    final manager = $$BatchesTableTableManager(
      $_db,
      $_db.batches,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_batchIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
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
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sequenceOrder => $composableBuilder(
    column: $table.sequenceOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get partNumber => $composableBuilder(
    column: $table.partNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$ChaptersTableFilterComposer get chapterId {
    final $$ChaptersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.chapterId,
      referencedTable: $db.chapters,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChaptersTableFilterComposer(
            $db: $db,
            $table: $db.chapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$BatchesTableFilterComposer get batchId {
    final $$BatchesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.batchId,
      referencedTable: $db.batches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BatchesTableFilterComposer(
            $db: $db,
            $table: $db.batches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sequenceOrder => $composableBuilder(
    column: $table.sequenceOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get partNumber => $composableBuilder(
    column: $table.partNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$ChaptersTableOrderingComposer get chapterId {
    final $$ChaptersTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.chapterId,
      referencedTable: $db.chapters,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChaptersTableOrderingComposer(
            $db: $db,
            $table: $db.chapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$BatchesTableOrderingComposer get batchId {
    final $$BatchesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.batchId,
      referencedTable: $db.batches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BatchesTableOrderingComposer(
            $db: $db,
            $table: $db.batches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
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
    column: $table.sequenceOrder,
    builder: (column) => column,
  );

  GeneratedColumn<int> get partNumber => $composableBuilder(
    column: $table.partNumber,
    builder: (column) => column,
  );

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$ChaptersTableAnnotationComposer get chapterId {
    final $$ChaptersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.chapterId,
      referencedTable: $db.chapters,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ChaptersTableAnnotationComposer(
            $db: $db,
            $table: $db.chapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$BatchesTableAnnotationComposer get batchId {
    final $$BatchesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.batchId,
      referencedTable: $db.batches,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BatchesTableAnnotationComposer(
            $db: $db,
            $table: $db.batches,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ChapterBatchJunctionTableTableManager
    extends
        RootTableManager<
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
          PrefetchHooks Function({bool chapterId, bool batchId})
        > {
  $$ChapterBatchJunctionTableTableManager(
    _$AppDatabase db,
    $ChapterBatchJunctionTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChapterBatchJunctionTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChapterBatchJunctionTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ChapterBatchJunctionTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> chapterId = const Value.absent(),
                Value<int> batchId = const Value.absent(),
                Value<int> sequenceOrder = const Value.absent(),
                Value<int?> partNumber = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChapterBatchJunctionCompanion(
                id: id,
                chapterId: chapterId,
                batchId: batchId,
                sequenceOrder: sequenceOrder,
                partNumber: partNumber,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int chapterId,
                required int batchId,
                required int sequenceOrder,
                Value<int?> partNumber = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChapterBatchJunctionCompanion.insert(
                id: id,
                chapterId: chapterId,
                batchId: batchId,
                sequenceOrder: sequenceOrder,
                partNumber: partNumber,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ChapterBatchJunctionTable,
                    ChapterBatchJunctionData
                  >(table),
                  $$ChapterBatchJunctionTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({chapterId = false, batchId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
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
                      dynamic
                    >
                  >(state) {
                    if (chapterId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.chapterId,
                                referencedTable:
                                    $$ChapterBatchJunctionTableReferences
                                        ._chapterIdTable(db),
                                referencedColumn:
                                    $$ChapterBatchJunctionTableReferences
                                        ._chapterIdTable(db)
                                        .id,
                              )
                              as T;
                    }
                    if (batchId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.batchId,
                                referencedTable:
                                    $$ChapterBatchJunctionTableReferences
                                        ._batchIdTable(db),
                                referencedColumn:
                                    $$ChapterBatchJunctionTableReferences
                                        ._batchIdTable(db)
                                        .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ChapterBatchJunctionTableProcessedTableManager =
    ProcessedTableManager<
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
      PrefetchHooks Function({bool chapterId, bool batchId})
    >;
typedef $$AiSessionsTableCreateCompanionBuilder =
    AiSessionsCompanion Function({
      Value<int> id,
      required String bookId,
      required String kind,
      Value<String> messages,
      Value<String> state,
      Value<bool> active,
      required DateTime updatedAt,
    });
typedef $$AiSessionsTableUpdateCompanionBuilder =
    AiSessionsCompanion Function({
      Value<int> id,
      Value<String> bookId,
      Value<String> kind,
      Value<String> messages,
      Value<String> state,
      Value<bool> active,
      Value<DateTime> updatedAt,
    });

final class $$AiSessionsTableReferences
    extends BaseReferences<_$AppDatabase, $AiSessionsTable, AiSessionRow> {
  $$AiSessionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) =>
      db.books.createAlias('ai_sessions__book_id__books__id');

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager(
      $_db,
      $_db.books,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AiSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messages => $composableBuilder(
    column: $table.messages,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messages => $composableBuilder(
    column: $table.messages,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiSessionsTable> {
  $$AiSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get messages =>
      $composableBuilder(column: $table.messages, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<bool> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AiSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiSessionsTable,
          AiSessionRow,
          $$AiSessionsTableFilterComposer,
          $$AiSessionsTableOrderingComposer,
          $$AiSessionsTableAnnotationComposer,
          $$AiSessionsTableCreateCompanionBuilder,
          $$AiSessionsTableUpdateCompanionBuilder,
          (AiSessionRow, $$AiSessionsTableReferences),
          AiSessionRow,
          PrefetchHooks Function({bool bookId})
        > {
  $$AiSessionsTableTableManager(_$AppDatabase db, $AiSessionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> messages = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<bool> active = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => AiSessionsCompanion(
                id: id,
                bookId: bookId,
                kind: kind,
                messages: messages,
                state: state,
                active: active,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bookId,
                required String kind,
                Value<String> messages = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<bool> active = const Value.absent(),
                required DateTime updatedAt,
              }) => AiSessionsCompanion.insert(
                id: id,
                bookId: bookId,
                kind: kind,
                messages: messages,
                state: state,
                active: active,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiSessionsTable, AiSessionRow>(table),
                  $$AiSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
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
                      dynamic
                    >
                  >(state) {
                    if (bookId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.bookId,
                                referencedTable: $$AiSessionsTableReferences
                                    ._bookIdTable(db),
                                referencedColumn: $$AiSessionsTableReferences
                                    ._bookIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AiSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiSessionsTable,
      AiSessionRow,
      $$AiSessionsTableFilterComposer,
      $$AiSessionsTableOrderingComposer,
      $$AiSessionsTableAnnotationComposer,
      $$AiSessionsTableCreateCompanionBuilder,
      $$AiSessionsTableUpdateCompanionBuilder,
      (AiSessionRow, $$AiSessionsTableReferences),
      AiSessionRow,
      PrefetchHooks Function({bool bookId})
    >;
typedef $$ProjectsTableCreateCompanionBuilder =
    ProjectsCompanion Function({
      Value<int> id,
      required String name,
      required DateTime createdAt,
      Value<String?> uid,
    });
typedef $$ProjectsTableUpdateCompanionBuilder =
    ProjectsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<DateTime> createdAt,
      Value<String?> uid,
    });

class $$ProjectsTableFilterComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ProjectsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProjectsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$ProjectsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProjectsTable,
          Project,
          $$ProjectsTableFilterComposer,
          $$ProjectsTableOrderingComposer,
          $$ProjectsTableAnnotationComposer,
          $$ProjectsTableCreateCompanionBuilder,
          $$ProjectsTableUpdateCompanionBuilder,
          (Project, BaseReferences<_$AppDatabase, $ProjectsTable, Project>),
          Project,
          PrefetchHooks Function()
        > {
  $$ProjectsTableTableManager(_$AppDatabase db, $ProjectsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProjectsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProjectsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProjectsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ProjectsCompanion(
                id: id,
                name: name,
                createdAt: createdAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required DateTime createdAt,
                Value<String?> uid = const Value.absent(),
              }) => ProjectsCompanion.insert(
                id: id,
                name: name,
                createdAt: createdAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProjectsTable, Project>(table),
                  BaseReferences<_$AppDatabase, $ProjectsTable, Project>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProjectsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProjectsTable,
      Project,
      $$ProjectsTableFilterComposer,
      $$ProjectsTableOrderingComposer,
      $$ProjectsTableAnnotationComposer,
      $$ProjectsTableCreateCompanionBuilder,
      $$ProjectsTableUpdateCompanionBuilder,
      (Project, BaseReferences<_$AppDatabase, $ProjectsTable, Project>),
      Project,
      PrefetchHooks Function()
    >;
typedef $$BookImagesTableCreateCompanionBuilder =
    BookImagesCompanion Function({
      Value<int> id,
      required String bookId,
      required String path,
      required String sha256,
      required String mediaType,
      required int byteSize,
      Value<String?> uid,
    });
typedef $$BookImagesTableUpdateCompanionBuilder =
    BookImagesCompanion Function({
      Value<int> id,
      Value<String> bookId,
      Value<String> path,
      Value<String> sha256,
      Value<String> mediaType,
      Value<int> byteSize,
      Value<String?> uid,
    });

final class $$BookImagesTableReferences
    extends BaseReferences<_$AppDatabase, $BookImagesTable, BookImage> {
  $$BookImagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $BooksTable _bookIdTable(_$AppDatabase db) =>
      db.books.createAlias('book_images__book_id__books__id');

  $$BooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<String>('book_id')!;

    final manager = $$BooksTableTableManager(
      $_db,
      $_db.books,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BookImagesTableFilterComposer
    extends Composer<_$AppDatabase, $BookImagesTable> {
  $$BookImagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$BooksTableFilterComposer get bookId {
    final $$BooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableFilterComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookImagesTableOrderingComposer
    extends Composer<_$AppDatabase, $BookImagesTable> {
  $$BookImagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaType => $composableBuilder(
    column: $table.mediaType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get byteSize => $composableBuilder(
    column: $table.byteSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$BooksTableOrderingComposer get bookId {
    final $$BooksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableOrderingComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookImagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookImagesTable> {
  $$BookImagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get sha256 =>
      $composableBuilder(column: $table.sha256, builder: (column) => column);

  GeneratedColumn<String> get mediaType =>
      $composableBuilder(column: $table.mediaType, builder: (column) => column);

  GeneratedColumn<int> get byteSize =>
      $composableBuilder(column: $table.byteSize, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$BooksTableAnnotationComposer get bookId {
    final $$BooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.books,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BooksTableAnnotationComposer(
            $db: $db,
            $table: $db.books,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookImagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookImagesTable,
          BookImage,
          $$BookImagesTableFilterComposer,
          $$BookImagesTableOrderingComposer,
          $$BookImagesTableAnnotationComposer,
          $$BookImagesTableCreateCompanionBuilder,
          $$BookImagesTableUpdateCompanionBuilder,
          (BookImage, $$BookImagesTableReferences),
          BookImage,
          PrefetchHooks Function({bool bookId})
        > {
  $$BookImagesTableTableManager(_$AppDatabase db, $BookImagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookImagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookImagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookImagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String> sha256 = const Value.absent(),
                Value<String> mediaType = const Value.absent(),
                Value<int> byteSize = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => BookImagesCompanion(
                id: id,
                bookId: bookId,
                path: path,
                sha256: sha256,
                mediaType: mediaType,
                byteSize: byteSize,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bookId,
                required String path,
                required String sha256,
                required String mediaType,
                required int byteSize,
                Value<String?> uid = const Value.absent(),
              }) => BookImagesCompanion.insert(
                id: id,
                bookId: bookId,
                path: path,
                sha256: sha256,
                mediaType: mediaType,
                byteSize: byteSize,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BookImagesTable, BookImage>(table),
                  $$BookImagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({bookId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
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
                      dynamic
                    >
                  >(state) {
                    if (bookId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.bookId,
                                referencedTable: $$BookImagesTableReferences
                                    ._bookIdTable(db),
                                referencedColumn: $$BookImagesTableReferences
                                    ._bookIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$BookImagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookImagesTable,
      BookImage,
      $$BookImagesTableFilterComposer,
      $$BookImagesTableOrderingComposer,
      $$BookImagesTableAnnotationComposer,
      $$BookImagesTableCreateCompanionBuilder,
      $$BookImagesTableUpdateCompanionBuilder,
      (BookImage, $$BookImagesTableReferences),
      BookImage,
      PrefetchHooks Function({bool bookId})
    >;
typedef $$ShelvesTableCreateCompanionBuilder =
    ShelvesCompanion Function({
      Value<int> id,
      required String name,
      Value<int> position,
      required DateTime createdAt,
      Value<String?> uid,
    });
typedef $$ShelvesTableUpdateCompanionBuilder =
    ShelvesCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> position,
      Value<DateTime> createdAt,
      Value<String?> uid,
    });

class $$ShelvesTableFilterComposer
    extends Composer<_$AppDatabase, $ShelvesTable> {
  $$ShelvesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShelvesTableOrderingComposer
    extends Composer<_$AppDatabase, $ShelvesTable> {
  $$ShelvesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShelvesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShelvesTable> {
  $$ShelvesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$ShelvesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShelvesTable,
          Shelf,
          $$ShelvesTableFilterComposer,
          $$ShelvesTableOrderingComposer,
          $$ShelvesTableAnnotationComposer,
          $$ShelvesTableCreateCompanionBuilder,
          $$ShelvesTableUpdateCompanionBuilder,
          (Shelf, BaseReferences<_$AppDatabase, $ShelvesTable, Shelf>),
          Shelf,
          PrefetchHooks Function()
        > {
  $$ShelvesTableTableManager(_$AppDatabase db, $ShelvesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShelvesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShelvesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShelvesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ShelvesCompanion(
                id: id,
                name: name,
                position: position,
                createdAt: createdAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<int> position = const Value.absent(),
                required DateTime createdAt,
                Value<String?> uid = const Value.absent(),
              }) => ShelvesCompanion.insert(
                id: id,
                name: name,
                position: position,
                createdAt: createdAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShelvesTable, Shelf>(table),
                  BaseReferences<_$AppDatabase, $ShelvesTable, Shelf>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShelvesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShelvesTable,
      Shelf,
      $$ShelvesTableFilterComposer,
      $$ShelvesTableOrderingComposer,
      $$ShelvesTableAnnotationComposer,
      $$ShelvesTableCreateCompanionBuilder,
      $$ShelvesTableUpdateCompanionBuilder,
      (Shelf, BaseReferences<_$AppDatabase, $ShelvesTable, Shelf>),
      Shelf,
      PrefetchHooks Function()
    >;
typedef $$ShelfSeriesTableCreateCompanionBuilder =
    ShelfSeriesCompanion Function({
      Value<int> id,
      required int shelfId,
      required int projectId,
      required DateTime addedAt,
      Value<String?> uid,
    });
typedef $$ShelfSeriesTableUpdateCompanionBuilder =
    ShelfSeriesCompanion Function({
      Value<int> id,
      Value<int> shelfId,
      Value<int> projectId,
      Value<DateTime> addedAt,
      Value<String?> uid,
    });

class $$ShelfSeriesTableFilterComposer
    extends Composer<_$AppDatabase, $ShelfSeriesTable> {
  $$ShelfSeriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get shelfId => $composableBuilder(
    column: $table.shelfId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShelfSeriesTableOrderingComposer
    extends Composer<_$AppDatabase, $ShelfSeriesTable> {
  $$ShelfSeriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get shelfId => $composableBuilder(
    column: $table.shelfId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShelfSeriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShelfSeriesTable> {
  $$ShelfSeriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get shelfId =>
      $composableBuilder(column: $table.shelfId, builder: (column) => column);

  GeneratedColumn<int> get projectId =>
      $composableBuilder(column: $table.projectId, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$ShelfSeriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShelfSeriesTable,
          ShelfSeriesEntry,
          $$ShelfSeriesTableFilterComposer,
          $$ShelfSeriesTableOrderingComposer,
          $$ShelfSeriesTableAnnotationComposer,
          $$ShelfSeriesTableCreateCompanionBuilder,
          $$ShelfSeriesTableUpdateCompanionBuilder,
          (
            ShelfSeriesEntry,
            BaseReferences<_$AppDatabase, $ShelfSeriesTable, ShelfSeriesEntry>,
          ),
          ShelfSeriesEntry,
          PrefetchHooks Function()
        > {
  $$ShelfSeriesTableTableManager(_$AppDatabase db, $ShelfSeriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShelfSeriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShelfSeriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShelfSeriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> shelfId = const Value.absent(),
                Value<int> projectId = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ShelfSeriesCompanion(
                id: id,
                shelfId: shelfId,
                projectId: projectId,
                addedAt: addedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int shelfId,
                required int projectId,
                required DateTime addedAt,
                Value<String?> uid = const Value.absent(),
              }) => ShelfSeriesCompanion.insert(
                id: id,
                shelfId: shelfId,
                projectId: projectId,
                addedAt: addedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShelfSeriesTable, ShelfSeriesEntry>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ShelfSeriesTable,
                    ShelfSeriesEntry
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShelfSeriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShelfSeriesTable,
      ShelfSeriesEntry,
      $$ShelfSeriesTableFilterComposer,
      $$ShelfSeriesTableOrderingComposer,
      $$ShelfSeriesTableAnnotationComposer,
      $$ShelfSeriesTableCreateCompanionBuilder,
      $$ShelfSeriesTableUpdateCompanionBuilder,
      (
        ShelfSeriesEntry,
        BaseReferences<_$AppDatabase, $ShelfSeriesTable, ShelfSeriesEntry>,
      ),
      ShelfSeriesEntry,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$GlossaryEntriesTableTableManager get glossaryEntries =>
      $$GlossaryEntriesTableTableManager(_db, _db.glossaryEntries);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db, _db.chapters);
  $$BatchesTableTableManager get batches =>
      $$BatchesTableTableManager(_db, _db.batches);
  $$ChapterBatchJunctionTableTableManager get chapterBatchJunction =>
      $$ChapterBatchJunctionTableTableManager(_db, _db.chapterBatchJunction);
  $$AiSessionsTableTableManager get aiSessions =>
      $$AiSessionsTableTableManager(_db, _db.aiSessions);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$BookImagesTableTableManager get bookImages =>
      $$BookImagesTableTableManager(_db, _db.bookImages);
  $$ShelvesTableTableManager get shelves =>
      $$ShelvesTableTableManager(_db, _db.shelves);
  $$ShelfSeriesTableTableManager get shelfSeries =>
      $$ShelfSeriesTableTableManager(_db, _db.shelfSeries);
}
