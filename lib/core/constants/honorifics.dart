import '../../core/database/app_database.dart';
import '../../core/database/tables/glossary_table.dart';
import 'package:drift/drift.dart';

// Basic Japanese honorifics and particles that should always be preserved
// (never exported to YAML, always hardcoded in DB)
const Map<String, String> basicHonorificsMappings = {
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

List<GlossaryEntriesCompanion> buildSystemHonorificEntries() {
  return basicHonorificsMappings.entries
      .map(
        (e) => GlossaryEntriesCompanion.insert(
          term: e.key,
          preferredEn: e.value,
          reading: const Value(null),
          pos: const Value('particle'),
          notes: const Value('System honorific; always preserved'),
          priority: const Value(100),
          aliases: const Value([]),
          lastSeenChapter: const Value(null),
          isSystem: const Value(true),
          updatedAt: DateTime.now(),
        ),
      )
      .toList();
}
