import '../db/app_database.dart';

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

List<GlossaryEntry> buildSystemHonorificEntries() {
  return basicHonorificsMappings.entries
      .map(
        (e) => GlossaryEntry(
          term: e.key,
          preferredEn: e.value,
          reading: null,
          pos: 'particle',
          notes: 'System honorific; always preserved',
          priority: 100, // High priority
          aliases: [],
          lastSeenChapter: null,
          isSystem: true,
          updatedAt: DateTime.now(),
        ),
      )
      .toList();
}
