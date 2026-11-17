part of 'app_database.dart';

Future<void> seedSystemHonorificsImpl(AppDatabase db) async {
  final systemEntries = buildSystemHonorificEntries();
  await db.glossaryDao.batchInsertEntries(systemEntries);
}

Future<void> addMissingSystemHonorificsImpl(
  AppDatabase db,
  Map<String, String> honorifics,
) async {
  if (honorifics.isEmpty) return;

  final existingSystemEntries = await db.glossaryDao.getSystemEntries();
  final existingTerms = existingSystemEntries.map((e) => e.term).toSet();

  final missing = honorifics.entries
      .where((e) => !existingTerms.contains(e.key))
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

  if (missing.isNotEmpty) {
    await db.glossaryDao.batchInsertEntries(missing);
  }
}

/// A built-in honorific's id across devices: the same everywhere, so
/// every device's copy is one row once synced.
String honorificUid(String term) => 'honorific-$term';

List<GlossaryEntriesCompanion> buildSystemHonorificEntries() {
  final honorifics = {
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

  return honorifics.entries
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
