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
  static const VerificationMeta _readingMeta = const VerificationMeta(
    'reading',
  );
  @override
  late final GeneratedColumn<String> reading = GeneratedColumn<String>(
    'reading',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _genderMeta = const VerificationMeta('gender');
  @override
  late final GeneratedColumn<String> gender = GeneratedColumn<String>(
    'gender',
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
    reading,
    gender,
    priority,
    aliases,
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
    if (data.containsKey('reading')) {
      context.handle(
        _readingMeta,
        reading.isAcceptableOrUnknown(data['reading']!, _readingMeta),
      );
    }
    if (data.containsKey('gender')) {
      context.handle(
        _genderMeta,
        gender.isAcceptableOrUnknown(data['gender']!, _genderMeta),
      );
    }
    if (data.containsKey('priority')) {
      context.handle(
        _priorityMeta,
        priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta),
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
      reading: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading'],
      ),
      gender: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}gender'],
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

  /// How the term is read, in kana (`のなか` for 野中). Filled from the
  /// book's own furigana when a name is added.
  final String? reading;

  /// `male` or `female` for a person, so a translation that calls them the
  /// other can be found.
  final String? gender;
  final int priority;
  final List<String> aliases;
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
    this.reading,
    this.gender,
    required this.priority,
    required this.aliases,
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
    if (!nullToAbsent || reading != null) {
      map['reading'] = Variable<String>(reading);
    }
    if (!nullToAbsent || gender != null) {
      map['gender'] = Variable<String>(gender);
    }
    map['priority'] = Variable<int>(priority);
    {
      map['aliases'] = Variable<String>(
        $GlossaryEntriesTable.$converteraliases.toSql(aliases),
      );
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
      reading: reading == null && nullToAbsent
          ? const Value.absent()
          : Value(reading),
      gender: gender == null && nullToAbsent
          ? const Value.absent()
          : Value(gender),
      priority: Value(priority),
      aliases: Value(aliases),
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
      reading: serializer.fromJson<String?>(json['reading']),
      gender: serializer.fromJson<String?>(json['gender']),
      priority: serializer.fromJson<int>(json['priority']),
      aliases: serializer.fromJson<List<String>>(json['aliases']),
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
      'reading': serializer.toJson<String?>(reading),
      'gender': serializer.toJson<String?>(gender),
      'priority': serializer.toJson<int>(priority),
      'aliases': serializer.toJson<List<String>>(aliases),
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
    Value<String?> reading = const Value.absent(),
    Value<String?> gender = const Value.absent(),
    int? priority,
    List<String>? aliases,
    bool? isSystem,
    DateTime? updatedAt,
    Value<int?> projectId = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => GlossaryEntryData(
    id: id ?? this.id,
    term: term ?? this.term,
    preferredEn: preferredEn ?? this.preferredEn,
    notes: notes.present ? notes.value : this.notes,
    reading: reading.present ? reading.value : this.reading,
    gender: gender.present ? gender.value : this.gender,
    priority: priority ?? this.priority,
    aliases: aliases ?? this.aliases,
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
      reading: data.reading.present ? data.reading.value : this.reading,
      gender: data.gender.present ? data.gender.value : this.gender,
      priority: data.priority.present ? data.priority.value : this.priority,
      aliases: data.aliases.present ? data.aliases.value : this.aliases,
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
          ..write('reading: $reading, ')
          ..write('gender: $gender, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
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
    reading,
    gender,
    priority,
    aliases,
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
          other.reading == this.reading &&
          other.gender == this.gender &&
          other.priority == this.priority &&
          other.aliases == this.aliases &&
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
  final Value<String?> reading;
  final Value<String?> gender;
  final Value<int> priority;
  final Value<List<String>> aliases;
  final Value<bool> isSystem;
  final Value<DateTime> updatedAt;
  final Value<int?> projectId;
  final Value<String?> uid;
  const GlossaryEntriesCompanion({
    this.id = const Value.absent(),
    this.term = const Value.absent(),
    this.preferredEn = const Value.absent(),
    this.notes = const Value.absent(),
    this.reading = const Value.absent(),
    this.gender = const Value.absent(),
    this.priority = const Value.absent(),
    this.aliases = const Value.absent(),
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
    this.reading = const Value.absent(),
    this.gender = const Value.absent(),
    this.priority = const Value.absent(),
    required List<String> aliases,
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
    Expression<String>? reading,
    Expression<String>? gender,
    Expression<int>? priority,
    Expression<String>? aliases,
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
      if (reading != null) 'reading': reading,
      if (gender != null) 'gender': gender,
      if (priority != null) 'priority': priority,
      if (aliases != null) 'aliases': aliases,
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
    Value<String?>? reading,
    Value<String?>? gender,
    Value<int>? priority,
    Value<List<String>>? aliases,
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
      reading: reading ?? this.reading,
      gender: gender ?? this.gender,
      priority: priority ?? this.priority,
      aliases: aliases ?? this.aliases,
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
    if (reading.present) {
      map['reading'] = Variable<String>(reading.value);
    }
    if (gender.present) {
      map['gender'] = Variable<String>(gender.value);
    }
    if (priority.present) {
      map['priority'] = Variable<int>(priority.value);
    }
    if (aliases.present) {
      map['aliases'] = Variable<String>(
        $GlossaryEntriesTable.$converteraliases.toSql(aliases.value),
      );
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
          ..write('reading: $reading, ')
          ..write('gender: $gender, ')
          ..write('priority: $priority, ')
          ..write('aliases: $aliases, ')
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
  static const VerificationMeta _followedAtMeta = const VerificationMeta(
    'followedAt',
  );
  @override
  late final GeneratedColumn<DateTime> followedAt = GeneratedColumn<DateTime>(
    'followed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _seenChaptersMeta = const VerificationMeta(
    'seenChapters',
  );
  @override
  late final GeneratedColumn<int> seenChapters = GeneratedColumn<int>(
    'seen_chapters',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _chaptersReadMeta = const VerificationMeta(
    'chaptersRead',
  );
  @override
  late final GeneratedColumn<int> chaptersRead = GeneratedColumn<int>(
    'chapters_read',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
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
    followedAt,
    seenChapters,
    chaptersRead,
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
    if (data.containsKey('followed_at')) {
      context.handle(
        _followedAtMeta,
        followedAt.isAcceptableOrUnknown(data['followed_at']!, _followedAtMeta),
      );
    }
    if (data.containsKey('seen_chapters')) {
      context.handle(
        _seenChaptersMeta,
        seenChapters.isAcceptableOrUnknown(
          data['seen_chapters']!,
          _seenChaptersMeta,
        ),
      );
    }
    if (data.containsKey('chapters_read')) {
      context.handle(
        _chaptersReadMeta,
        chaptersRead.isAcceptableOrUnknown(
          data['chapters_read']!,
          _chaptersReadMeta,
        ),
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
      followedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}followed_at'],
      ),
      seenChapters: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seen_chapters'],
      ),
      chaptersRead: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapters_read'],
      ),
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

  /// Whether this device holds the book's chapters and text: null when
  /// it does; `cloud` when they are only in the cloud (the book came from
  /// another device, or its download was removed here); `downloading`
  /// while they come. Never synced.
  final String? downloadState;

  /// The book is read in its own language, without translating it: the
  /// reader shows the original text and the library and book page don't
  /// ask for a translation. Translating later clears it.
  final bool readAsIs;

  /// When the reader began following the web novel: its site is asked for
  /// new chapters now and then. Null for a book that isn't followed.
  final DateTime? followedAt;

  /// How many chapters the site had when the reader last looked at the
  /// followed book, on any device; those since are its new ones.
  final int? seenChapters;

  /// How far into the book the reader is: the chapters before the one it
  /// was left in, and that one too on its last page. It follows the place,
  /// forwards and back. Null for a book not read yet.
  final int? chaptersRead;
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
    this.followedAt,
    this.seenChapters,
    this.chaptersRead,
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
    if (!nullToAbsent || followedAt != null) {
      map['followed_at'] = Variable<DateTime>(followedAt);
    }
    if (!nullToAbsent || seenChapters != null) {
      map['seen_chapters'] = Variable<int>(seenChapters);
    }
    if (!nullToAbsent || chaptersRead != null) {
      map['chapters_read'] = Variable<int>(chaptersRead);
    }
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
      followedAt: followedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(followedAt),
      seenChapters: seenChapters == null && nullToAbsent
          ? const Value.absent()
          : Value(seenChapters),
      chaptersRead: chaptersRead == null && nullToAbsent
          ? const Value.absent()
          : Value(chaptersRead),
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
      followedAt: serializer.fromJson<DateTime?>(json['followedAt']),
      seenChapters: serializer.fromJson<int?>(json['seenChapters']),
      chaptersRead: serializer.fromJson<int?>(json['chaptersRead']),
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
      'followedAt': serializer.toJson<DateTime?>(followedAt),
      'seenChapters': serializer.toJson<int?>(seenChapters),
      'chaptersRead': serializer.toJson<int?>(chaptersRead),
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
    Value<DateTime?> followedAt = const Value.absent(),
    Value<int?> seenChapters = const Value.absent(),
    Value<int?> chaptersRead = const Value.absent(),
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
    followedAt: followedAt.present ? followedAt.value : this.followedAt,
    seenChapters: seenChapters.present ? seenChapters.value : this.seenChapters,
    chaptersRead: chaptersRead.present ? chaptersRead.value : this.chaptersRead,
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
      followedAt: data.followedAt.present
          ? data.followedAt.value
          : this.followedAt,
      seenChapters: data.seenChapters.present
          ? data.seenChapters.value
          : this.seenChapters,
      chaptersRead: data.chaptersRead.present
          ? data.chaptersRead.value
          : this.chaptersRead,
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
          ..write('readAsIs: $readAsIs, ')
          ..write('followedAt: $followedAt, ')
          ..write('seenChapters: $seenChapters, ')
          ..write('chaptersRead: $chaptersRead')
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
    followedAt,
    seenChapters,
    chaptersRead,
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
          other.readAsIs == this.readAsIs &&
          other.followedAt == this.followedAt &&
          other.seenChapters == this.seenChapters &&
          other.chaptersRead == this.chaptersRead);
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
  final Value<DateTime?> followedAt;
  final Value<int?> seenChapters;
  final Value<int?> chaptersRead;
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
    this.followedAt = const Value.absent(),
    this.seenChapters = const Value.absent(),
    this.chaptersRead = const Value.absent(),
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
    this.followedAt = const Value.absent(),
    this.seenChapters = const Value.absent(),
    this.chaptersRead = const Value.absent(),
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
    Expression<DateTime>? followedAt,
    Expression<int>? seenChapters,
    Expression<int>? chaptersRead,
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
      if (followedAt != null) 'followed_at': followedAt,
      if (seenChapters != null) 'seen_chapters': seenChapters,
      if (chaptersRead != null) 'chapters_read': chaptersRead,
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
    Value<DateTime?>? followedAt,
    Value<int?>? seenChapters,
    Value<int?>? chaptersRead,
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
      followedAt: followedAt ?? this.followedAt,
      seenChapters: seenChapters ?? this.seenChapters,
      chaptersRead: chaptersRead ?? this.chaptersRead,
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
    if (followedAt.present) {
      map['followed_at'] = Variable<DateTime>(followedAt.value);
    }
    if (seenChapters.present) {
      map['seen_chapters'] = Variable<int>(seenChapters.value);
    }
    if (chaptersRead.present) {
      map['chapters_read'] = Variable<int>(chaptersRead.value);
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
          ..write('followedAt: $followedAt, ')
          ..write('seenChapters: $seenChapters, ')
          ..write('chaptersRead: $chaptersRead, ')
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
  static const VerificationMeta _titleByHandMeta = const VerificationMeta(
    'titleByHand',
  );
  @override
  late final GeneratedColumn<bool> titleByHand = GeneratedColumn<bool>(
    'title_by_hand',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("title_by_hand" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _suggestedTitleMeta = const VerificationMeta(
    'suggestedTitle',
  );
  @override
  late final GeneratedColumn<String> suggestedTitle = GeneratedColumn<String>(
    'suggested_title',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
  static const VerificationMeta _siteNumberMeta = const VerificationMeta(
    'siteNumber',
  );
  @override
  late final GeneratedColumn<int> siteNumber = GeneratedColumn<int>(
    'site_number',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _paragraphCountMeta = const VerificationMeta(
    'paragraphCount',
  );
  @override
  late final GeneratedColumn<int> paragraphCount = GeneratedColumn<int>(
    'paragraph_count',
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
    bookId,
    chapterIndex,
    title,
    translatedTitle,
    titleByHand,
    suggestedTitle,
    htmlPrefix,
    htmlSuffix,
    sourceHref,
    originalFilename,
    imageRefs,
    sourceUrl,
    siteNumber,
    paragraphCount,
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
    if (data.containsKey('title_by_hand')) {
      context.handle(
        _titleByHandMeta,
        titleByHand.isAcceptableOrUnknown(
          data['title_by_hand']!,
          _titleByHandMeta,
        ),
      );
    }
    if (data.containsKey('suggested_title')) {
      context.handle(
        _suggestedTitleMeta,
        suggestedTitle.isAcceptableOrUnknown(
          data['suggested_title']!,
          _suggestedTitleMeta,
        ),
      );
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
    if (data.containsKey('site_number')) {
      context.handle(
        _siteNumberMeta,
        siteNumber.isAcceptableOrUnknown(data['site_number']!, _siteNumberMeta),
      );
    }
    if (data.containsKey('paragraph_count')) {
      context.handle(
        _paragraphCountMeta,
        paragraphCount.isAcceptableOrUnknown(
          data['paragraph_count']!,
          _paragraphCountMeta,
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
      titleByHand: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}title_by_hand'],
      )!,
      suggestedTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}suggested_title'],
      ),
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
      siteNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}site_number'],
      ),
      paragraphCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_count'],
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

  /// Whether the user wrote or chose [translatedTitle]. A better title the
  /// model finds replaces any other, but is only suggested for this one.
  final bool titleByHand;

  /// A title the model found better once it had translated the chapter to
  /// its end, until the user takes it or turns it down. Null for none.
  final String? suggestedTitle;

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

  /// A web novel chapter's number on its site, where neither its page's
  /// address nor its place in the book says it: a Kakuyomu novel imported
  /// from a later chapter. Null otherwise (see `siteNumberOf`).
  final int? siteNumber;

  /// How many lines the original has: the chapter's paragraph rows once
  /// they are all here. A web novel's untranslated lines stay on the device
  /// that has them, so another device sees from this that it lacks some.
  /// Null while the original was never here.
  final int? paragraphCount;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const Chapter({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.title,
    required this.translatedTitle,
    required this.titleByHand,
    this.suggestedTitle,
    required this.htmlPrefix,
    required this.htmlSuffix,
    required this.sourceHref,
    this.originalFilename,
    required this.imageRefs,
    this.sourceUrl,
    this.siteNumber,
    this.paragraphCount,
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
    map['title_by_hand'] = Variable<bool>(titleByHand);
    if (!nullToAbsent || suggestedTitle != null) {
      map['suggested_title'] = Variable<String>(suggestedTitle);
    }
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
    if (!nullToAbsent || siteNumber != null) {
      map['site_number'] = Variable<int>(siteNumber);
    }
    if (!nullToAbsent || paragraphCount != null) {
      map['paragraph_count'] = Variable<int>(paragraphCount);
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
      titleByHand: Value(titleByHand),
      suggestedTitle: suggestedTitle == null && nullToAbsent
          ? const Value.absent()
          : Value(suggestedTitle),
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
      siteNumber: siteNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(siteNumber),
      paragraphCount: paragraphCount == null && nullToAbsent
          ? const Value.absent()
          : Value(paragraphCount),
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
      titleByHand: serializer.fromJson<bool>(json['titleByHand']),
      suggestedTitle: serializer.fromJson<String?>(json['suggestedTitle']),
      htmlPrefix: serializer.fromJson<String>(json['htmlPrefix']),
      htmlSuffix: serializer.fromJson<String>(json['htmlSuffix']),
      sourceHref: serializer.fromJson<String>(json['sourceHref']),
      originalFilename: serializer.fromJson<String?>(json['originalFilename']),
      imageRefs: serializer.fromJson<String>(json['imageRefs']),
      sourceUrl: serializer.fromJson<String?>(json['sourceUrl']),
      siteNumber: serializer.fromJson<int?>(json['siteNumber']),
      paragraphCount: serializer.fromJson<int?>(json['paragraphCount']),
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
      'titleByHand': serializer.toJson<bool>(titleByHand),
      'suggestedTitle': serializer.toJson<String?>(suggestedTitle),
      'htmlPrefix': serializer.toJson<String>(htmlPrefix),
      'htmlSuffix': serializer.toJson<String>(htmlSuffix),
      'sourceHref': serializer.toJson<String>(sourceHref),
      'originalFilename': serializer.toJson<String?>(originalFilename),
      'imageRefs': serializer.toJson<String>(imageRefs),
      'sourceUrl': serializer.toJson<String?>(sourceUrl),
      'siteNumber': serializer.toJson<int?>(siteNumber),
      'paragraphCount': serializer.toJson<int?>(paragraphCount),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  Chapter copyWith({
    int? id,
    String? bookId,
    int? chapterIndex,
    String? title,
    String? translatedTitle,
    bool? titleByHand,
    Value<String?> suggestedTitle = const Value.absent(),
    String? htmlPrefix,
    String? htmlSuffix,
    String? sourceHref,
    Value<String?> originalFilename = const Value.absent(),
    String? imageRefs,
    Value<String?> sourceUrl = const Value.absent(),
    Value<int?> siteNumber = const Value.absent(),
    Value<int?> paragraphCount = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => Chapter(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    chapterIndex: chapterIndex ?? this.chapterIndex,
    title: title ?? this.title,
    translatedTitle: translatedTitle ?? this.translatedTitle,
    titleByHand: titleByHand ?? this.titleByHand,
    suggestedTitle: suggestedTitle.present
        ? suggestedTitle.value
        : this.suggestedTitle,
    htmlPrefix: htmlPrefix ?? this.htmlPrefix,
    htmlSuffix: htmlSuffix ?? this.htmlSuffix,
    sourceHref: sourceHref ?? this.sourceHref,
    originalFilename: originalFilename.present
        ? originalFilename.value
        : this.originalFilename,
    imageRefs: imageRefs ?? this.imageRefs,
    sourceUrl: sourceUrl.present ? sourceUrl.value : this.sourceUrl,
    siteNumber: siteNumber.present ? siteNumber.value : this.siteNumber,
    paragraphCount: paragraphCount.present
        ? paragraphCount.value
        : this.paragraphCount,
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
      titleByHand: data.titleByHand.present
          ? data.titleByHand.value
          : this.titleByHand,
      suggestedTitle: data.suggestedTitle.present
          ? data.suggestedTitle.value
          : this.suggestedTitle,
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
      siteNumber: data.siteNumber.present
          ? data.siteNumber.value
          : this.siteNumber,
      paragraphCount: data.paragraphCount.present
          ? data.paragraphCount.value
          : this.paragraphCount,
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
          ..write('titleByHand: $titleByHand, ')
          ..write('suggestedTitle: $suggestedTitle, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
          ..write('imageRefs: $imageRefs, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('siteNumber: $siteNumber, ')
          ..write('paragraphCount: $paragraphCount, ')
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
    titleByHand,
    suggestedTitle,
    htmlPrefix,
    htmlSuffix,
    sourceHref,
    originalFilename,
    imageRefs,
    sourceUrl,
    siteNumber,
    paragraphCount,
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
          other.titleByHand == this.titleByHand &&
          other.suggestedTitle == this.suggestedTitle &&
          other.htmlPrefix == this.htmlPrefix &&
          other.htmlSuffix == this.htmlSuffix &&
          other.sourceHref == this.sourceHref &&
          other.originalFilename == this.originalFilename &&
          other.imageRefs == this.imageRefs &&
          other.sourceUrl == this.sourceUrl &&
          other.siteNumber == this.siteNumber &&
          other.paragraphCount == this.paragraphCount &&
          other.uid == this.uid);
}

class ChaptersCompanion extends UpdateCompanion<Chapter> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<int> chapterIndex;
  final Value<String> title;
  final Value<String> translatedTitle;
  final Value<bool> titleByHand;
  final Value<String?> suggestedTitle;
  final Value<String> htmlPrefix;
  final Value<String> htmlSuffix;
  final Value<String> sourceHref;
  final Value<String?> originalFilename;
  final Value<String> imageRefs;
  final Value<String?> sourceUrl;
  final Value<int?> siteNumber;
  final Value<int?> paragraphCount;
  final Value<String?> uid;
  const ChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterIndex = const Value.absent(),
    this.title = const Value.absent(),
    this.translatedTitle = const Value.absent(),
    this.titleByHand = const Value.absent(),
    this.suggestedTitle = const Value.absent(),
    this.htmlPrefix = const Value.absent(),
    this.htmlSuffix = const Value.absent(),
    this.sourceHref = const Value.absent(),
    this.originalFilename = const Value.absent(),
    this.imageRefs = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.siteNumber = const Value.absent(),
    this.paragraphCount = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ChaptersCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required int chapterIndex,
    required String title,
    required String translatedTitle,
    this.titleByHand = const Value.absent(),
    this.suggestedTitle = const Value.absent(),
    required String htmlPrefix,
    required String htmlSuffix,
    required String sourceHref,
    this.originalFilename = const Value.absent(),
    required String imageRefs,
    this.sourceUrl = const Value.absent(),
    this.siteNumber = const Value.absent(),
    this.paragraphCount = const Value.absent(),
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
    Expression<bool>? titleByHand,
    Expression<String>? suggestedTitle,
    Expression<String>? htmlPrefix,
    Expression<String>? htmlSuffix,
    Expression<String>? sourceHref,
    Expression<String>? originalFilename,
    Expression<String>? imageRefs,
    Expression<String>? sourceUrl,
    Expression<int>? siteNumber,
    Expression<int>? paragraphCount,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterIndex != null) 'chapter_index': chapterIndex,
      if (title != null) 'title': title,
      if (translatedTitle != null) 'translated_title': translatedTitle,
      if (titleByHand != null) 'title_by_hand': titleByHand,
      if (suggestedTitle != null) 'suggested_title': suggestedTitle,
      if (htmlPrefix != null) 'html_prefix': htmlPrefix,
      if (htmlSuffix != null) 'html_suffix': htmlSuffix,
      if (sourceHref != null) 'source_href': sourceHref,
      if (originalFilename != null) 'original_filename': originalFilename,
      if (imageRefs != null) 'image_refs': imageRefs,
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (siteNumber != null) 'site_number': siteNumber,
      if (paragraphCount != null) 'paragraph_count': paragraphCount,
      if (uid != null) 'uid': uid,
    });
  }

  ChaptersCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<int>? chapterIndex,
    Value<String>? title,
    Value<String>? translatedTitle,
    Value<bool>? titleByHand,
    Value<String?>? suggestedTitle,
    Value<String>? htmlPrefix,
    Value<String>? htmlSuffix,
    Value<String>? sourceHref,
    Value<String?>? originalFilename,
    Value<String>? imageRefs,
    Value<String?>? sourceUrl,
    Value<int?>? siteNumber,
    Value<int?>? paragraphCount,
    Value<String?>? uid,
  }) {
    return ChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterIndex: chapterIndex ?? this.chapterIndex,
      title: title ?? this.title,
      translatedTitle: translatedTitle ?? this.translatedTitle,
      titleByHand: titleByHand ?? this.titleByHand,
      suggestedTitle: suggestedTitle ?? this.suggestedTitle,
      htmlPrefix: htmlPrefix ?? this.htmlPrefix,
      htmlSuffix: htmlSuffix ?? this.htmlSuffix,
      sourceHref: sourceHref ?? this.sourceHref,
      originalFilename: originalFilename ?? this.originalFilename,
      imageRefs: imageRefs ?? this.imageRefs,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      siteNumber: siteNumber ?? this.siteNumber,
      paragraphCount: paragraphCount ?? this.paragraphCount,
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
    if (titleByHand.present) {
      map['title_by_hand'] = Variable<bool>(titleByHand.value);
    }
    if (suggestedTitle.present) {
      map['suggested_title'] = Variable<String>(suggestedTitle.value);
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
    if (siteNumber.present) {
      map['site_number'] = Variable<int>(siteNumber.value);
    }
    if (paragraphCount.present) {
      map['paragraph_count'] = Variable<int>(paragraphCount.value);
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
          ..write('titleByHand: $titleByHand, ')
          ..write('suggestedTitle: $suggestedTitle, ')
          ..write('htmlPrefix: $htmlPrefix, ')
          ..write('htmlSuffix: $htmlSuffix, ')
          ..write('sourceHref: $sourceHref, ')
          ..write('originalFilename: $originalFilename, ')
          ..write('imageRefs: $imageRefs, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('siteNumber: $siteNumber, ')
          ..write('paragraphCount: $paragraphCount, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $ParagraphsTable extends Paragraphs
    with TableInfo<$ParagraphsTable, ParagraphRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParagraphsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _gapBeforeMeta = const VerificationMeta(
    'gapBefore',
  );
  @override
  late final GeneratedColumn<bool> gapBefore = GeneratedColumn<bool>(
    'gap_before',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("gap_before" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _joinedMeta = const VerificationMeta('joined');
  @override
  late final GeneratedColumn<bool> joined = GeneratedColumn<bool>(
    'joined',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("joined" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _translationMeta = const VerificationMeta(
    'translation',
  );
  @override
  late final GeneratedColumn<String> translation = GeneratedColumn<String>(
    'translation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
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
    position,
    gapBefore,
    joined,
    source,
    translation,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'paragraphs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ParagraphRow> instance, {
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
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('gap_before')) {
      context.handle(
        _gapBeforeMeta,
        gapBefore.isAcceptableOrUnknown(data['gap_before']!, _gapBeforeMeta),
      );
    }
    if (data.containsKey('joined')) {
      context.handle(
        _joinedMeta,
        joined.isAcceptableOrUnknown(data['joined']!, _joinedMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('translation')) {
      context.handle(
        _translationMeta,
        translation.isAcceptableOrUnknown(
          data['translation']!,
          _translationMeta,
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
  ParagraphRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ParagraphRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}chapter_id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      gapBefore: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}gap_before'],
      )!,
      joined: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}joined'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      translation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translation'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $ParagraphsTable createAlias(String alias) {
    return $ParagraphsTable(attachedDatabase, alias);
  }
}

class ParagraphRow extends DataClass implements Insertable<ParagraphRow> {
  final int id;
  final int chapterId;

  /// The line's place in the chapter, from 0. No two lines share one, but
  /// the table doesn't insist: when an author adds a line, the places after
  /// it move one by one, here and as they come from another device.
  final int position;

  /// Whether the author left a break between scenes before the line.
  final bool gapBefore;

  /// Whether the line goes on with the paragraph above. That paragraph's
  /// first row holds the translation of them all; this one's is empty.
  final bool joined;

  /// The original as Markdown, with readings as `{野中|のなか}`, headings
  /// as `# …` and pictures as `{{IMG:n}}` (a place in the chapter's
  /// `image_refs`).
  final String source;

  /// The translation as Markdown; empty until the line is translated.
  final String translation;

  /// The row's id on every device, for sync (`drift_row_sync`):
  /// `<book>/<chapter>/<position>` from where the line was first. Filled
  /// when sync is installed.
  final String? uid;
  const ParagraphRow({
    required this.id,
    required this.chapterId,
    required this.position,
    required this.gapBefore,
    required this.joined,
    required this.source,
    required this.translation,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['chapter_id'] = Variable<int>(chapterId);
    map['position'] = Variable<int>(position);
    map['gap_before'] = Variable<bool>(gapBefore);
    map['joined'] = Variable<bool>(joined);
    map['source'] = Variable<String>(source);
    map['translation'] = Variable<String>(translation);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  ParagraphsCompanion toCompanion(bool nullToAbsent) {
    return ParagraphsCompanion(
      id: Value(id),
      chapterId: Value(chapterId),
      position: Value(position),
      gapBefore: Value(gapBefore),
      joined: Value(joined),
      source: Value(source),
      translation: Value(translation),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory ParagraphRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ParagraphRow(
      id: serializer.fromJson<int>(json['id']),
      chapterId: serializer.fromJson<int>(json['chapterId']),
      position: serializer.fromJson<int>(json['position']),
      gapBefore: serializer.fromJson<bool>(json['gapBefore']),
      joined: serializer.fromJson<bool>(json['joined']),
      source: serializer.fromJson<String>(json['source']),
      translation: serializer.fromJson<String>(json['translation']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'chapterId': serializer.toJson<int>(chapterId),
      'position': serializer.toJson<int>(position),
      'gapBefore': serializer.toJson<bool>(gapBefore),
      'joined': serializer.toJson<bool>(joined),
      'source': serializer.toJson<String>(source),
      'translation': serializer.toJson<String>(translation),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  ParagraphRow copyWith({
    int? id,
    int? chapterId,
    int? position,
    bool? gapBefore,
    bool? joined,
    String? source,
    String? translation,
    Value<String?> uid = const Value.absent(),
  }) => ParagraphRow(
    id: id ?? this.id,
    chapterId: chapterId ?? this.chapterId,
    position: position ?? this.position,
    gapBefore: gapBefore ?? this.gapBefore,
    joined: joined ?? this.joined,
    source: source ?? this.source,
    translation: translation ?? this.translation,
    uid: uid.present ? uid.value : this.uid,
  );
  ParagraphRow copyWithCompanion(ParagraphsCompanion data) {
    return ParagraphRow(
      id: data.id.present ? data.id.value : this.id,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      position: data.position.present ? data.position.value : this.position,
      gapBefore: data.gapBefore.present ? data.gapBefore.value : this.gapBefore,
      joined: data.joined.present ? data.joined.value : this.joined,
      source: data.source.present ? data.source.value : this.source,
      translation: data.translation.present
          ? data.translation.value
          : this.translation,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ParagraphRow(')
          ..write('id: $id, ')
          ..write('chapterId: $chapterId, ')
          ..write('position: $position, ')
          ..write('gapBefore: $gapBefore, ')
          ..write('joined: $joined, ')
          ..write('source: $source, ')
          ..write('translation: $translation, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    chapterId,
    position,
    gapBefore,
    joined,
    source,
    translation,
    uid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParagraphRow &&
          other.id == this.id &&
          other.chapterId == this.chapterId &&
          other.position == this.position &&
          other.gapBefore == this.gapBefore &&
          other.joined == this.joined &&
          other.source == this.source &&
          other.translation == this.translation &&
          other.uid == this.uid);
}

class ParagraphsCompanion extends UpdateCompanion<ParagraphRow> {
  final Value<int> id;
  final Value<int> chapterId;
  final Value<int> position;
  final Value<bool> gapBefore;
  final Value<bool> joined;
  final Value<String> source;
  final Value<String> translation;
  final Value<String?> uid;
  const ParagraphsCompanion({
    this.id = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.position = const Value.absent(),
    this.gapBefore = const Value.absent(),
    this.joined = const Value.absent(),
    this.source = const Value.absent(),
    this.translation = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ParagraphsCompanion.insert({
    this.id = const Value.absent(),
    required int chapterId,
    required int position,
    this.gapBefore = const Value.absent(),
    this.joined = const Value.absent(),
    required String source,
    this.translation = const Value.absent(),
    this.uid = const Value.absent(),
  }) : chapterId = Value(chapterId),
       position = Value(position),
       source = Value(source);
  static Insertable<ParagraphRow> custom({
    Expression<int>? id,
    Expression<int>? chapterId,
    Expression<int>? position,
    Expression<bool>? gapBefore,
    Expression<bool>? joined,
    Expression<String>? source,
    Expression<String>? translation,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (chapterId != null) 'chapter_id': chapterId,
      if (position != null) 'position': position,
      if (gapBefore != null) 'gap_before': gapBefore,
      if (joined != null) 'joined': joined,
      if (source != null) 'source': source,
      if (translation != null) 'translation': translation,
      if (uid != null) 'uid': uid,
    });
  }

  ParagraphsCompanion copyWith({
    Value<int>? id,
    Value<int>? chapterId,
    Value<int>? position,
    Value<bool>? gapBefore,
    Value<bool>? joined,
    Value<String>? source,
    Value<String>? translation,
    Value<String?>? uid,
  }) {
    return ParagraphsCompanion(
      id: id ?? this.id,
      chapterId: chapterId ?? this.chapterId,
      position: position ?? this.position,
      gapBefore: gapBefore ?? this.gapBefore,
      joined: joined ?? this.joined,
      source: source ?? this.source,
      translation: translation ?? this.translation,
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
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (gapBefore.present) {
      map['gap_before'] = Variable<bool>(gapBefore.value);
    }
    if (joined.present) {
      map['joined'] = Variable<bool>(joined.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (translation.present) {
      map['translation'] = Variable<String>(translation.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParagraphsCompanion(')
          ..write('id: $id, ')
          ..write('chapterId: $chapterId, ')
          ..write('position: $position, ')
          ..write('gapBefore: $gapBefore, ')
          ..write('joined: $joined, ')
          ..write('source: $source, ')
          ..write('translation: $translation, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $ParagraphNotesTable extends ParagraphNotes
    with TableInfo<$ParagraphNotesTable, ParagraphNoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParagraphNotesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<int> paragraphId = GeneratedColumn<int>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES paragraphs (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _severityMeta = const VerificationMeta(
    'severity',
  );
  @override
  late final GeneratedColumn<String> severity = GeneratedColumn<String>(
    'severity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originMeta = const VerificationMeta('origin');
  @override
  late final GeneratedColumn<String> origin = GeneratedColumn<String>(
    'origin',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageMeta = const VerificationMeta(
    'message',
  );
  @override
  late final GeneratedColumn<String> message = GeneratedColumn<String>(
    'message',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _quoteMeta = const VerificationMeta('quote');
  @override
  late final GeneratedColumn<String> quote = GeneratedColumn<String>(
    'quote',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _suggestionMeta = const VerificationMeta(
    'suggestion',
  );
  @override
  late final GeneratedColumn<String> suggestion = GeneratedColumn<String>(
    'suggestion',
    aliasedName,
    true,
    type: DriftSqlType.string,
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
    paragraphId,
    code,
    severity,
    origin,
    message,
    quote,
    suggestion,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'paragraph_notes';
  @override
  VerificationContext validateIntegrity(
    Insertable<ParagraphNoteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('severity')) {
      context.handle(
        _severityMeta,
        severity.isAcceptableOrUnknown(data['severity']!, _severityMeta),
      );
    } else if (isInserting) {
      context.missing(_severityMeta);
    }
    if (data.containsKey('origin')) {
      context.handle(
        _originMeta,
        origin.isAcceptableOrUnknown(data['origin']!, _originMeta),
      );
    } else if (isInserting) {
      context.missing(_originMeta);
    }
    if (data.containsKey('message')) {
      context.handle(
        _messageMeta,
        message.isAcceptableOrUnknown(data['message']!, _messageMeta),
      );
    } else if (isInserting) {
      context.missing(_messageMeta);
    }
    if (data.containsKey('quote')) {
      context.handle(
        _quoteMeta,
        quote.isAcceptableOrUnknown(data['quote']!, _quoteMeta),
      );
    }
    if (data.containsKey('suggestion')) {
      context.handle(
        _suggestionMeta,
        suggestion.isAcceptableOrUnknown(data['suggestion']!, _suggestionMeta),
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
  ParagraphNoteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ParagraphNoteRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_id'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      severity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}severity'],
      )!,
      origin: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin'],
      )!,
      message: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message'],
      )!,
      quote: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quote'],
      ),
      suggestion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}suggestion'],
      ),
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $ParagraphNotesTable createAlias(String alias) {
    return $ParagraphNotesTable(attachedDatabase, alias);
  }
}

class ParagraphNoteRow extends DataClass
    implements Insertable<ParagraphNoteRow> {
  final int id;
  final int paragraphId;
  final String code;
  final String severity;
  final String origin;
  final String message;

  /// The words it is about, and what to put instead.
  final String? quote;
  final String? suggestion;

  /// The row's id on every device, for sync. Filled when sync is installed.
  final String? uid;
  const ParagraphNoteRow({
    required this.id,
    required this.paragraphId,
    required this.code,
    required this.severity,
    required this.origin,
    required this.message,
    this.quote,
    this.suggestion,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['paragraph_id'] = Variable<int>(paragraphId);
    map['code'] = Variable<String>(code);
    map['severity'] = Variable<String>(severity);
    map['origin'] = Variable<String>(origin);
    map['message'] = Variable<String>(message);
    if (!nullToAbsent || quote != null) {
      map['quote'] = Variable<String>(quote);
    }
    if (!nullToAbsent || suggestion != null) {
      map['suggestion'] = Variable<String>(suggestion);
    }
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  ParagraphNotesCompanion toCompanion(bool nullToAbsent) {
    return ParagraphNotesCompanion(
      id: Value(id),
      paragraphId: Value(paragraphId),
      code: Value(code),
      severity: Value(severity),
      origin: Value(origin),
      message: Value(message),
      quote: quote == null && nullToAbsent
          ? const Value.absent()
          : Value(quote),
      suggestion: suggestion == null && nullToAbsent
          ? const Value.absent()
          : Value(suggestion),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory ParagraphNoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ParagraphNoteRow(
      id: serializer.fromJson<int>(json['id']),
      paragraphId: serializer.fromJson<int>(json['paragraphId']),
      code: serializer.fromJson<String>(json['code']),
      severity: serializer.fromJson<String>(json['severity']),
      origin: serializer.fromJson<String>(json['origin']),
      message: serializer.fromJson<String>(json['message']),
      quote: serializer.fromJson<String?>(json['quote']),
      suggestion: serializer.fromJson<String?>(json['suggestion']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'paragraphId': serializer.toJson<int>(paragraphId),
      'code': serializer.toJson<String>(code),
      'severity': serializer.toJson<String>(severity),
      'origin': serializer.toJson<String>(origin),
      'message': serializer.toJson<String>(message),
      'quote': serializer.toJson<String?>(quote),
      'suggestion': serializer.toJson<String?>(suggestion),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  ParagraphNoteRow copyWith({
    int? id,
    int? paragraphId,
    String? code,
    String? severity,
    String? origin,
    String? message,
    Value<String?> quote = const Value.absent(),
    Value<String?> suggestion = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => ParagraphNoteRow(
    id: id ?? this.id,
    paragraphId: paragraphId ?? this.paragraphId,
    code: code ?? this.code,
    severity: severity ?? this.severity,
    origin: origin ?? this.origin,
    message: message ?? this.message,
    quote: quote.present ? quote.value : this.quote,
    suggestion: suggestion.present ? suggestion.value : this.suggestion,
    uid: uid.present ? uid.value : this.uid,
  );
  ParagraphNoteRow copyWithCompanion(ParagraphNotesCompanion data) {
    return ParagraphNoteRow(
      id: data.id.present ? data.id.value : this.id,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      code: data.code.present ? data.code.value : this.code,
      severity: data.severity.present ? data.severity.value : this.severity,
      origin: data.origin.present ? data.origin.value : this.origin,
      message: data.message.present ? data.message.value : this.message,
      quote: data.quote.present ? data.quote.value : this.quote,
      suggestion: data.suggestion.present
          ? data.suggestion.value
          : this.suggestion,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ParagraphNoteRow(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('code: $code, ')
          ..write('severity: $severity, ')
          ..write('origin: $origin, ')
          ..write('message: $message, ')
          ..write('quote: $quote, ')
          ..write('suggestion: $suggestion, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    paragraphId,
    code,
    severity,
    origin,
    message,
    quote,
    suggestion,
    uid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParagraphNoteRow &&
          other.id == this.id &&
          other.paragraphId == this.paragraphId &&
          other.code == this.code &&
          other.severity == this.severity &&
          other.origin == this.origin &&
          other.message == this.message &&
          other.quote == this.quote &&
          other.suggestion == this.suggestion &&
          other.uid == this.uid);
}

class ParagraphNotesCompanion extends UpdateCompanion<ParagraphNoteRow> {
  final Value<int> id;
  final Value<int> paragraphId;
  final Value<String> code;
  final Value<String> severity;
  final Value<String> origin;
  final Value<String> message;
  final Value<String?> quote;
  final Value<String?> suggestion;
  final Value<String?> uid;
  const ParagraphNotesCompanion({
    this.id = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.code = const Value.absent(),
    this.severity = const Value.absent(),
    this.origin = const Value.absent(),
    this.message = const Value.absent(),
    this.quote = const Value.absent(),
    this.suggestion = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ParagraphNotesCompanion.insert({
    this.id = const Value.absent(),
    required int paragraphId,
    required String code,
    required String severity,
    required String origin,
    required String message,
    this.quote = const Value.absent(),
    this.suggestion = const Value.absent(),
    this.uid = const Value.absent(),
  }) : paragraphId = Value(paragraphId),
       code = Value(code),
       severity = Value(severity),
       origin = Value(origin),
       message = Value(message);
  static Insertable<ParagraphNoteRow> custom({
    Expression<int>? id,
    Expression<int>? paragraphId,
    Expression<String>? code,
    Expression<String>? severity,
    Expression<String>? origin,
    Expression<String>? message,
    Expression<String>? quote,
    Expression<String>? suggestion,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (code != null) 'code': code,
      if (severity != null) 'severity': severity,
      if (origin != null) 'origin': origin,
      if (message != null) 'message': message,
      if (quote != null) 'quote': quote,
      if (suggestion != null) 'suggestion': suggestion,
      if (uid != null) 'uid': uid,
    });
  }

  ParagraphNotesCompanion copyWith({
    Value<int>? id,
    Value<int>? paragraphId,
    Value<String>? code,
    Value<String>? severity,
    Value<String>? origin,
    Value<String>? message,
    Value<String?>? quote,
    Value<String?>? suggestion,
    Value<String?>? uid,
  }) {
    return ParagraphNotesCompanion(
      id: id ?? this.id,
      paragraphId: paragraphId ?? this.paragraphId,
      code: code ?? this.code,
      severity: severity ?? this.severity,
      origin: origin ?? this.origin,
      message: message ?? this.message,
      quote: quote ?? this.quote,
      suggestion: suggestion ?? this.suggestion,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<int>(paragraphId.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (severity.present) {
      map['severity'] = Variable<String>(severity.value);
    }
    if (origin.present) {
      map['origin'] = Variable<String>(origin.value);
    }
    if (message.present) {
      map['message'] = Variable<String>(message.value);
    }
    if (quote.present) {
      map['quote'] = Variable<String>(quote.value);
    }
    if (suggestion.present) {
      map['suggestion'] = Variable<String>(suggestion.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParagraphNotesCompanion(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('code: $code, ')
          ..write('severity: $severity, ')
          ..write('origin: $origin, ')
          ..write('message: $message, ')
          ..write('quote: $quote, ')
          ..write('suggestion: $suggestion, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTable extends Bookmarks
    with TableInfo<$BookmarksTable, BookmarkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<int> paragraphId = GeneratedColumn<int>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES paragraphs (id) ON DELETE CASCADE',
    ),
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
  List<GeneratedColumn> get $columns => [id, paragraphId, createdAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(
    Insertable<BookmarkRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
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
  BookmarkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_id'],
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
  $BookmarksTable createAlias(String alias) {
    return $BookmarksTable(attachedDatabase, alias);
  }
}

class BookmarkRow extends DataClass implements Insertable<BookmarkRow> {
  final int id;
  final int paragraphId;
  final DateTime createdAt;

  /// The row's id on every device, for sync. Filled when sync is installed.
  final String? uid;
  const BookmarkRow({
    required this.id,
    required this.paragraphId,
    required this.createdAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['paragraph_id'] = Variable<int>(paragraphId);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      id: Value(id),
      paragraphId: Value(paragraphId),
      createdAt: Value(createdAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory BookmarkRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkRow(
      id: serializer.fromJson<int>(json['id']),
      paragraphId: serializer.fromJson<int>(json['paragraphId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'paragraphId': serializer.toJson<int>(paragraphId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  BookmarkRow copyWith({
    int? id,
    int? paragraphId,
    DateTime? createdAt,
    Value<String?> uid = const Value.absent(),
  }) => BookmarkRow(
    id: id ?? this.id,
    paragraphId: paragraphId ?? this.paragraphId,
    createdAt: createdAt ?? this.createdAt,
    uid: uid.present ? uid.value : this.uid,
  );
  BookmarkRow copyWithCompanion(BookmarksCompanion data) {
    return BookmarkRow(
      id: data.id.present ? data.id.value : this.id,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkRow(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, paragraphId, createdAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkRow &&
          other.id == this.id &&
          other.paragraphId == this.paragraphId &&
          other.createdAt == this.createdAt &&
          other.uid == this.uid);
}

class BookmarksCompanion extends UpdateCompanion<BookmarkRow> {
  final Value<int> id;
  final Value<int> paragraphId;
  final Value<DateTime> createdAt;
  final Value<String?> uid;
  const BookmarksCompanion({
    this.id = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  BookmarksCompanion.insert({
    this.id = const Value.absent(),
    required int paragraphId,
    required DateTime createdAt,
    this.uid = const Value.absent(),
  }) : paragraphId = Value(paragraphId),
       createdAt = Value(createdAt);
  static Insertable<BookmarkRow> custom({
    Expression<int>? id,
    Expression<int>? paragraphId,
    Expression<DateTime>? createdAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (createdAt != null) 'created_at': createdAt,
      if (uid != null) 'uid': uid,
    });
  }

  BookmarksCompanion copyWith({
    Value<int>? id,
    Value<int>? paragraphId,
    Value<DateTime>? createdAt,
    Value<String?>? uid,
  }) {
    return BookmarksCompanion(
      id: id ?? this.id,
      paragraphId: paragraphId ?? this.paragraphId,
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
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<int>(paragraphId.value);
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
    return (StringBuffer('BookmarksCompanion(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('createdAt: $createdAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $SummaryLinesTable extends SummaryLines
    with TableInfo<$SummaryLinesTable, SummaryLineRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SummaryLinesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<int> paragraphId = GeneratedColumn<int>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES paragraphs (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _outdatedMeta = const VerificationMeta(
    'outdated',
  );
  @override
  late final GeneratedColumn<bool> outdated = GeneratedColumn<bool>(
    'outdated',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("outdated" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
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
  List<GeneratedColumn> get $columns => [id, paragraphId, body, outdated, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'summary_lines';
  @override
  VerificationContext validateIntegrity(
    Insertable<SummaryLineRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('outdated')) {
      context.handle(
        _outdatedMeta,
        outdated.isAcceptableOrUnknown(data['outdated']!, _outdatedMeta),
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
  SummaryLineRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SummaryLineRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}paragraph_id'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      outdated: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}outdated'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $SummaryLinesTable createAlias(String alias) {
    return $SummaryLinesTable(attachedDatabase, alias);
  }
}

class SummaryLineRow extends DataClass implements Insertable<SummaryLineRow> {
  final int id;
  final int paragraphId;

  /// The line, in the translation's language.
  final String body;

  /// Whether the translation near it was changed by hand since, so it may
  /// not be right any more.
  final bool outdated;

  /// The row's id on every device, for sync. Filled when sync is installed.
  final String? uid;
  const SummaryLineRow({
    required this.id,
    required this.paragraphId,
    required this.body,
    required this.outdated,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['paragraph_id'] = Variable<int>(paragraphId);
    map['body'] = Variable<String>(body);
    map['outdated'] = Variable<bool>(outdated);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  SummaryLinesCompanion toCompanion(bool nullToAbsent) {
    return SummaryLinesCompanion(
      id: Value(id),
      paragraphId: Value(paragraphId),
      body: Value(body),
      outdated: Value(outdated),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory SummaryLineRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SummaryLineRow(
      id: serializer.fromJson<int>(json['id']),
      paragraphId: serializer.fromJson<int>(json['paragraphId']),
      body: serializer.fromJson<String>(json['body']),
      outdated: serializer.fromJson<bool>(json['outdated']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'paragraphId': serializer.toJson<int>(paragraphId),
      'body': serializer.toJson<String>(body),
      'outdated': serializer.toJson<bool>(outdated),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  SummaryLineRow copyWith({
    int? id,
    int? paragraphId,
    String? body,
    bool? outdated,
    Value<String?> uid = const Value.absent(),
  }) => SummaryLineRow(
    id: id ?? this.id,
    paragraphId: paragraphId ?? this.paragraphId,
    body: body ?? this.body,
    outdated: outdated ?? this.outdated,
    uid: uid.present ? uid.value : this.uid,
  );
  SummaryLineRow copyWithCompanion(SummaryLinesCompanion data) {
    return SummaryLineRow(
      id: data.id.present ? data.id.value : this.id,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      body: data.body.present ? data.body.value : this.body,
      outdated: data.outdated.present ? data.outdated.value : this.outdated,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SummaryLineRow(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('body: $body, ')
          ..write('outdated: $outdated, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, paragraphId, body, outdated, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SummaryLineRow &&
          other.id == this.id &&
          other.paragraphId == this.paragraphId &&
          other.body == this.body &&
          other.outdated == this.outdated &&
          other.uid == this.uid);
}

class SummaryLinesCompanion extends UpdateCompanion<SummaryLineRow> {
  final Value<int> id;
  final Value<int> paragraphId;
  final Value<String> body;
  final Value<bool> outdated;
  final Value<String?> uid;
  const SummaryLinesCompanion({
    this.id = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.body = const Value.absent(),
    this.outdated = const Value.absent(),
    this.uid = const Value.absent(),
  });
  SummaryLinesCompanion.insert({
    this.id = const Value.absent(),
    required int paragraphId,
    required String body,
    this.outdated = const Value.absent(),
    this.uid = const Value.absent(),
  }) : paragraphId = Value(paragraphId),
       body = Value(body);
  static Insertable<SummaryLineRow> custom({
    Expression<int>? id,
    Expression<int>? paragraphId,
    Expression<String>? body,
    Expression<bool>? outdated,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (body != null) 'body': body,
      if (outdated != null) 'outdated': outdated,
      if (uid != null) 'uid': uid,
    });
  }

  SummaryLinesCompanion copyWith({
    Value<int>? id,
    Value<int>? paragraphId,
    Value<String>? body,
    Value<bool>? outdated,
    Value<String?>? uid,
  }) {
    return SummaryLinesCompanion(
      id: id ?? this.id,
      paragraphId: paragraphId ?? this.paragraphId,
      body: body ?? this.body,
      outdated: outdated ?? this.outdated,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<int>(paragraphId.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (outdated.present) {
      map['outdated'] = Variable<bool>(outdated.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SummaryLinesCompanion(')
          ..write('id: $id, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('body: $body, ')
          ..write('outdated: $outdated, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $TranslationEditsTable extends TranslationEdits
    with TableInfo<$TranslationEditsTable, TranslationEditRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TranslationEditsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _turnIdMeta = const VerificationMeta('turnId');
  @override
  late final GeneratedColumn<String> turnId = GeneratedColumn<String>(
    'turn_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _changesMeta = const VerificationMeta(
    'changes',
  );
  @override
  late final GeneratedColumn<String> changes = GeneratedColumn<String>(
    'changes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<DateTime> at = GeneratedColumn<DateTime>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    description,
    turnId,
    changes,
    at,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'translation_edits';
  @override
  VerificationContext validateIntegrity(
    Insertable<TranslationEditRow> instance, {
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
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_descriptionMeta);
    }
    if (data.containsKey('turn_id')) {
      context.handle(
        _turnIdMeta,
        turnId.isAcceptableOrUnknown(data['turn_id']!, _turnIdMeta),
      );
    }
    if (data.containsKey('changes')) {
      context.handle(
        _changesMeta,
        changes.isAcceptableOrUnknown(data['changes']!, _changesMeta),
      );
    } else if (isInserting) {
      context.missing(_changesMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TranslationEditRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TranslationEditRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      turnId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}turn_id'],
      ),
      changes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}changes'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}at'],
      )!,
    );
  }

  @override
  $TranslationEditsTable createAlias(String alias) {
    return $TranslationEditsTable(attachedDatabase, alias);
  }
}

class TranslationEditRow extends DataClass
    implements Insertable<TranslationEditRow> {
  final int id;
  final String bookId;

  /// What was done, as the undo button says it.
  final String description;

  /// The assistant's answer that made the change, so all of it can be
  /// undone together.
  final String? turnId;

  /// The rows changed: JSON, see `TranslationEdit`.
  final String changes;
  final DateTime at;
  const TranslationEditRow({
    required this.id,
    required this.bookId,
    required this.description,
    this.turnId,
    required this.changes,
    required this.at,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<String>(bookId);
    map['description'] = Variable<String>(description);
    if (!nullToAbsent || turnId != null) {
      map['turn_id'] = Variable<String>(turnId);
    }
    map['changes'] = Variable<String>(changes);
    map['at'] = Variable<DateTime>(at);
    return map;
  }

  TranslationEditsCompanion toCompanion(bool nullToAbsent) {
    return TranslationEditsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      description: Value(description),
      turnId: turnId == null && nullToAbsent
          ? const Value.absent()
          : Value(turnId),
      changes: Value(changes),
      at: Value(at),
    );
  }

  factory TranslationEditRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TranslationEditRow(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      description: serializer.fromJson<String>(json['description']),
      turnId: serializer.fromJson<String?>(json['turnId']),
      changes: serializer.fromJson<String>(json['changes']),
      at: serializer.fromJson<DateTime>(json['at']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<String>(bookId),
      'description': serializer.toJson<String>(description),
      'turnId': serializer.toJson<String?>(turnId),
      'changes': serializer.toJson<String>(changes),
      'at': serializer.toJson<DateTime>(at),
    };
  }

  TranslationEditRow copyWith({
    int? id,
    String? bookId,
    String? description,
    Value<String?> turnId = const Value.absent(),
    String? changes,
    DateTime? at,
  }) => TranslationEditRow(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    description: description ?? this.description,
    turnId: turnId.present ? turnId.value : this.turnId,
    changes: changes ?? this.changes,
    at: at ?? this.at,
  );
  TranslationEditRow copyWithCompanion(TranslationEditsCompanion data) {
    return TranslationEditRow(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      description: data.description.present
          ? data.description.value
          : this.description,
      turnId: data.turnId.present ? data.turnId.value : this.turnId,
      changes: data.changes.present ? data.changes.value : this.changes,
      at: data.at.present ? data.at.value : this.at,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TranslationEditRow(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('description: $description, ')
          ..write('turnId: $turnId, ')
          ..write('changes: $changes, ')
          ..write('at: $at')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, description, turnId, changes, at);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TranslationEditRow &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.description == this.description &&
          other.turnId == this.turnId &&
          other.changes == this.changes &&
          other.at == this.at);
}

class TranslationEditsCompanion extends UpdateCompanion<TranslationEditRow> {
  final Value<int> id;
  final Value<String> bookId;
  final Value<String> description;
  final Value<String?> turnId;
  final Value<String> changes;
  final Value<DateTime> at;
  const TranslationEditsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.description = const Value.absent(),
    this.turnId = const Value.absent(),
    this.changes = const Value.absent(),
    this.at = const Value.absent(),
  });
  TranslationEditsCompanion.insert({
    this.id = const Value.absent(),
    required String bookId,
    required String description,
    this.turnId = const Value.absent(),
    required String changes,
    required DateTime at,
  }) : bookId = Value(bookId),
       description = Value(description),
       changes = Value(changes),
       at = Value(at);
  static Insertable<TranslationEditRow> custom({
    Expression<int>? id,
    Expression<String>? bookId,
    Expression<String>? description,
    Expression<String>? turnId,
    Expression<String>? changes,
    Expression<DateTime>? at,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (description != null) 'description': description,
      if (turnId != null) 'turn_id': turnId,
      if (changes != null) 'changes': changes,
      if (at != null) 'at': at,
    });
  }

  TranslationEditsCompanion copyWith({
    Value<int>? id,
    Value<String>? bookId,
    Value<String>? description,
    Value<String?>? turnId,
    Value<String>? changes,
    Value<DateTime>? at,
  }) {
    return TranslationEditsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      description: description ?? this.description,
      turnId: turnId ?? this.turnId,
      changes: changes ?? this.changes,
      at: at ?? this.at,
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
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (turnId.present) {
      map['turn_id'] = Variable<String>(turnId.value);
    }
    if (changes.present) {
      map['changes'] = Variable<String>(changes.value);
    }
    if (at.present) {
      map['at'] = Variable<DateTime>(at.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TranslationEditsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('description: $description, ')
          ..write('turnId: $turnId, ')
          ..write('changes: $changes, ')
          ..write('at: $at')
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

  /// Only one session of a kind is active per book. The assistant's newest
  /// chats are kept, closed, and can be opened again; the translator's are
  /// deleted.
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
  static const VerificationMeta _honorificsMeta = const VerificationMeta(
    'honorifics',
  );
  @override
  late final GeneratedColumn<String> honorifics = GeneratedColumn<String>(
    'honorifics',
    aliasedName,
    true,
    type: DriftSqlType.string,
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
  List<GeneratedColumn> get $columns => [id, name, createdAt, honorifics, uid];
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
    if (data.containsKey('honorifics')) {
      context.handle(
        _honorificsMeta,
        honorifics.isAcceptableOrUnknown(data['honorifics']!, _honorificsMeta),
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
      honorifics: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}honorifics'],
      ),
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

  /// What its translations do with -san, -nim and the like: `keep` or
  /// `drop` (see `Honorifics`). Null goes by the choice in Settings.
  final String? honorifics;

  /// The row's id on every device, for sync (`drift_row_sync`). Filled
  /// when sync is installed; null until then.
  final String? uid;
  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    this.honorifics,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || honorifics != null) {
      map['honorifics'] = Variable<String>(honorifics);
    }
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
      honorifics: honorifics == null && nullToAbsent
          ? const Value.absent()
          : Value(honorifics),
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
      honorifics: serializer.fromJson<String?>(json['honorifics']),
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
      'honorifics': serializer.toJson<String?>(honorifics),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  Project copyWith({
    int? id,
    String? name,
    DateTime? createdAt,
    Value<String?> honorifics = const Value.absent(),
    Value<String?> uid = const Value.absent(),
  }) => Project(
    id: id ?? this.id,
    name: name ?? this.name,
    createdAt: createdAt ?? this.createdAt,
    honorifics: honorifics.present ? honorifics.value : this.honorifics,
    uid: uid.present ? uid.value : this.uid,
  );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      honorifics: data.honorifics.present
          ? data.honorifics.value
          : this.honorifics,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt, ')
          ..write('honorifics: $honorifics, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, createdAt, honorifics, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.name == this.name &&
          other.createdAt == this.createdAt &&
          other.honorifics == this.honorifics &&
          other.uid == this.uid);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<int> id;
  final Value<String> name;
  final Value<DateTime> createdAt;
  final Value<String?> honorifics;
  final Value<String?> uid;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.honorifics = const Value.absent(),
    this.uid = const Value.absent(),
  });
  ProjectsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required DateTime createdAt,
    this.honorifics = const Value.absent(),
    this.uid = const Value.absent(),
  }) : name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<Project> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
    Expression<String>? honorifics,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
      if (honorifics != null) 'honorifics': honorifics,
      if (uid != null) 'uid': uid,
    });
  }

  ProjectsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<DateTime>? createdAt,
    Value<String?>? honorifics,
    Value<String?>? uid,
  }) {
    return ProjectsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      honorifics: honorifics ?? this.honorifics,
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
    if (honorifics.present) {
      map['honorifics'] = Variable<String>(honorifics.value);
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
          ..write('honorifics: $honorifics, ')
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

class $WordReadingEntriesTable extends WordReadingEntries
    with TableInfo<$WordReadingEntriesTable, WordReadingData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WordReadingEntriesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'word',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _symbolsMeta = const VerificationMeta(
    'symbols',
  );
  @override
  late final GeneratedColumn<String> symbols = GeneratedColumn<String>(
    'symbols',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _respellingMeta = const VerificationMeta(
    'respelling',
  );
  @override
  late final GeneratedColumn<String> respelling = GeneratedColumn<String>(
    'respelling',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
    projectId,
    word,
    symbols,
    respelling,
    updatedAt,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'word_readings';
  @override
  VerificationContext validateIntegrity(
    Insertable<WordReadingData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('word')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['word']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('symbols')) {
      context.handle(
        _symbolsMeta,
        symbols.isAcceptableOrUnknown(data['symbols']!, _symbolsMeta),
      );
    } else if (isInserting) {
      context.missing(_symbolsMeta);
    }
    if (data.containsKey('respelling')) {
      context.handle(
        _respellingMeta,
        respelling.isAcceptableOrUnknown(data['respelling']!, _respellingMeta),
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
  WordReadingData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WordReadingData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}project_id'],
      )!,
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word'],
      )!,
      symbols: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}symbols'],
      )!,
      respelling: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}respelling'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $WordReadingEntriesTable createAlias(String alias) {
    return $WordReadingEntriesTable(attachedDatabase, alias);
  }
}

class WordReadingData extends DataClass implements Insertable<WordReadingData> {
  final int id;
  final int projectId;
  final String word;

  /// The sound symbols an earlier voice needed, from the AI. Empty for what is
  /// saved now.
  final String symbols;

  /// What the user wrote for it, such as `shee-roh-gah-nay`. Null for one
  /// that only has [symbols], which isn't used.
  final String? respelling;
  final DateTime updatedAt;

  /// The row's id on every device, for sync (`drift_row_sync`).
  final String? uid;
  const WordReadingData({
    required this.id,
    required this.projectId,
    required this.word,
    required this.symbols,
    this.respelling,
    required this.updatedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['project_id'] = Variable<int>(projectId);
    map['word'] = Variable<String>(word);
    map['symbols'] = Variable<String>(symbols);
    if (!nullToAbsent || respelling != null) {
      map['respelling'] = Variable<String>(respelling);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  WordReadingEntriesCompanion toCompanion(bool nullToAbsent) {
    return WordReadingEntriesCompanion(
      id: Value(id),
      projectId: Value(projectId),
      word: Value(word),
      symbols: Value(symbols),
      respelling: respelling == null && nullToAbsent
          ? const Value.absent()
          : Value(respelling),
      updatedAt: Value(updatedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory WordReadingData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WordReadingData(
      id: serializer.fromJson<int>(json['id']),
      projectId: serializer.fromJson<int>(json['projectId']),
      word: serializer.fromJson<String>(json['word']),
      symbols: serializer.fromJson<String>(json['symbols']),
      respelling: serializer.fromJson<String?>(json['respelling']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'projectId': serializer.toJson<int>(projectId),
      'word': serializer.toJson<String>(word),
      'symbols': serializer.toJson<String>(symbols),
      'respelling': serializer.toJson<String?>(respelling),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  WordReadingData copyWith({
    int? id,
    int? projectId,
    String? word,
    String? symbols,
    Value<String?> respelling = const Value.absent(),
    DateTime? updatedAt,
    Value<String?> uid = const Value.absent(),
  }) => WordReadingData(
    id: id ?? this.id,
    projectId: projectId ?? this.projectId,
    word: word ?? this.word,
    symbols: symbols ?? this.symbols,
    respelling: respelling.present ? respelling.value : this.respelling,
    updatedAt: updatedAt ?? this.updatedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  WordReadingData copyWithCompanion(WordReadingEntriesCompanion data) {
    return WordReadingData(
      id: data.id.present ? data.id.value : this.id,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      word: data.word.present ? data.word.value : this.word,
      symbols: data.symbols.present ? data.symbols.value : this.symbols,
      respelling: data.respelling.present
          ? data.respelling.value
          : this.respelling,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WordReadingData(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('word: $word, ')
          ..write('symbols: $symbols, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, projectId, word, symbols, respelling, updatedAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WordReadingData &&
          other.id == this.id &&
          other.projectId == this.projectId &&
          other.word == this.word &&
          other.symbols == this.symbols &&
          other.respelling == this.respelling &&
          other.updatedAt == this.updatedAt &&
          other.uid == this.uid);
}

class WordReadingEntriesCompanion extends UpdateCompanion<WordReadingData> {
  final Value<int> id;
  final Value<int> projectId;
  final Value<String> word;
  final Value<String> symbols;
  final Value<String?> respelling;
  final Value<DateTime> updatedAt;
  final Value<String?> uid;
  const WordReadingEntriesCompanion({
    this.id = const Value.absent(),
    this.projectId = const Value.absent(),
    this.word = const Value.absent(),
    this.symbols = const Value.absent(),
    this.respelling = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  WordReadingEntriesCompanion.insert({
    this.id = const Value.absent(),
    required int projectId,
    required String word,
    required String symbols,
    this.respelling = const Value.absent(),
    required DateTime updatedAt,
    this.uid = const Value.absent(),
  }) : projectId = Value(projectId),
       word = Value(word),
       symbols = Value(symbols),
       updatedAt = Value(updatedAt);
  static Insertable<WordReadingData> custom({
    Expression<int>? id,
    Expression<int>? projectId,
    Expression<String>? word,
    Expression<String>? symbols,
    Expression<String>? respelling,
    Expression<DateTime>? updatedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (projectId != null) 'project_id': projectId,
      if (word != null) 'word': word,
      if (symbols != null) 'symbols': symbols,
      if (respelling != null) 'respelling': respelling,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (uid != null) 'uid': uid,
    });
  }

  WordReadingEntriesCompanion copyWith({
    Value<int>? id,
    Value<int>? projectId,
    Value<String>? word,
    Value<String>? symbols,
    Value<String?>? respelling,
    Value<DateTime>? updatedAt,
    Value<String?>? uid,
  }) {
    return WordReadingEntriesCompanion(
      id: id ?? this.id,
      projectId: projectId ?? this.projectId,
      word: word ?? this.word,
      symbols: symbols ?? this.symbols,
      respelling: respelling ?? this.respelling,
      updatedAt: updatedAt ?? this.updatedAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (word.present) {
      map['word'] = Variable<String>(word.value);
    }
    if (symbols.present) {
      map['symbols'] = Variable<String>(symbols.value);
    }
    if (respelling.present) {
      map['respelling'] = Variable<String>(respelling.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WordReadingEntriesCompanion(')
          ..write('id: $id, ')
          ..write('projectId: $projectId, ')
          ..write('word: $word, ')
          ..write('symbols: $symbols, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $CommonReadingsTable extends CommonReadings
    with TableInfo<$CommonReadingsTable, CommonReadingData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CommonReadingsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'word',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _respellingMeta = const VerificationMeta(
    'respelling',
  );
  @override
  late final GeneratedColumn<String> respelling = GeneratedColumn<String>(
    'respelling',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  List<GeneratedColumn> get $columns => [id, word, respelling, updatedAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'common_readings';
  @override
  VerificationContext validateIntegrity(
    Insertable<CommonReadingData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('word')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['word']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('respelling')) {
      context.handle(
        _respellingMeta,
        respelling.isAcceptableOrUnknown(data['respelling']!, _respellingMeta),
      );
    } else if (isInserting) {
      context.missing(_respellingMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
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
  CommonReadingData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CommonReadingData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word'],
      )!,
      respelling: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}respelling'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $CommonReadingsTable createAlias(String alias) {
    return $CommonReadingsTable(attachedDatabase, alias);
  }
}

class CommonReadingData extends DataClass
    implements Insertable<CommonReadingData> {
  final int id;
  final String word;
  final String respelling;
  final DateTime updatedAt;

  /// The row's id on every device, for sync (`drift_row_sync`).
  final String? uid;
  const CommonReadingData({
    required this.id,
    required this.word,
    required this.respelling,
    required this.updatedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['word'] = Variable<String>(word);
    map['respelling'] = Variable<String>(respelling);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  CommonReadingsCompanion toCompanion(bool nullToAbsent) {
    return CommonReadingsCompanion(
      id: Value(id),
      word: Value(word),
      respelling: Value(respelling),
      updatedAt: Value(updatedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory CommonReadingData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CommonReadingData(
      id: serializer.fromJson<int>(json['id']),
      word: serializer.fromJson<String>(json['word']),
      respelling: serializer.fromJson<String>(json['respelling']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'word': serializer.toJson<String>(word),
      'respelling': serializer.toJson<String>(respelling),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  CommonReadingData copyWith({
    int? id,
    String? word,
    String? respelling,
    DateTime? updatedAt,
    Value<String?> uid = const Value.absent(),
  }) => CommonReadingData(
    id: id ?? this.id,
    word: word ?? this.word,
    respelling: respelling ?? this.respelling,
    updatedAt: updatedAt ?? this.updatedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  CommonReadingData copyWithCompanion(CommonReadingsCompanion data) {
    return CommonReadingData(
      id: data.id.present ? data.id.value : this.id,
      word: data.word.present ? data.word.value : this.word,
      respelling: data.respelling.present
          ? data.respelling.value
          : this.respelling,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CommonReadingData(')
          ..write('id: $id, ')
          ..write('word: $word, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, word, respelling, updatedAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CommonReadingData &&
          other.id == this.id &&
          other.word == this.word &&
          other.respelling == this.respelling &&
          other.updatedAt == this.updatedAt &&
          other.uid == this.uid);
}

class CommonReadingsCompanion extends UpdateCompanion<CommonReadingData> {
  final Value<int> id;
  final Value<String> word;
  final Value<String> respelling;
  final Value<DateTime> updatedAt;
  final Value<String?> uid;
  const CommonReadingsCompanion({
    this.id = const Value.absent(),
    this.word = const Value.absent(),
    this.respelling = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  CommonReadingsCompanion.insert({
    this.id = const Value.absent(),
    required String word,
    required String respelling,
    required DateTime updatedAt,
    this.uid = const Value.absent(),
  }) : word = Value(word),
       respelling = Value(respelling),
       updatedAt = Value(updatedAt);
  static Insertable<CommonReadingData> custom({
    Expression<int>? id,
    Expression<String>? word,
    Expression<String>? respelling,
    Expression<DateTime>? updatedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (word != null) 'word': word,
      if (respelling != null) 'respelling': respelling,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (uid != null) 'uid': uid,
    });
  }

  CommonReadingsCompanion copyWith({
    Value<int>? id,
    Value<String>? word,
    Value<String>? respelling,
    Value<DateTime>? updatedAt,
    Value<String?>? uid,
  }) {
    return CommonReadingsCompanion(
      id: id ?? this.id,
      word: word ?? this.word,
      respelling: respelling ?? this.respelling,
      updatedAt: updatedAt ?? this.updatedAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (word.present) {
      map['word'] = Variable<String>(word.value);
    }
    if (respelling.present) {
      map['respelling'] = Variable<String>(respelling.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CommonReadingsCompanion(')
          ..write('id: $id, ')
          ..write('word: $word, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $FavoriteVoicesTable extends FavoriteVoices
    with TableInfo<$FavoriteVoicesTable, FavoriteVoiceData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FavoriteVoicesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _voiceMeta = const VerificationMeta('voice');
  @override
  late final GeneratedColumn<String> voice = GeneratedColumn<String>(
    'voice',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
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
  List<GeneratedColumn> get $columns => [id, voice, addedAt, uid];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'favorite_voices';
  @override
  VerificationContext validateIntegrity(
    Insertable<FavoriteVoiceData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('voice')) {
      context.handle(
        _voiceMeta,
        voice.isAcceptableOrUnknown(data['voice']!, _voiceMeta),
      );
    } else if (isInserting) {
      context.missing(_voiceMeta);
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
  FavoriteVoiceData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FavoriteVoiceData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      voice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}voice'],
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
  $FavoriteVoicesTable createAlias(String alias) {
    return $FavoriteVoicesTable(attachedDatabase, alias);
  }
}

class FavoriteVoiceData extends DataClass
    implements Insertable<FavoriteVoiceData> {
  final int id;

  /// The voice's id, whoever makes it.
  final String voice;
  final DateTime addedAt;

  /// The row's id on every device, for sync (`drift_row_sync`).
  final String? uid;
  const FavoriteVoiceData({
    required this.id,
    required this.voice,
    required this.addedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['voice'] = Variable<String>(voice);
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  FavoriteVoicesCompanion toCompanion(bool nullToAbsent) {
    return FavoriteVoicesCompanion(
      id: Value(id),
      voice: Value(voice),
      addedAt: Value(addedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory FavoriteVoiceData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FavoriteVoiceData(
      id: serializer.fromJson<int>(json['id']),
      voice: serializer.fromJson<String>(json['voice']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'voice': serializer.toJson<String>(voice),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  FavoriteVoiceData copyWith({
    int? id,
    String? voice,
    DateTime? addedAt,
    Value<String?> uid = const Value.absent(),
  }) => FavoriteVoiceData(
    id: id ?? this.id,
    voice: voice ?? this.voice,
    addedAt: addedAt ?? this.addedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  FavoriteVoiceData copyWithCompanion(FavoriteVoicesCompanion data) {
    return FavoriteVoiceData(
      id: data.id.present ? data.id.value : this.id,
      voice: data.voice.present ? data.voice.value : this.voice,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FavoriteVoiceData(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, voice, addedAt, uid);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FavoriteVoiceData &&
          other.id == this.id &&
          other.voice == this.voice &&
          other.addedAt == this.addedAt &&
          other.uid == this.uid);
}

class FavoriteVoicesCompanion extends UpdateCompanion<FavoriteVoiceData> {
  final Value<int> id;
  final Value<String> voice;
  final Value<DateTime> addedAt;
  final Value<String?> uid;
  const FavoriteVoicesCompanion({
    this.id = const Value.absent(),
    this.voice = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  FavoriteVoicesCompanion.insert({
    this.id = const Value.absent(),
    required String voice,
    required DateTime addedAt,
    this.uid = const Value.absent(),
  }) : voice = Value(voice),
       addedAt = Value(addedAt);
  static Insertable<FavoriteVoiceData> custom({
    Expression<int>? id,
    Expression<String>? voice,
    Expression<DateTime>? addedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (voice != null) 'voice': voice,
      if (addedAt != null) 'added_at': addedAt,
      if (uid != null) 'uid': uid,
    });
  }

  FavoriteVoicesCompanion copyWith({
    Value<int>? id,
    Value<String>? voice,
    Value<DateTime>? addedAt,
    Value<String?>? uid,
  }) {
    return FavoriteVoicesCompanion(
      id: id ?? this.id,
      voice: voice ?? this.voice,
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
    if (voice.present) {
      map['voice'] = Variable<String>(voice.value);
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
    return (StringBuffer('FavoriteVoicesCompanion(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $CopiedVoicesTable extends CopiedVoices
    with TableInfo<$CopiedVoicesTable, CopiedVoiceData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CopiedVoicesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _voiceMeta = const VerificationMeta('voice');
  @override
  late final GeneratedColumn<String> voice = GeneratedColumn<String>(
    'voice',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _modelMeta = const VerificationMeta('model');
  @override
  late final GeneratedColumn<String> model = GeneratedColumn<String>(
    'model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _heardMeta = const VerificationMeta('heard');
  @override
  late final GeneratedColumn<Uint8List> heard = GeneratedColumn<Uint8List>(
    'heard',
    aliasedName,
    false,
    type: DriftSqlType.blob,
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
  List<GeneratedColumn> get $columns => [
    id,
    voice,
    model,
    name,
    heard,
    addedAt,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'copied_voices';
  @override
  VerificationContext validateIntegrity(
    Insertable<CopiedVoiceData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('voice')) {
      context.handle(
        _voiceMeta,
        voice.isAcceptableOrUnknown(data['voice']!, _voiceMeta),
      );
    } else if (isInserting) {
      context.missing(_voiceMeta);
    }
    if (data.containsKey('model')) {
      context.handle(
        _modelMeta,
        model.isAcceptableOrUnknown(data['model']!, _modelMeta),
      );
    } else if (isInserting) {
      context.missing(_modelMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('heard')) {
      context.handle(
        _heardMeta,
        heard.isAcceptableOrUnknown(data['heard']!, _heardMeta),
      );
    } else if (isInserting) {
      context.missing(_heardMeta);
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
  CopiedVoiceData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CopiedVoiceData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      voice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}voice'],
      )!,
      model: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      heard: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}heard'],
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
  $CopiedVoicesTable createAlias(String alias) {
    return $CopiedVoicesTable(attachedDatabase, alias);
  }
}

class CopiedVoiceData extends DataClass implements Insertable<CopiedVoiceData> {
  final int id;

  /// The voice's id, the same on every device.
  final String voice;

  /// The id of the model that reads with it, such as `pocket`.
  final String model;
  final String name;

  /// What was heard, at most 0.3 MB.
  final Uint8List heard;
  final DateTime addedAt;

  /// The row's id on every device, for sync (`drift_row_sync`).
  final String? uid;
  const CopiedVoiceData({
    required this.id,
    required this.voice,
    required this.model,
    required this.name,
    required this.heard,
    required this.addedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['voice'] = Variable<String>(voice);
    map['model'] = Variable<String>(model);
    map['name'] = Variable<String>(name);
    map['heard'] = Variable<Uint8List>(heard);
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  CopiedVoicesCompanion toCompanion(bool nullToAbsent) {
    return CopiedVoicesCompanion(
      id: Value(id),
      voice: Value(voice),
      model: Value(model),
      name: Value(name),
      heard: Value(heard),
      addedAt: Value(addedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory CopiedVoiceData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CopiedVoiceData(
      id: serializer.fromJson<int>(json['id']),
      voice: serializer.fromJson<String>(json['voice']),
      model: serializer.fromJson<String>(json['model']),
      name: serializer.fromJson<String>(json['name']),
      heard: serializer.fromJson<Uint8List>(json['heard']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'voice': serializer.toJson<String>(voice),
      'model': serializer.toJson<String>(model),
      'name': serializer.toJson<String>(name),
      'heard': serializer.toJson<Uint8List>(heard),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  CopiedVoiceData copyWith({
    int? id,
    String? voice,
    String? model,
    String? name,
    Uint8List? heard,
    DateTime? addedAt,
    Value<String?> uid = const Value.absent(),
  }) => CopiedVoiceData(
    id: id ?? this.id,
    voice: voice ?? this.voice,
    model: model ?? this.model,
    name: name ?? this.name,
    heard: heard ?? this.heard,
    addedAt: addedAt ?? this.addedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  CopiedVoiceData copyWithCompanion(CopiedVoicesCompanion data) {
    return CopiedVoiceData(
      id: data.id.present ? data.id.value : this.id,
      voice: data.voice.present ? data.voice.value : this.voice,
      model: data.model.present ? data.model.value : this.model,
      name: data.name.present ? data.name.value : this.name,
      heard: data.heard.present ? data.heard.value : this.heard,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CopiedVoiceData(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('model: $model, ')
          ..write('name: $name, ')
          ..write('heard: $heard, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    voice,
    model,
    name,
    $driftBlobEquality.hash(heard),
    addedAt,
    uid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CopiedVoiceData &&
          other.id == this.id &&
          other.voice == this.voice &&
          other.model == this.model &&
          other.name == this.name &&
          $driftBlobEquality.equals(other.heard, this.heard) &&
          other.addedAt == this.addedAt &&
          other.uid == this.uid);
}

class CopiedVoicesCompanion extends UpdateCompanion<CopiedVoiceData> {
  final Value<int> id;
  final Value<String> voice;
  final Value<String> model;
  final Value<String> name;
  final Value<Uint8List> heard;
  final Value<DateTime> addedAt;
  final Value<String?> uid;
  const CopiedVoicesCompanion({
    this.id = const Value.absent(),
    this.voice = const Value.absent(),
    this.model = const Value.absent(),
    this.name = const Value.absent(),
    this.heard = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  CopiedVoicesCompanion.insert({
    this.id = const Value.absent(),
    required String voice,
    required String model,
    required String name,
    required Uint8List heard,
    required DateTime addedAt,
    this.uid = const Value.absent(),
  }) : voice = Value(voice),
       model = Value(model),
       name = Value(name),
       heard = Value(heard),
       addedAt = Value(addedAt);
  static Insertable<CopiedVoiceData> custom({
    Expression<int>? id,
    Expression<String>? voice,
    Expression<String>? model,
    Expression<String>? name,
    Expression<Uint8List>? heard,
    Expression<DateTime>? addedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (voice != null) 'voice': voice,
      if (model != null) 'model': model,
      if (name != null) 'name': name,
      if (heard != null) 'heard': heard,
      if (addedAt != null) 'added_at': addedAt,
      if (uid != null) 'uid': uid,
    });
  }

  CopiedVoicesCompanion copyWith({
    Value<int>? id,
    Value<String>? voice,
    Value<String>? model,
    Value<String>? name,
    Value<Uint8List>? heard,
    Value<DateTime>? addedAt,
    Value<String?>? uid,
  }) {
    return CopiedVoicesCompanion(
      id: id ?? this.id,
      voice: voice ?? this.voice,
      model: model ?? this.model,
      name: name ?? this.name,
      heard: heard ?? this.heard,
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
    if (voice.present) {
      map['voice'] = Variable<String>(voice.value);
    }
    if (model.present) {
      map['model'] = Variable<String>(model.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (heard.present) {
      map['heard'] = Variable<Uint8List>(heard.value);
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
    return (StringBuffer('CopiedVoicesCompanion(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('model: $model, ')
          ..write('name: $name, ')
          ..write('heard: $heard, ')
          ..write('addedAt: $addedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }
}

class $VoiceReadingsTable extends VoiceReadings
    with TableInfo<$VoiceReadingsTable, VoiceReadingData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VoiceReadingsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _voiceMeta = const VerificationMeta('voice');
  @override
  late final GeneratedColumn<String> voice = GeneratedColumn<String>(
    'voice',
    aliasedName,
    false,
    type: DriftSqlType.string,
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
  static const VerificationMeta _everywhereMeta = const VerificationMeta(
    'everywhere',
  );
  @override
  late final GeneratedColumn<bool> everywhere = GeneratedColumn<bool>(
    'everywhere',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("everywhere" IN (0, 1))',
    ),
  );
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'word',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _respellingMeta = const VerificationMeta(
    'respelling',
  );
  @override
  late final GeneratedColumn<String> respelling = GeneratedColumn<String>(
    'respelling',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
    voice,
    projectId,
    everywhere,
    word,
    respelling,
    updatedAt,
    uid,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'voice_readings';
  @override
  VerificationContext validateIntegrity(
    Insertable<VoiceReadingData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('voice')) {
      context.handle(
        _voiceMeta,
        voice.isAcceptableOrUnknown(data['voice']!, _voiceMeta),
      );
    } else if (isInserting) {
      context.missing(_voiceMeta);
    }
    if (data.containsKey('project_id')) {
      context.handle(
        _projectIdMeta,
        projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta),
      );
    }
    if (data.containsKey('everywhere')) {
      context.handle(
        _everywhereMeta,
        everywhere.isAcceptableOrUnknown(data['everywhere']!, _everywhereMeta),
      );
    } else if (isInserting) {
      context.missing(_everywhereMeta);
    }
    if (data.containsKey('word')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['word']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('respelling')) {
      context.handle(
        _respellingMeta,
        respelling.isAcceptableOrUnknown(data['respelling']!, _respellingMeta),
      );
    } else if (isInserting) {
      context.missing(_respellingMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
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
  VoiceReadingData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VoiceReadingData(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      voice: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}voice'],
      )!,
      projectId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}project_id'],
      ),
      everywhere: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}everywhere'],
      )!,
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word'],
      )!,
      respelling: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}respelling'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}uid'],
      ),
    );
  }

  @override
  $VoiceReadingsTable createAlias(String alias) {
    return $VoiceReadingsTable(attachedDatabase, alias);
  }
}

class VoiceReadingData extends DataClass
    implements Insertable<VoiceReadingData> {
  final int id;

  /// The id of the model that makes the voice, such as `pocket`.
  final String voice;

  /// The series it is for. Null for one that is [everywhere], and for one
  /// whose series isn't on this device, which isn't used.
  final int? projectId;

  /// Whether it is for every book.
  final bool everywhere;
  final String word;
  final String respelling;
  final DateTime updatedAt;

  /// The row's id on every device, for sync (`drift_row_sync`).
  final String? uid;
  const VoiceReadingData({
    required this.id,
    required this.voice,
    this.projectId,
    required this.everywhere,
    required this.word,
    required this.respelling,
    required this.updatedAt,
    this.uid,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['voice'] = Variable<String>(voice);
    if (!nullToAbsent || projectId != null) {
      map['project_id'] = Variable<int>(projectId);
    }
    map['everywhere'] = Variable<bool>(everywhere);
    map['word'] = Variable<String>(word);
    map['respelling'] = Variable<String>(respelling);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || uid != null) {
      map['uid'] = Variable<String>(uid);
    }
    return map;
  }

  VoiceReadingsCompanion toCompanion(bool nullToAbsent) {
    return VoiceReadingsCompanion(
      id: Value(id),
      voice: Value(voice),
      projectId: projectId == null && nullToAbsent
          ? const Value.absent()
          : Value(projectId),
      everywhere: Value(everywhere),
      word: Value(word),
      respelling: Value(respelling),
      updatedAt: Value(updatedAt),
      uid: uid == null && nullToAbsent ? const Value.absent() : Value(uid),
    );
  }

  factory VoiceReadingData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VoiceReadingData(
      id: serializer.fromJson<int>(json['id']),
      voice: serializer.fromJson<String>(json['voice']),
      projectId: serializer.fromJson<int?>(json['projectId']),
      everywhere: serializer.fromJson<bool>(json['everywhere']),
      word: serializer.fromJson<String>(json['word']),
      respelling: serializer.fromJson<String>(json['respelling']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      uid: serializer.fromJson<String?>(json['uid']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'voice': serializer.toJson<String>(voice),
      'projectId': serializer.toJson<int?>(projectId),
      'everywhere': serializer.toJson<bool>(everywhere),
      'word': serializer.toJson<String>(word),
      'respelling': serializer.toJson<String>(respelling),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'uid': serializer.toJson<String?>(uid),
    };
  }

  VoiceReadingData copyWith({
    int? id,
    String? voice,
    Value<int?> projectId = const Value.absent(),
    bool? everywhere,
    String? word,
    String? respelling,
    DateTime? updatedAt,
    Value<String?> uid = const Value.absent(),
  }) => VoiceReadingData(
    id: id ?? this.id,
    voice: voice ?? this.voice,
    projectId: projectId.present ? projectId.value : this.projectId,
    everywhere: everywhere ?? this.everywhere,
    word: word ?? this.word,
    respelling: respelling ?? this.respelling,
    updatedAt: updatedAt ?? this.updatedAt,
    uid: uid.present ? uid.value : this.uid,
  );
  VoiceReadingData copyWithCompanion(VoiceReadingsCompanion data) {
    return VoiceReadingData(
      id: data.id.present ? data.id.value : this.id,
      voice: data.voice.present ? data.voice.value : this.voice,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      everywhere: data.everywhere.present
          ? data.everywhere.value
          : this.everywhere,
      word: data.word.present ? data.word.value : this.word,
      respelling: data.respelling.present
          ? data.respelling.value
          : this.respelling,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      uid: data.uid.present ? data.uid.value : this.uid,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VoiceReadingData(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('projectId: $projectId, ')
          ..write('everywhere: $everywhere, ')
          ..write('word: $word, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('uid: $uid')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    voice,
    projectId,
    everywhere,
    word,
    respelling,
    updatedAt,
    uid,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VoiceReadingData &&
          other.id == this.id &&
          other.voice == this.voice &&
          other.projectId == this.projectId &&
          other.everywhere == this.everywhere &&
          other.word == this.word &&
          other.respelling == this.respelling &&
          other.updatedAt == this.updatedAt &&
          other.uid == this.uid);
}

class VoiceReadingsCompanion extends UpdateCompanion<VoiceReadingData> {
  final Value<int> id;
  final Value<String> voice;
  final Value<int?> projectId;
  final Value<bool> everywhere;
  final Value<String> word;
  final Value<String> respelling;
  final Value<DateTime> updatedAt;
  final Value<String?> uid;
  const VoiceReadingsCompanion({
    this.id = const Value.absent(),
    this.voice = const Value.absent(),
    this.projectId = const Value.absent(),
    this.everywhere = const Value.absent(),
    this.word = const Value.absent(),
    this.respelling = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.uid = const Value.absent(),
  });
  VoiceReadingsCompanion.insert({
    this.id = const Value.absent(),
    required String voice,
    this.projectId = const Value.absent(),
    required bool everywhere,
    required String word,
    required String respelling,
    required DateTime updatedAt,
    this.uid = const Value.absent(),
  }) : voice = Value(voice),
       everywhere = Value(everywhere),
       word = Value(word),
       respelling = Value(respelling),
       updatedAt = Value(updatedAt);
  static Insertable<VoiceReadingData> custom({
    Expression<int>? id,
    Expression<String>? voice,
    Expression<int>? projectId,
    Expression<bool>? everywhere,
    Expression<String>? word,
    Expression<String>? respelling,
    Expression<DateTime>? updatedAt,
    Expression<String>? uid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (voice != null) 'voice': voice,
      if (projectId != null) 'project_id': projectId,
      if (everywhere != null) 'everywhere': everywhere,
      if (word != null) 'word': word,
      if (respelling != null) 'respelling': respelling,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (uid != null) 'uid': uid,
    });
  }

  VoiceReadingsCompanion copyWith({
    Value<int>? id,
    Value<String>? voice,
    Value<int?>? projectId,
    Value<bool>? everywhere,
    Value<String>? word,
    Value<String>? respelling,
    Value<DateTime>? updatedAt,
    Value<String?>? uid,
  }) {
    return VoiceReadingsCompanion(
      id: id ?? this.id,
      voice: voice ?? this.voice,
      projectId: projectId ?? this.projectId,
      everywhere: everywhere ?? this.everywhere,
      word: word ?? this.word,
      respelling: respelling ?? this.respelling,
      updatedAt: updatedAt ?? this.updatedAt,
      uid: uid ?? this.uid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (voice.present) {
      map['voice'] = Variable<String>(voice.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (everywhere.present) {
      map['everywhere'] = Variable<bool>(everywhere.value);
    }
    if (word.present) {
      map['word'] = Variable<String>(word.value);
    }
    if (respelling.present) {
      map['respelling'] = Variable<String>(respelling.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (uid.present) {
      map['uid'] = Variable<String>(uid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VoiceReadingsCompanion(')
          ..write('id: $id, ')
          ..write('voice: $voice, ')
          ..write('projectId: $projectId, ')
          ..write('everywhere: $everywhere, ')
          ..write('word: $word, ')
          ..write('respelling: $respelling, ')
          ..write('updatedAt: $updatedAt, ')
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
  late final $ParagraphsTable paragraphs = $ParagraphsTable(this);
  late final $ParagraphNotesTable paragraphNotes = $ParagraphNotesTable(this);
  late final $BookmarksTable bookmarks = $BookmarksTable(this);
  late final $SummaryLinesTable summaryLines = $SummaryLinesTable(this);
  late final $TranslationEditsTable translationEdits = $TranslationEditsTable(
    this,
  );
  late final $AiSessionsTable aiSessions = $AiSessionsTable(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final $BookImagesTable bookImages = $BookImagesTable(this);
  late final $ShelvesTable shelves = $ShelvesTable(this);
  late final $ShelfSeriesTable shelfSeries = $ShelfSeriesTable(this);
  late final $WordReadingEntriesTable wordReadingEntries =
      $WordReadingEntriesTable(this);
  late final $CommonReadingsTable commonReadings = $CommonReadingsTable(this);
  late final $FavoriteVoicesTable favoriteVoices = $FavoriteVoicesTable(this);
  late final $CopiedVoicesTable copiedVoices = $CopiedVoicesTable(this);
  late final $VoiceReadingsTable voiceReadings = $VoiceReadingsTable(this);
  late final Index paragraphsUntranslated = Index(
    'paragraphs_untranslated',
    'CREATE INDEX paragraphs_untranslated ON paragraphs (chapter_id, position)',
  );
  late final Index paragraphNotesParagraph = Index(
    'paragraph_notes_paragraph',
    'CREATE INDEX paragraph_notes_paragraph ON paragraph_notes (paragraph_id)',
  );
  late final Index bookmarksParagraph = Index(
    'bookmarks_paragraph',
    'CREATE INDEX bookmarks_paragraph ON bookmarks (paragraph_id)',
  );
  late final Index summaryLinesParagraph = Index(
    'summary_lines_paragraph',
    'CREATE INDEX summary_lines_paragraph ON summary_lines (paragraph_id)',
  );
  late final GlossaryDao glossaryDao = GlossaryDao(this as AppDatabase);
  late final BooksDao booksDao = BooksDao(this as AppDatabase);
  late final ChaptersDao chaptersDao = ChaptersDao(this as AppDatabase);
  late final ParagraphsDao paragraphsDao = ParagraphsDao(this as AppDatabase);
  late final AiSessionsDao aiSessionsDao = AiSessionsDao(this as AppDatabase);
  late final ProjectsDao projectsDao = ProjectsDao(this as AppDatabase);
  late final ShelvesDao shelvesDao = ShelvesDao(this as AppDatabase);
  late final BookmarksDao bookmarksDao = BookmarksDao(this as AppDatabase);
  late final SummariesDao summariesDao = SummariesDao(this as AppDatabase);
  late final WordReadingsDao wordReadingsDao = WordReadingsDao(
    this as AppDatabase,
  );
  late final FavoriteVoicesDao favoriteVoicesDao = FavoriteVoicesDao(
    this as AppDatabase,
  );
  late final CopiedVoicesDao copiedVoicesDao = CopiedVoicesDao(
    this as AppDatabase,
  );
  late final VoiceReadingsDao voiceReadingsDao = VoiceReadingsDao(
    this as AppDatabase,
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    glossaryEntries,
    books,
    chapters,
    paragraphs,
    paragraphNotes,
    bookmarks,
    summaryLines,
    translationEdits,
    aiSessions,
    projects,
    bookImages,
    shelves,
    shelfSeries,
    wordReadingEntries,
    commonReadings,
    favoriteVoices,
    copiedVoices,
    voiceReadings,
    paragraphsUntranslated,
    paragraphNotesParagraph,
    bookmarksParagraph,
    summaryLinesParagraph,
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
        'chapters',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('paragraphs', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'paragraphs',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('paragraph_notes', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'paragraphs',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('bookmarks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'paragraphs',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('summary_lines', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('translation_edits', kind: UpdateKind.delete)],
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
      Value<String?> reading,
      Value<String?> gender,
      Value<int> priority,
      required List<String> aliases,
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
      Value<String?> reading,
      Value<String?> gender,
      Value<int> priority,
      Value<List<String>> aliases,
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

  ColumnFilters<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gender => $composableBuilder(
    column: $table.gender,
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

  ColumnOrderings<String> get reading => $composableBuilder(
    column: $table.reading,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gender => $composableBuilder(
    column: $table.gender,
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

  GeneratedColumn<String> get reading =>
      $composableBuilder(column: $table.reading, builder: (column) => column);

  GeneratedColumn<String> get gender =>
      $composableBuilder(column: $table.gender, builder: (column) => column);

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get aliases =>
      $composableBuilder(column: $table.aliases, builder: (column) => column);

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
                Value<String?> reading = const Value.absent(),
                Value<String?> gender = const Value.absent(),
                Value<int> priority = const Value.absent(),
                Value<List<String>> aliases = const Value.absent(),
                Value<bool> isSystem = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<int?> projectId = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => GlossaryEntriesCompanion(
                id: id,
                term: term,
                preferredEn: preferredEn,
                notes: notes,
                reading: reading,
                gender: gender,
                priority: priority,
                aliases: aliases,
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
                Value<String?> reading = const Value.absent(),
                Value<String?> gender = const Value.absent(),
                Value<int> priority = const Value.absent(),
                required List<String> aliases,
                Value<bool> isSystem = const Value.absent(),
                required DateTime updatedAt,
                Value<int?> projectId = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => GlossaryEntriesCompanion.insert(
                id: id,
                term: term,
                preferredEn: preferredEn,
                notes: notes,
                reading: reading,
                gender: gender,
                priority: priority,
                aliases: aliases,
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
      Value<DateTime?> followedAt,
      Value<int?> seenChapters,
      Value<int?> chaptersRead,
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
      Value<DateTime?> followedAt,
      Value<int?> seenChapters,
      Value<int?> chaptersRead,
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

  static MultiTypedResultKey<$TranslationEditsTable, List<TranslationEditRow>>
  _translationEditsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.translationEdits,
    aliasName: 'books__id__translation_edits__book_id',
  );

  $$TranslationEditsTableProcessedTableManager get translationEditsRefs {
    final manager = $$TranslationEditsTableTableManager(
      $_db,
      $_db.translationEdits,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _translationEditsRefsTable($_db),
    );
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

  ColumnFilters<DateTime> get followedAt => $composableBuilder(
    column: $table.followedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seenChapters => $composableBuilder(
    column: $table.seenChapters,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get chaptersRead => $composableBuilder(
    column: $table.chaptersRead,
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

  Expression<bool> translationEditsRefs(
    Expression<bool> Function($$TranslationEditsTableFilterComposer f) f,
  ) {
    final $$TranslationEditsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.translationEdits,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TranslationEditsTableFilterComposer(
            $db: $db,
            $table: $db.translationEdits,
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

  ColumnOrderings<DateTime> get followedAt => $composableBuilder(
    column: $table.followedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seenChapters => $composableBuilder(
    column: $table.seenChapters,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get chaptersRead => $composableBuilder(
    column: $table.chaptersRead,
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

  GeneratedColumn<DateTime> get followedAt => $composableBuilder(
    column: $table.followedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get seenChapters => $composableBuilder(
    column: $table.seenChapters,
    builder: (column) => column,
  );

  GeneratedColumn<int> get chaptersRead => $composableBuilder(
    column: $table.chaptersRead,
    builder: (column) => column,
  );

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

  Expression<T> translationEditsRefs<T extends Object>(
    Expression<T> Function($$TranslationEditsTableAnnotationComposer a) f,
  ) {
    final $$TranslationEditsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.translationEdits,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TranslationEditsTableAnnotationComposer(
            $db: $db,
            $table: $db.translationEdits,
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
            bool translationEditsRefs,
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
                Value<DateTime?> followedAt = const Value.absent(),
                Value<int?> seenChapters = const Value.absent(),
                Value<int?> chaptersRead = const Value.absent(),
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
                followedAt: followedAt,
                seenChapters: seenChapters,
                chaptersRead: chaptersRead,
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
                Value<DateTime?> followedAt = const Value.absent(),
                Value<int?> seenChapters = const Value.absent(),
                Value<int?> chaptersRead = const Value.absent(),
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
                followedAt: followedAt,
                seenChapters: seenChapters,
                chaptersRead: chaptersRead,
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
                translationEditsRefs = false,
                aiSessionsRefs = false,
                bookImagesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (chaptersRefs) db.chapters,
                    if (translationEditsRefs) db.translationEdits,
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
                      if (translationEditsRefs)
                        await $_getPrefetchedDataByColumns<
                          Book,
                          $BooksTable,
                          TranslationEditRow,
                          $TranslationEditsTable
                        >(
                          currentTable: table,
                          referencedTable: $$BooksTableReferences
                              ._translationEditsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$BooksTableReferences(
                                db,
                                table,
                                p0,
                              ).translationEditsRefs,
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
        bool translationEditsRefs,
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
      Value<bool> titleByHand,
      Value<String?> suggestedTitle,
      required String htmlPrefix,
      required String htmlSuffix,
      required String sourceHref,
      Value<String?> originalFilename,
      required String imageRefs,
      Value<String?> sourceUrl,
      Value<int?> siteNumber,
      Value<int?> paragraphCount,
      Value<String?> uid,
    });
typedef $$ChaptersTableUpdateCompanionBuilder =
    ChaptersCompanion Function({
      Value<int> id,
      Value<String> bookId,
      Value<int> chapterIndex,
      Value<String> title,
      Value<String> translatedTitle,
      Value<bool> titleByHand,
      Value<String?> suggestedTitle,
      Value<String> htmlPrefix,
      Value<String> htmlSuffix,
      Value<String> sourceHref,
      Value<String?> originalFilename,
      Value<String> imageRefs,
      Value<String?> sourceUrl,
      Value<int?> siteNumber,
      Value<int?> paragraphCount,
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

  static MultiTypedResultKey<$ParagraphsTable, List<ParagraphRow>>
  _paragraphsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.paragraphs,
    aliasName: 'chapters__id__paragraphs__chapter_id',
  );

  $$ParagraphsTableProcessedTableManager get paragraphsRefs {
    final manager = $$ParagraphsTableTableManager(
      $_db,
      $_db.paragraphs,
    ).filter((f) => f.chapterId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_paragraphsRefsTable($_db));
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

  ColumnFilters<bool> get titleByHand => $composableBuilder(
    column: $table.titleByHand,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get suggestedTitle => $composableBuilder(
    column: $table.suggestedTitle,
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

  ColumnFilters<int> get siteNumber => $composableBuilder(
    column: $table.siteNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get paragraphCount => $composableBuilder(
    column: $table.paragraphCount,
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

  Expression<bool> paragraphsRefs(
    Expression<bool> Function($$ParagraphsTableFilterComposer f) f,
  ) {
    final $$ParagraphsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.chapterId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableFilterComposer(
            $db: $db,
            $table: $db.paragraphs,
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

  ColumnOrderings<bool> get titleByHand => $composableBuilder(
    column: $table.titleByHand,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get suggestedTitle => $composableBuilder(
    column: $table.suggestedTitle,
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

  ColumnOrderings<int> get siteNumber => $composableBuilder(
    column: $table.siteNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get paragraphCount => $composableBuilder(
    column: $table.paragraphCount,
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

  GeneratedColumn<bool> get titleByHand => $composableBuilder(
    column: $table.titleByHand,
    builder: (column) => column,
  );

  GeneratedColumn<String> get suggestedTitle => $composableBuilder(
    column: $table.suggestedTitle,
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

  GeneratedColumn<int> get siteNumber => $composableBuilder(
    column: $table.siteNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get paragraphCount => $composableBuilder(
    column: $table.paragraphCount,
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

  Expression<T> paragraphsRefs<T extends Object>(
    Expression<T> Function($$ParagraphsTableAnnotationComposer a) f,
  ) {
    final $$ParagraphsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.chapterId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableAnnotationComposer(
            $db: $db,
            $table: $db.paragraphs,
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
          PrefetchHooks Function({bool bookId, bool paragraphsRefs})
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
                Value<bool> titleByHand = const Value.absent(),
                Value<String?> suggestedTitle = const Value.absent(),
                Value<String> htmlPrefix = const Value.absent(),
                Value<String> htmlSuffix = const Value.absent(),
                Value<String> sourceHref = const Value.absent(),
                Value<String?> originalFilename = const Value.absent(),
                Value<String> imageRefs = const Value.absent(),
                Value<String?> sourceUrl = const Value.absent(),
                Value<int?> siteNumber = const Value.absent(),
                Value<int?> paragraphCount = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChaptersCompanion(
                id: id,
                bookId: bookId,
                chapterIndex: chapterIndex,
                title: title,
                translatedTitle: translatedTitle,
                titleByHand: titleByHand,
                suggestedTitle: suggestedTitle,
                htmlPrefix: htmlPrefix,
                htmlSuffix: htmlSuffix,
                sourceHref: sourceHref,
                originalFilename: originalFilename,
                imageRefs: imageRefs,
                sourceUrl: sourceUrl,
                siteNumber: siteNumber,
                paragraphCount: paragraphCount,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bookId,
                required int chapterIndex,
                required String title,
                required String translatedTitle,
                Value<bool> titleByHand = const Value.absent(),
                Value<String?> suggestedTitle = const Value.absent(),
                required String htmlPrefix,
                required String htmlSuffix,
                required String sourceHref,
                Value<String?> originalFilename = const Value.absent(),
                required String imageRefs,
                Value<String?> sourceUrl = const Value.absent(),
                Value<int?> siteNumber = const Value.absent(),
                Value<int?> paragraphCount = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ChaptersCompanion.insert(
                id: id,
                bookId: bookId,
                chapterIndex: chapterIndex,
                title: title,
                translatedTitle: translatedTitle,
                titleByHand: titleByHand,
                suggestedTitle: suggestedTitle,
                htmlPrefix: htmlPrefix,
                htmlSuffix: htmlSuffix,
                sourceHref: sourceHref,
                originalFilename: originalFilename,
                imageRefs: imageRefs,
                sourceUrl: sourceUrl,
                siteNumber: siteNumber,
                paragraphCount: paragraphCount,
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
          prefetchHooksCallback: ({bookId = false, paragraphsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (paragraphsRefs) db.paragraphs],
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
                  if (paragraphsRefs)
                    await $_getPrefetchedDataByColumns<
                      Chapter,
                      $ChaptersTable,
                      ParagraphRow,
                      $ParagraphsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ChaptersTableReferences
                          ._paragraphsRefsTable(db),
                      managerFromTypedResult: (p0) => $$ChaptersTableReferences(
                        db,
                        table,
                        p0,
                      ).paragraphsRefs,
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
      PrefetchHooks Function({bool bookId, bool paragraphsRefs})
    >;
typedef $$ParagraphsTableCreateCompanionBuilder =
    ParagraphsCompanion Function({
      Value<int> id,
      required int chapterId,
      required int position,
      Value<bool> gapBefore,
      Value<bool> joined,
      required String source,
      Value<String> translation,
      Value<String?> uid,
    });
typedef $$ParagraphsTableUpdateCompanionBuilder =
    ParagraphsCompanion Function({
      Value<int> id,
      Value<int> chapterId,
      Value<int> position,
      Value<bool> gapBefore,
      Value<bool> joined,
      Value<String> source,
      Value<String> translation,
      Value<String?> uid,
    });

final class $$ParagraphsTableReferences
    extends BaseReferences<_$AppDatabase, $ParagraphsTable, ParagraphRow> {
  $$ParagraphsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ChaptersTable _chapterIdTable(_$AppDatabase db) =>
      db.chapters.createAlias('paragraphs__chapter_id__chapters__id');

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

  static MultiTypedResultKey<$ParagraphNotesTable, List<ParagraphNoteRow>>
  _paragraphNotesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.paragraphNotes,
    aliasName: 'paragraphs__id__paragraph_notes__paragraph_id',
  );

  $$ParagraphNotesTableProcessedTableManager get paragraphNotesRefs {
    final manager = $$ParagraphNotesTableTableManager(
      $_db,
      $_db.paragraphNotes,
    ).filter((f) => f.paragraphId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_paragraphNotesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BookmarksTable, List<BookmarkRow>>
  _bookmarksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.bookmarks,
    aliasName: 'paragraphs__id__bookmarks__paragraph_id',
  );

  $$BookmarksTableProcessedTableManager get bookmarksRefs {
    final manager = $$BookmarksTableTableManager(
      $_db,
      $_db.bookmarks,
    ).filter((f) => f.paragraphId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_bookmarksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SummaryLinesTable, List<SummaryLineRow>>
  _summaryLinesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.summaryLines,
    aliasName: 'paragraphs__id__summary_lines__paragraph_id',
  );

  $$SummaryLinesTableProcessedTableManager get summaryLinesRefs {
    final manager = $$SummaryLinesTableTableManager(
      $_db,
      $_db.summaryLines,
    ).filter((f) => f.paragraphId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_summaryLinesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ParagraphsTableFilterComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableFilterComposer({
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

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get gapBefore => $composableBuilder(
    column: $table.gapBefore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get joined => $composableBuilder(
    column: $table.joined,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translation => $composableBuilder(
    column: $table.translation,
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

  Expression<bool> paragraphNotesRefs(
    Expression<bool> Function($$ParagraphNotesTableFilterComposer f) f,
  ) {
    final $$ParagraphNotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.paragraphNotes,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphNotesTableFilterComposer(
            $db: $db,
            $table: $db.paragraphNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> bookmarksRefs(
    Expression<bool> Function($$BookmarksTableFilterComposer f) f,
  ) {
    final $$BookmarksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookmarks,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BookmarksTableFilterComposer(
            $db: $db,
            $table: $db.bookmarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> summaryLinesRefs(
    Expression<bool> Function($$SummaryLinesTableFilterComposer f) f,
  ) {
    final $$SummaryLinesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.summaryLines,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SummaryLinesTableFilterComposer(
            $db: $db,
            $table: $db.summaryLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ParagraphsTableOrderingComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableOrderingComposer({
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

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get gapBefore => $composableBuilder(
    column: $table.gapBefore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get joined => $composableBuilder(
    column: $table.joined,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translation => $composableBuilder(
    column: $table.translation,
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
}

class $$ParagraphsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<bool> get gapBefore =>
      $composableBuilder(column: $table.gapBefore, builder: (column) => column);

  GeneratedColumn<bool> get joined =>
      $composableBuilder(column: $table.joined, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get translation => $composableBuilder(
    column: $table.translation,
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

  Expression<T> paragraphNotesRefs<T extends Object>(
    Expression<T> Function($$ParagraphNotesTableAnnotationComposer a) f,
  ) {
    final $$ParagraphNotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.paragraphNotes,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphNotesTableAnnotationComposer(
            $db: $db,
            $table: $db.paragraphNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> bookmarksRefs<T extends Object>(
    Expression<T> Function($$BookmarksTableAnnotationComposer a) f,
  ) {
    final $$BookmarksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.bookmarks,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BookmarksTableAnnotationComposer(
            $db: $db,
            $table: $db.bookmarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> summaryLinesRefs<T extends Object>(
    Expression<T> Function($$SummaryLinesTableAnnotationComposer a) f,
  ) {
    final $$SummaryLinesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.summaryLines,
      getReferencedColumn: (t) => t.paragraphId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SummaryLinesTableAnnotationComposer(
            $db: $db,
            $table: $db.summaryLines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ParagraphsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParagraphsTable,
          ParagraphRow,
          $$ParagraphsTableFilterComposer,
          $$ParagraphsTableOrderingComposer,
          $$ParagraphsTableAnnotationComposer,
          $$ParagraphsTableCreateCompanionBuilder,
          $$ParagraphsTableUpdateCompanionBuilder,
          (ParagraphRow, $$ParagraphsTableReferences),
          ParagraphRow,
          PrefetchHooks Function({
            bool chapterId,
            bool paragraphNotesRefs,
            bool bookmarksRefs,
            bool summaryLinesRefs,
          })
        > {
  $$ParagraphsTableTableManager(_$AppDatabase db, $ParagraphsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParagraphsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParagraphsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParagraphsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> chapterId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<bool> gapBefore = const Value.absent(),
                Value<bool> joined = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> translation = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ParagraphsCompanion(
                id: id,
                chapterId: chapterId,
                position: position,
                gapBefore: gapBefore,
                joined: joined,
                source: source,
                translation: translation,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int chapterId,
                required int position,
                Value<bool> gapBefore = const Value.absent(),
                Value<bool> joined = const Value.absent(),
                required String source,
                Value<String> translation = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ParagraphsCompanion.insert(
                id: id,
                chapterId: chapterId,
                position: position,
                gapBefore: gapBefore,
                joined: joined,
                source: source,
                translation: translation,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ParagraphsTable, ParagraphRow>(table),
                  $$ParagraphsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                chapterId = false,
                paragraphNotesRefs = false,
                bookmarksRefs = false,
                summaryLinesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (paragraphNotesRefs) db.paragraphNotes,
                    if (bookmarksRefs) db.bookmarks,
                    if (summaryLinesRefs) db.summaryLines,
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
                        if (chapterId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.chapterId,
                                    referencedTable: $$ParagraphsTableReferences
                                        ._chapterIdTable(db),
                                    referencedColumn:
                                        $$ParagraphsTableReferences
                                            ._chapterIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (paragraphNotesRefs)
                        await $_getPrefetchedDataByColumns<
                          ParagraphRow,
                          $ParagraphsTable,
                          ParagraphNoteRow,
                          $ParagraphNotesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ParagraphsTableReferences
                              ._paragraphNotesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ParagraphsTableReferences(
                                db,
                                table,
                                p0,
                              ).paragraphNotesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'paragraph_id',
                          typedResults: items,
                        ),
                      if (bookmarksRefs)
                        await $_getPrefetchedDataByColumns<
                          ParagraphRow,
                          $ParagraphsTable,
                          BookmarkRow,
                          $BookmarksTable
                        >(
                          currentTable: table,
                          referencedTable: $$ParagraphsTableReferences
                              ._bookmarksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ParagraphsTableReferences(
                                db,
                                table,
                                p0,
                              ).bookmarksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'paragraph_id',
                          typedResults: items,
                        ),
                      if (summaryLinesRefs)
                        await $_getPrefetchedDataByColumns<
                          ParagraphRow,
                          $ParagraphsTable,
                          SummaryLineRow,
                          $SummaryLinesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ParagraphsTableReferences
                              ._summaryLinesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ParagraphsTableReferences(
                                db,
                                table,
                                p0,
                              ).summaryLinesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'paragraph_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ParagraphsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParagraphsTable,
      ParagraphRow,
      $$ParagraphsTableFilterComposer,
      $$ParagraphsTableOrderingComposer,
      $$ParagraphsTableAnnotationComposer,
      $$ParagraphsTableCreateCompanionBuilder,
      $$ParagraphsTableUpdateCompanionBuilder,
      (ParagraphRow, $$ParagraphsTableReferences),
      ParagraphRow,
      PrefetchHooks Function({
        bool chapterId,
        bool paragraphNotesRefs,
        bool bookmarksRefs,
        bool summaryLinesRefs,
      })
    >;
typedef $$ParagraphNotesTableCreateCompanionBuilder =
    ParagraphNotesCompanion Function({
      Value<int> id,
      required int paragraphId,
      required String code,
      required String severity,
      required String origin,
      required String message,
      Value<String?> quote,
      Value<String?> suggestion,
      Value<String?> uid,
    });
typedef $$ParagraphNotesTableUpdateCompanionBuilder =
    ParagraphNotesCompanion Function({
      Value<int> id,
      Value<int> paragraphId,
      Value<String> code,
      Value<String> severity,
      Value<String> origin,
      Value<String> message,
      Value<String?> quote,
      Value<String?> suggestion,
      Value<String?> uid,
    });

final class $$ParagraphNotesTableReferences
    extends
        BaseReferences<_$AppDatabase, $ParagraphNotesTable, ParagraphNoteRow> {
  $$ParagraphNotesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ParagraphsTable _paragraphIdTable(_$AppDatabase db) => db.paragraphs
      .createAlias('paragraph_notes__paragraph_id__paragraphs__id');

  $$ParagraphsTableProcessedTableManager get paragraphId {
    final $_column = $_itemColumn<int>('paragraph_id')!;

    final manager = $$ParagraphsTableTableManager(
      $_db,
      $_db.paragraphs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_paragraphIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ParagraphNotesTableFilterComposer
    extends Composer<_$AppDatabase, $ParagraphNotesTable> {
  $$ParagraphNotesTableFilterComposer({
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

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get severity => $composableBuilder(
    column: $table.severity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get origin => $composableBuilder(
    column: $table.origin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quote => $composableBuilder(
    column: $table.quote,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get suggestion => $composableBuilder(
    column: $table.suggestion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$ParagraphsTableFilterComposer get paragraphId {
    final $$ParagraphsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableFilterComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParagraphNotesTableOrderingComposer
    extends Composer<_$AppDatabase, $ParagraphNotesTable> {
  $$ParagraphNotesTableOrderingComposer({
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

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get severity => $composableBuilder(
    column: $table.severity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get origin => $composableBuilder(
    column: $table.origin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get message => $composableBuilder(
    column: $table.message,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quote => $composableBuilder(
    column: $table.quote,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get suggestion => $composableBuilder(
    column: $table.suggestion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$ParagraphsTableOrderingComposer get paragraphId {
    final $$ParagraphsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableOrderingComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParagraphNotesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParagraphNotesTable> {
  $$ParagraphNotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get severity =>
      $composableBuilder(column: $table.severity, builder: (column) => column);

  GeneratedColumn<String> get origin =>
      $composableBuilder(column: $table.origin, builder: (column) => column);

  GeneratedColumn<String> get message =>
      $composableBuilder(column: $table.message, builder: (column) => column);

  GeneratedColumn<String> get quote =>
      $composableBuilder(column: $table.quote, builder: (column) => column);

  GeneratedColumn<String> get suggestion => $composableBuilder(
    column: $table.suggestion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$ParagraphsTableAnnotationComposer get paragraphId {
    final $$ParagraphsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableAnnotationComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ParagraphNotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParagraphNotesTable,
          ParagraphNoteRow,
          $$ParagraphNotesTableFilterComposer,
          $$ParagraphNotesTableOrderingComposer,
          $$ParagraphNotesTableAnnotationComposer,
          $$ParagraphNotesTableCreateCompanionBuilder,
          $$ParagraphNotesTableUpdateCompanionBuilder,
          (ParagraphNoteRow, $$ParagraphNotesTableReferences),
          ParagraphNoteRow,
          PrefetchHooks Function({bool paragraphId})
        > {
  $$ParagraphNotesTableTableManager(
    _$AppDatabase db,
    $ParagraphNotesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParagraphNotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParagraphNotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParagraphNotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> paragraphId = const Value.absent(),
                Value<String> code = const Value.absent(),
                Value<String> severity = const Value.absent(),
                Value<String> origin = const Value.absent(),
                Value<String> message = const Value.absent(),
                Value<String?> quote = const Value.absent(),
                Value<String?> suggestion = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ParagraphNotesCompanion(
                id: id,
                paragraphId: paragraphId,
                code: code,
                severity: severity,
                origin: origin,
                message: message,
                quote: quote,
                suggestion: suggestion,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int paragraphId,
                required String code,
                required String severity,
                required String origin,
                required String message,
                Value<String?> quote = const Value.absent(),
                Value<String?> suggestion = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ParagraphNotesCompanion.insert(
                id: id,
                paragraphId: paragraphId,
                code: code,
                severity: severity,
                origin: origin,
                message: message,
                quote: quote,
                suggestion: suggestion,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ParagraphNotesTable, ParagraphNoteRow>(table),
                  $$ParagraphNotesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({paragraphId = false}) {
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
                    if (paragraphId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.paragraphId,
                                referencedTable: $$ParagraphNotesTableReferences
                                    ._paragraphIdTable(db),
                                referencedColumn:
                                    $$ParagraphNotesTableReferences
                                        ._paragraphIdTable(db)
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

typedef $$ParagraphNotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParagraphNotesTable,
      ParagraphNoteRow,
      $$ParagraphNotesTableFilterComposer,
      $$ParagraphNotesTableOrderingComposer,
      $$ParagraphNotesTableAnnotationComposer,
      $$ParagraphNotesTableCreateCompanionBuilder,
      $$ParagraphNotesTableUpdateCompanionBuilder,
      (ParagraphNoteRow, $$ParagraphNotesTableReferences),
      ParagraphNoteRow,
      PrefetchHooks Function({bool paragraphId})
    >;
typedef $$BookmarksTableCreateCompanionBuilder =
    BookmarksCompanion Function({
      Value<int> id,
      required int paragraphId,
      required DateTime createdAt,
      Value<String?> uid,
    });
typedef $$BookmarksTableUpdateCompanionBuilder =
    BookmarksCompanion Function({
      Value<int> id,
      Value<int> paragraphId,
      Value<DateTime> createdAt,
      Value<String?> uid,
    });

final class $$BookmarksTableReferences
    extends BaseReferences<_$AppDatabase, $BookmarksTable, BookmarkRow> {
  $$BookmarksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ParagraphsTable _paragraphIdTable(_$AppDatabase db) =>
      db.paragraphs.createAlias('bookmarks__paragraph_id__paragraphs__id');

  $$ParagraphsTableProcessedTableManager get paragraphId {
    final $_column = $_itemColumn<int>('paragraph_id')!;

    final manager = $$ParagraphsTableTableManager(
      $_db,
      $_db.paragraphs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_paragraphIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BookmarksTableFilterComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableFilterComposer({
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

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$ParagraphsTableFilterComposer get paragraphId {
    final $$ParagraphsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableFilterComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookmarksTableOrderingComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableOrderingComposer({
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

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$ParagraphsTableOrderingComposer get paragraphId {
    final $$ParagraphsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableOrderingComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookmarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BookmarksTable> {
  $$BookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$ParagraphsTableAnnotationComposer get paragraphId {
    final $$ParagraphsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableAnnotationComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BookmarksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BookmarksTable,
          BookmarkRow,
          $$BookmarksTableFilterComposer,
          $$BookmarksTableOrderingComposer,
          $$BookmarksTableAnnotationComposer,
          $$BookmarksTableCreateCompanionBuilder,
          $$BookmarksTableUpdateCompanionBuilder,
          (BookmarkRow, $$BookmarksTableReferences),
          BookmarkRow,
          PrefetchHooks Function({bool paragraphId})
        > {
  $$BookmarksTableTableManager(_$AppDatabase db, $BookmarksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> paragraphId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => BookmarksCompanion(
                id: id,
                paragraphId: paragraphId,
                createdAt: createdAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int paragraphId,
                required DateTime createdAt,
                Value<String?> uid = const Value.absent(),
              }) => BookmarksCompanion.insert(
                id: id,
                paragraphId: paragraphId,
                createdAt: createdAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BookmarksTable, BookmarkRow>(table),
                  $$BookmarksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({paragraphId = false}) {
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
                    if (paragraphId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.paragraphId,
                                referencedTable: $$BookmarksTableReferences
                                    ._paragraphIdTable(db),
                                referencedColumn: $$BookmarksTableReferences
                                    ._paragraphIdTable(db)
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

typedef $$BookmarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BookmarksTable,
      BookmarkRow,
      $$BookmarksTableFilterComposer,
      $$BookmarksTableOrderingComposer,
      $$BookmarksTableAnnotationComposer,
      $$BookmarksTableCreateCompanionBuilder,
      $$BookmarksTableUpdateCompanionBuilder,
      (BookmarkRow, $$BookmarksTableReferences),
      BookmarkRow,
      PrefetchHooks Function({bool paragraphId})
    >;
typedef $$SummaryLinesTableCreateCompanionBuilder =
    SummaryLinesCompanion Function({
      Value<int> id,
      required int paragraphId,
      required String body,
      Value<bool> outdated,
      Value<String?> uid,
    });
typedef $$SummaryLinesTableUpdateCompanionBuilder =
    SummaryLinesCompanion Function({
      Value<int> id,
      Value<int> paragraphId,
      Value<String> body,
      Value<bool> outdated,
      Value<String?> uid,
    });

final class $$SummaryLinesTableReferences
    extends BaseReferences<_$AppDatabase, $SummaryLinesTable, SummaryLineRow> {
  $$SummaryLinesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ParagraphsTable _paragraphIdTable(_$AppDatabase db) =>
      db.paragraphs.createAlias('summary_lines__paragraph_id__paragraphs__id');

  $$ParagraphsTableProcessedTableManager get paragraphId {
    final $_column = $_itemColumn<int>('paragraph_id')!;

    final manager = $$ParagraphsTableTableManager(
      $_db,
      $_db.paragraphs,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_paragraphIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SummaryLinesTableFilterComposer
    extends Composer<_$AppDatabase, $SummaryLinesTable> {
  $$SummaryLinesTableFilterComposer({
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

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get outdated => $composableBuilder(
    column: $table.outdated,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  $$ParagraphsTableFilterComposer get paragraphId {
    final $$ParagraphsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableFilterComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SummaryLinesTableOrderingComposer
    extends Composer<_$AppDatabase, $SummaryLinesTable> {
  $$SummaryLinesTableOrderingComposer({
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

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get outdated => $composableBuilder(
    column: $table.outdated,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  $$ParagraphsTableOrderingComposer get paragraphId {
    final $$ParagraphsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableOrderingComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SummaryLinesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SummaryLinesTable> {
  $$SummaryLinesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<bool> get outdated =>
      $composableBuilder(column: $table.outdated, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  $$ParagraphsTableAnnotationComposer get paragraphId {
    final $$ParagraphsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.paragraphId,
      referencedTable: $db.paragraphs,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ParagraphsTableAnnotationComposer(
            $db: $db,
            $table: $db.paragraphs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SummaryLinesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SummaryLinesTable,
          SummaryLineRow,
          $$SummaryLinesTableFilterComposer,
          $$SummaryLinesTableOrderingComposer,
          $$SummaryLinesTableAnnotationComposer,
          $$SummaryLinesTableCreateCompanionBuilder,
          $$SummaryLinesTableUpdateCompanionBuilder,
          (SummaryLineRow, $$SummaryLinesTableReferences),
          SummaryLineRow,
          PrefetchHooks Function({bool paragraphId})
        > {
  $$SummaryLinesTableTableManager(_$AppDatabase db, $SummaryLinesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SummaryLinesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SummaryLinesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SummaryLinesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> paragraphId = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<bool> outdated = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => SummaryLinesCompanion(
                id: id,
                paragraphId: paragraphId,
                body: body,
                outdated: outdated,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int paragraphId,
                required String body,
                Value<bool> outdated = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => SummaryLinesCompanion.insert(
                id: id,
                paragraphId: paragraphId,
                body: body,
                outdated: outdated,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SummaryLinesTable, SummaryLineRow>(table),
                  $$SummaryLinesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({paragraphId = false}) {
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
                    if (paragraphId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.paragraphId,
                                referencedTable: $$SummaryLinesTableReferences
                                    ._paragraphIdTable(db),
                                referencedColumn: $$SummaryLinesTableReferences
                                    ._paragraphIdTable(db)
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

typedef $$SummaryLinesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SummaryLinesTable,
      SummaryLineRow,
      $$SummaryLinesTableFilterComposer,
      $$SummaryLinesTableOrderingComposer,
      $$SummaryLinesTableAnnotationComposer,
      $$SummaryLinesTableCreateCompanionBuilder,
      $$SummaryLinesTableUpdateCompanionBuilder,
      (SummaryLineRow, $$SummaryLinesTableReferences),
      SummaryLineRow,
      PrefetchHooks Function({bool paragraphId})
    >;
typedef $$TranslationEditsTableCreateCompanionBuilder =
    TranslationEditsCompanion Function({
      Value<int> id,
      required String bookId,
      required String description,
      Value<String?> turnId,
      required String changes,
      required DateTime at,
    });
typedef $$TranslationEditsTableUpdateCompanionBuilder =
    TranslationEditsCompanion Function({
      Value<int> id,
      Value<String> bookId,
      Value<String> description,
      Value<String?> turnId,
      Value<String> changes,
      Value<DateTime> at,
    });

final class $$TranslationEditsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $TranslationEditsTable,
          TranslationEditRow
        > {
  $$TranslationEditsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $BooksTable _bookIdTable(_$AppDatabase db) =>
      db.books.createAlias('translation_edits__book_id__books__id');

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

class $$TranslationEditsTableFilterComposer
    extends Composer<_$AppDatabase, $TranslationEditsTable> {
  $$TranslationEditsTableFilterComposer({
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

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get turnId => $composableBuilder(
    column: $table.turnId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get changes => $composableBuilder(
    column: $table.changes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get at => $composableBuilder(
    column: $table.at,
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

class $$TranslationEditsTableOrderingComposer
    extends Composer<_$AppDatabase, $TranslationEditsTable> {
  $$TranslationEditsTableOrderingComposer({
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

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get turnId => $composableBuilder(
    column: $table.turnId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get changes => $composableBuilder(
    column: $table.changes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get at => $composableBuilder(
    column: $table.at,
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

class $$TranslationEditsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TranslationEditsTable> {
  $$TranslationEditsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get turnId =>
      $composableBuilder(column: $table.turnId, builder: (column) => column);

  GeneratedColumn<String> get changes =>
      $composableBuilder(column: $table.changes, builder: (column) => column);

  GeneratedColumn<DateTime> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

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

class $$TranslationEditsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TranslationEditsTable,
          TranslationEditRow,
          $$TranslationEditsTableFilterComposer,
          $$TranslationEditsTableOrderingComposer,
          $$TranslationEditsTableAnnotationComposer,
          $$TranslationEditsTableCreateCompanionBuilder,
          $$TranslationEditsTableUpdateCompanionBuilder,
          (TranslationEditRow, $$TranslationEditsTableReferences),
          TranslationEditRow,
          PrefetchHooks Function({bool bookId})
        > {
  $$TranslationEditsTableTableManager(
    _$AppDatabase db,
    $TranslationEditsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TranslationEditsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TranslationEditsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TranslationEditsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String?> turnId = const Value.absent(),
                Value<String> changes = const Value.absent(),
                Value<DateTime> at = const Value.absent(),
              }) => TranslationEditsCompanion(
                id: id,
                bookId: bookId,
                description: description,
                turnId: turnId,
                changes: changes,
                at: at,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String bookId,
                required String description,
                Value<String?> turnId = const Value.absent(),
                required String changes,
                required DateTime at,
              }) => TranslationEditsCompanion.insert(
                id: id,
                bookId: bookId,
                description: description,
                turnId: turnId,
                changes: changes,
                at: at,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TranslationEditsTable, TranslationEditRow>(
                    table,
                  ),
                  $$TranslationEditsTableReferences(db, table, e),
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
                                referencedTable:
                                    $$TranslationEditsTableReferences
                                        ._bookIdTable(db),
                                referencedColumn:
                                    $$TranslationEditsTableReferences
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

typedef $$TranslationEditsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TranslationEditsTable,
      TranslationEditRow,
      $$TranslationEditsTableFilterComposer,
      $$TranslationEditsTableOrderingComposer,
      $$TranslationEditsTableAnnotationComposer,
      $$TranslationEditsTableCreateCompanionBuilder,
      $$TranslationEditsTableUpdateCompanionBuilder,
      (TranslationEditRow, $$TranslationEditsTableReferences),
      TranslationEditRow,
      PrefetchHooks Function({bool bookId})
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
      Value<String?> honorifics,
      Value<String?> uid,
    });
typedef $$ProjectsTableUpdateCompanionBuilder =
    ProjectsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<DateTime> createdAt,
      Value<String?> honorifics,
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

  ColumnFilters<String> get honorifics => $composableBuilder(
    column: $table.honorifics,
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

  ColumnOrderings<String> get honorifics => $composableBuilder(
    column: $table.honorifics,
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

  GeneratedColumn<String> get honorifics => $composableBuilder(
    column: $table.honorifics,
    builder: (column) => column,
  );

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
                Value<String?> honorifics = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ProjectsCompanion(
                id: id,
                name: name,
                createdAt: createdAt,
                honorifics: honorifics,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required DateTime createdAt,
                Value<String?> honorifics = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => ProjectsCompanion.insert(
                id: id,
                name: name,
                createdAt: createdAt,
                honorifics: honorifics,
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
typedef $$WordReadingEntriesTableCreateCompanionBuilder =
    WordReadingEntriesCompanion Function({
      Value<int> id,
      required int projectId,
      required String word,
      required String symbols,
      Value<String?> respelling,
      required DateTime updatedAt,
      Value<String?> uid,
    });
typedef $$WordReadingEntriesTableUpdateCompanionBuilder =
    WordReadingEntriesCompanion Function({
      Value<int> id,
      Value<int> projectId,
      Value<String> word,
      Value<String> symbols,
      Value<String?> respelling,
      Value<DateTime> updatedAt,
      Value<String?> uid,
    });

class $$WordReadingEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $WordReadingEntriesTable> {
  $$WordReadingEntriesTableFilterComposer({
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

  ColumnFilters<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get symbols => $composableBuilder(
    column: $table.symbols,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WordReadingEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $WordReadingEntriesTable> {
  $$WordReadingEntriesTableOrderingComposer({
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

  ColumnOrderings<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get symbols => $composableBuilder(
    column: $table.symbols,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WordReadingEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $WordReadingEntriesTable> {
  $$WordReadingEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get projectId =>
      $composableBuilder(column: $table.projectId, builder: (column) => column);

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get symbols =>
      $composableBuilder(column: $table.symbols, builder: (column) => column);

  GeneratedColumn<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$WordReadingEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WordReadingEntriesTable,
          WordReadingData,
          $$WordReadingEntriesTableFilterComposer,
          $$WordReadingEntriesTableOrderingComposer,
          $$WordReadingEntriesTableAnnotationComposer,
          $$WordReadingEntriesTableCreateCompanionBuilder,
          $$WordReadingEntriesTableUpdateCompanionBuilder,
          (
            WordReadingData,
            BaseReferences<
              _$AppDatabase,
              $WordReadingEntriesTable,
              WordReadingData
            >,
          ),
          WordReadingData,
          PrefetchHooks Function()
        > {
  $$WordReadingEntriesTableTableManager(
    _$AppDatabase db,
    $WordReadingEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WordReadingEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WordReadingEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WordReadingEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> projectId = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> symbols = const Value.absent(),
                Value<String?> respelling = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => WordReadingEntriesCompanion(
                id: id,
                projectId: projectId,
                word: word,
                symbols: symbols,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int projectId,
                required String word,
                required String symbols,
                Value<String?> respelling = const Value.absent(),
                required DateTime updatedAt,
                Value<String?> uid = const Value.absent(),
              }) => WordReadingEntriesCompanion.insert(
                id: id,
                projectId: projectId,
                word: word,
                symbols: symbols,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WordReadingEntriesTable, WordReadingData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $WordReadingEntriesTable,
                    WordReadingData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WordReadingEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WordReadingEntriesTable,
      WordReadingData,
      $$WordReadingEntriesTableFilterComposer,
      $$WordReadingEntriesTableOrderingComposer,
      $$WordReadingEntriesTableAnnotationComposer,
      $$WordReadingEntriesTableCreateCompanionBuilder,
      $$WordReadingEntriesTableUpdateCompanionBuilder,
      (
        WordReadingData,
        BaseReferences<
          _$AppDatabase,
          $WordReadingEntriesTable,
          WordReadingData
        >,
      ),
      WordReadingData,
      PrefetchHooks Function()
    >;
typedef $$CommonReadingsTableCreateCompanionBuilder =
    CommonReadingsCompanion Function({
      Value<int> id,
      required String word,
      required String respelling,
      required DateTime updatedAt,
      Value<String?> uid,
    });
typedef $$CommonReadingsTableUpdateCompanionBuilder =
    CommonReadingsCompanion Function({
      Value<int> id,
      Value<String> word,
      Value<String> respelling,
      Value<DateTime> updatedAt,
      Value<String?> uid,
    });

class $$CommonReadingsTableFilterComposer
    extends Composer<_$AppDatabase, $CommonReadingsTable> {
  $$CommonReadingsTableFilterComposer({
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

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CommonReadingsTableOrderingComposer
    extends Composer<_$AppDatabase, $CommonReadingsTable> {
  $$CommonReadingsTableOrderingComposer({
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

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CommonReadingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CommonReadingsTable> {
  $$CommonReadingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$CommonReadingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CommonReadingsTable,
          CommonReadingData,
          $$CommonReadingsTableFilterComposer,
          $$CommonReadingsTableOrderingComposer,
          $$CommonReadingsTableAnnotationComposer,
          $$CommonReadingsTableCreateCompanionBuilder,
          $$CommonReadingsTableUpdateCompanionBuilder,
          (
            CommonReadingData,
            BaseReferences<
              _$AppDatabase,
              $CommonReadingsTable,
              CommonReadingData
            >,
          ),
          CommonReadingData,
          PrefetchHooks Function()
        > {
  $$CommonReadingsTableTableManager(
    _$AppDatabase db,
    $CommonReadingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CommonReadingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CommonReadingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CommonReadingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> respelling = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => CommonReadingsCompanion(
                id: id,
                word: word,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String word,
                required String respelling,
                required DateTime updatedAt,
                Value<String?> uid = const Value.absent(),
              }) => CommonReadingsCompanion.insert(
                id: id,
                word: word,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CommonReadingsTable, CommonReadingData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CommonReadingsTable,
                    CommonReadingData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CommonReadingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CommonReadingsTable,
      CommonReadingData,
      $$CommonReadingsTableFilterComposer,
      $$CommonReadingsTableOrderingComposer,
      $$CommonReadingsTableAnnotationComposer,
      $$CommonReadingsTableCreateCompanionBuilder,
      $$CommonReadingsTableUpdateCompanionBuilder,
      (
        CommonReadingData,
        BaseReferences<_$AppDatabase, $CommonReadingsTable, CommonReadingData>,
      ),
      CommonReadingData,
      PrefetchHooks Function()
    >;
typedef $$FavoriteVoicesTableCreateCompanionBuilder =
    FavoriteVoicesCompanion Function({
      Value<int> id,
      required String voice,
      required DateTime addedAt,
      Value<String?> uid,
    });
typedef $$FavoriteVoicesTableUpdateCompanionBuilder =
    FavoriteVoicesCompanion Function({
      Value<int> id,
      Value<String> voice,
      Value<DateTime> addedAt,
      Value<String?> uid,
    });

class $$FavoriteVoicesTableFilterComposer
    extends Composer<_$AppDatabase, $FavoriteVoicesTable> {
  $$FavoriteVoicesTableFilterComposer({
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

  ColumnFilters<String> get voice => $composableBuilder(
    column: $table.voice,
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

class $$FavoriteVoicesTableOrderingComposer
    extends Composer<_$AppDatabase, $FavoriteVoicesTable> {
  $$FavoriteVoicesTableOrderingComposer({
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

  ColumnOrderings<String> get voice => $composableBuilder(
    column: $table.voice,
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

class $$FavoriteVoicesTableAnnotationComposer
    extends Composer<_$AppDatabase, $FavoriteVoicesTable> {
  $$FavoriteVoicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get voice =>
      $composableBuilder(column: $table.voice, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$FavoriteVoicesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $FavoriteVoicesTable,
          FavoriteVoiceData,
          $$FavoriteVoicesTableFilterComposer,
          $$FavoriteVoicesTableOrderingComposer,
          $$FavoriteVoicesTableAnnotationComposer,
          $$FavoriteVoicesTableCreateCompanionBuilder,
          $$FavoriteVoicesTableUpdateCompanionBuilder,
          (
            FavoriteVoiceData,
            BaseReferences<
              _$AppDatabase,
              $FavoriteVoicesTable,
              FavoriteVoiceData
            >,
          ),
          FavoriteVoiceData,
          PrefetchHooks Function()
        > {
  $$FavoriteVoicesTableTableManager(
    _$AppDatabase db,
    $FavoriteVoicesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FavoriteVoicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FavoriteVoicesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FavoriteVoicesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> voice = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => FavoriteVoicesCompanion(
                id: id,
                voice: voice,
                addedAt: addedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String voice,
                required DateTime addedAt,
                Value<String?> uid = const Value.absent(),
              }) => FavoriteVoicesCompanion.insert(
                id: id,
                voice: voice,
                addedAt: addedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FavoriteVoicesTable, FavoriteVoiceData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $FavoriteVoicesTable,
                    FavoriteVoiceData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FavoriteVoicesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $FavoriteVoicesTable,
      FavoriteVoiceData,
      $$FavoriteVoicesTableFilterComposer,
      $$FavoriteVoicesTableOrderingComposer,
      $$FavoriteVoicesTableAnnotationComposer,
      $$FavoriteVoicesTableCreateCompanionBuilder,
      $$FavoriteVoicesTableUpdateCompanionBuilder,
      (
        FavoriteVoiceData,
        BaseReferences<_$AppDatabase, $FavoriteVoicesTable, FavoriteVoiceData>,
      ),
      FavoriteVoiceData,
      PrefetchHooks Function()
    >;
typedef $$CopiedVoicesTableCreateCompanionBuilder =
    CopiedVoicesCompanion Function({
      Value<int> id,
      required String voice,
      required String model,
      required String name,
      required Uint8List heard,
      required DateTime addedAt,
      Value<String?> uid,
    });
typedef $$CopiedVoicesTableUpdateCompanionBuilder =
    CopiedVoicesCompanion Function({
      Value<int> id,
      Value<String> voice,
      Value<String> model,
      Value<String> name,
      Value<Uint8List> heard,
      Value<DateTime> addedAt,
      Value<String?> uid,
    });

class $$CopiedVoicesTableFilterComposer
    extends Composer<_$AppDatabase, $CopiedVoicesTable> {
  $$CopiedVoicesTableFilterComposer({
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

  ColumnFilters<String> get voice => $composableBuilder(
    column: $table.voice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get heard => $composableBuilder(
    column: $table.heard,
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

class $$CopiedVoicesTableOrderingComposer
    extends Composer<_$AppDatabase, $CopiedVoicesTable> {
  $$CopiedVoicesTableOrderingComposer({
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

  ColumnOrderings<String> get voice => $composableBuilder(
    column: $table.voice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get heard => $composableBuilder(
    column: $table.heard,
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

class $$CopiedVoicesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CopiedVoicesTable> {
  $$CopiedVoicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get voice =>
      $composableBuilder(column: $table.voice, builder: (column) => column);

  GeneratedColumn<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<Uint8List> get heard =>
      $composableBuilder(column: $table.heard, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$CopiedVoicesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CopiedVoicesTable,
          CopiedVoiceData,
          $$CopiedVoicesTableFilterComposer,
          $$CopiedVoicesTableOrderingComposer,
          $$CopiedVoicesTableAnnotationComposer,
          $$CopiedVoicesTableCreateCompanionBuilder,
          $$CopiedVoicesTableUpdateCompanionBuilder,
          (
            CopiedVoiceData,
            BaseReferences<_$AppDatabase, $CopiedVoicesTable, CopiedVoiceData>,
          ),
          CopiedVoiceData,
          PrefetchHooks Function()
        > {
  $$CopiedVoicesTableTableManager(_$AppDatabase db, $CopiedVoicesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CopiedVoicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CopiedVoicesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CopiedVoicesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> voice = const Value.absent(),
                Value<String> model = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<Uint8List> heard = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => CopiedVoicesCompanion(
                id: id,
                voice: voice,
                model: model,
                name: name,
                heard: heard,
                addedAt: addedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String voice,
                required String model,
                required String name,
                required Uint8List heard,
                required DateTime addedAt,
                Value<String?> uid = const Value.absent(),
              }) => CopiedVoicesCompanion.insert(
                id: id,
                voice: voice,
                model: model,
                name: name,
                heard: heard,
                addedAt: addedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CopiedVoicesTable, CopiedVoiceData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CopiedVoicesTable,
                    CopiedVoiceData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CopiedVoicesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CopiedVoicesTable,
      CopiedVoiceData,
      $$CopiedVoicesTableFilterComposer,
      $$CopiedVoicesTableOrderingComposer,
      $$CopiedVoicesTableAnnotationComposer,
      $$CopiedVoicesTableCreateCompanionBuilder,
      $$CopiedVoicesTableUpdateCompanionBuilder,
      (
        CopiedVoiceData,
        BaseReferences<_$AppDatabase, $CopiedVoicesTable, CopiedVoiceData>,
      ),
      CopiedVoiceData,
      PrefetchHooks Function()
    >;
typedef $$VoiceReadingsTableCreateCompanionBuilder =
    VoiceReadingsCompanion Function({
      Value<int> id,
      required String voice,
      Value<int?> projectId,
      required bool everywhere,
      required String word,
      required String respelling,
      required DateTime updatedAt,
      Value<String?> uid,
    });
typedef $$VoiceReadingsTableUpdateCompanionBuilder =
    VoiceReadingsCompanion Function({
      Value<int> id,
      Value<String> voice,
      Value<int?> projectId,
      Value<bool> everywhere,
      Value<String> word,
      Value<String> respelling,
      Value<DateTime> updatedAt,
      Value<String?> uid,
    });

class $$VoiceReadingsTableFilterComposer
    extends Composer<_$AppDatabase, $VoiceReadingsTable> {
  $$VoiceReadingsTableFilterComposer({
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

  ColumnFilters<String> get voice => $composableBuilder(
    column: $table.voice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get everywhere => $composableBuilder(
    column: $table.everywhere,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VoiceReadingsTableOrderingComposer
    extends Composer<_$AppDatabase, $VoiceReadingsTable> {
  $$VoiceReadingsTableOrderingComposer({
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

  ColumnOrderings<String> get voice => $composableBuilder(
    column: $table.voice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get projectId => $composableBuilder(
    column: $table.projectId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get everywhere => $composableBuilder(
    column: $table.everywhere,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VoiceReadingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $VoiceReadingsTable> {
  $$VoiceReadingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get voice =>
      $composableBuilder(column: $table.voice, builder: (column) => column);

  GeneratedColumn<int> get projectId =>
      $composableBuilder(column: $table.projectId, builder: (column) => column);

  GeneratedColumn<bool> get everywhere => $composableBuilder(
    column: $table.everywhere,
    builder: (column) => column,
  );

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get respelling => $composableBuilder(
    column: $table.respelling,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);
}

class $$VoiceReadingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VoiceReadingsTable,
          VoiceReadingData,
          $$VoiceReadingsTableFilterComposer,
          $$VoiceReadingsTableOrderingComposer,
          $$VoiceReadingsTableAnnotationComposer,
          $$VoiceReadingsTableCreateCompanionBuilder,
          $$VoiceReadingsTableUpdateCompanionBuilder,
          (
            VoiceReadingData,
            BaseReferences<
              _$AppDatabase,
              $VoiceReadingsTable,
              VoiceReadingData
            >,
          ),
          VoiceReadingData,
          PrefetchHooks Function()
        > {
  $$VoiceReadingsTableTableManager(_$AppDatabase db, $VoiceReadingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VoiceReadingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VoiceReadingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VoiceReadingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> voice = const Value.absent(),
                Value<int?> projectId = const Value.absent(),
                Value<bool> everywhere = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> respelling = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String?> uid = const Value.absent(),
              }) => VoiceReadingsCompanion(
                id: id,
                voice: voice,
                projectId: projectId,
                everywhere: everywhere,
                word: word,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String voice,
                Value<int?> projectId = const Value.absent(),
                required bool everywhere,
                required String word,
                required String respelling,
                required DateTime updatedAt,
                Value<String?> uid = const Value.absent(),
              }) => VoiceReadingsCompanion.insert(
                id: id,
                voice: voice,
                projectId: projectId,
                everywhere: everywhere,
                word: word,
                respelling: respelling,
                updatedAt: updatedAt,
                uid: uid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VoiceReadingsTable, VoiceReadingData>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $VoiceReadingsTable,
                    VoiceReadingData
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VoiceReadingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VoiceReadingsTable,
      VoiceReadingData,
      $$VoiceReadingsTableFilterComposer,
      $$VoiceReadingsTableOrderingComposer,
      $$VoiceReadingsTableAnnotationComposer,
      $$VoiceReadingsTableCreateCompanionBuilder,
      $$VoiceReadingsTableUpdateCompanionBuilder,
      (
        VoiceReadingData,
        BaseReferences<_$AppDatabase, $VoiceReadingsTable, VoiceReadingData>,
      ),
      VoiceReadingData,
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
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db, _db.paragraphs);
  $$ParagraphNotesTableTableManager get paragraphNotes =>
      $$ParagraphNotesTableTableManager(_db, _db.paragraphNotes);
  $$BookmarksTableTableManager get bookmarks =>
      $$BookmarksTableTableManager(_db, _db.bookmarks);
  $$SummaryLinesTableTableManager get summaryLines =>
      $$SummaryLinesTableTableManager(_db, _db.summaryLines);
  $$TranslationEditsTableTableManager get translationEdits =>
      $$TranslationEditsTableTableManager(_db, _db.translationEdits);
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
  $$WordReadingEntriesTableTableManager get wordReadingEntries =>
      $$WordReadingEntriesTableTableManager(_db, _db.wordReadingEntries);
  $$CommonReadingsTableTableManager get commonReadings =>
      $$CommonReadingsTableTableManager(_db, _db.commonReadings);
  $$FavoriteVoicesTableTableManager get favoriteVoices =>
      $$FavoriteVoicesTableTableManager(_db, _db.favoriteVoices);
  $$CopiedVoicesTableTableManager get copiedVoices =>
      $$CopiedVoicesTableTableManager(_db, _db.copiedVoices);
  $$VoiceReadingsTableTableManager get voiceReadings =>
      $$VoiceReadingsTableTableManager(_db, _db.voiceReadings);
}
