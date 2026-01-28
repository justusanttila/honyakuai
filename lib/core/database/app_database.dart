import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'tables/glossary_table.dart';
import 'tables/chapter_summary_table.dart';
import 'tables/book_metadata_table.dart';
import 'tables/translated_chapter_table.dart';
import 'daos/glossary_dao.dart';
import 'daos/chapter_dao.dart';
import 'daos/metadata_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    GlossaryEntries,
    ChapterSummaries,
    BookMetadata,
    TranslatedChapters,
  ],
  daos: [
    GlossaryDao,
    ChapterDao,
    MetadataDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Test-friendly constructor that allows injecting a direct DatabaseConnection (e.g., in-memory DB)
  AppDatabase.connect(DatabaseConnection connection) : super.connect(connection);
  
  @override
  int get schemaVersion => 1;
  
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _seedSystemHonorifics();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      // Handle future schema upgrades here
    },
  );
  
  /// Seed system honorifics into the database
  Future<void> _seedSystemHonorifics() async {
    final systemEntries = _buildSystemHonorificEntries();
    await glossaryDao.batchInsertEntries(systemEntries);
  }
  
  /// Build system honorific entries
  List<GlossaryEntriesCompanion> _buildSystemHonorificEntries() {
    final honorifics = {
      'ちゃん': 'chan',
      'さん': 'san',
      'さま': 'sama',
      'くん': 'kun',
      'し': 'shi',
      '先生': 'sensei',
      'お兄さん': 'onii-san',
      'お姉さん': 'onee-san',
      '兄ちゃん': 'onii-chan',
      '姉ちゃん': 'onee-chan',
      'お母さん': 'okaasan',
      'お父さん': 'otousan',
      'お爺さん': 'ojii-san',
      'お婆さん': 'obaa-san',
      '様': 'sama',
      '殿': 'dono',
      'どの': 'dono',
      '氏': 'shi',
    };
    
    return honorifics.entries.map((e) => GlossaryEntriesCompanion.insert(
      term: e.key,
      preferredEn: e.value,
      reading: const Value(null),
      pos: const Value('particle'),
      notes: const Value('System honorific; always preserved'),
      priority: const Value(100),
      aliases: [],
      lastSeenChapter: const Value(null),
      isSystem: const Value(true),
      updatedAt: DateTime.now(),
    )).toList();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'app_database.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
