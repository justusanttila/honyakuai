import '../../core/database/app_database.dart';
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
  '兄さん': 'nii-san',
  '姉さん': 'nee-san',
  'にいさん': 'nii-san',
  'ねえさん': 'nee-san',
  'にいにい': 'nii-nii',
  '兄ちゃん': 'onii-chan',
  '姉ちゃん': 'onee-chan',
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
          notes: const Value(null),
          priority: const Value(100),
          aliases: [],
          lastSeenChapter: const Value(null),
          isSystem: const Value(true),
          updatedAt: DateTime.now(),
          uid: Value(honorificUid(e.key)),
        ),
      )
      .toList();
}
