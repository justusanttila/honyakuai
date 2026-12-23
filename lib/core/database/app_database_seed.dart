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

/// Words for brothers and sisters added to the built-in glossary in schema
/// 26: aniki and aneki were missing, and so were the kana spellings of
/// onii-chan and onee-chan.
const siblingHonorifics = {
  '兄貴': 'aniki',
  'アニキ': 'aniki',
  '姉貴': 'aneki',
  'アネキ': 'aneki',
  'お兄様': 'onii-sama',
  'お姉様': 'onee-sama',
  'お兄ちゃん': 'onii-chan',
  'お姉ちゃん': 'onee-chan',
  'おにいちゃん': 'onii-chan',
  'おねえちゃん': 'onee-chan',
  'にいちゃん': 'nii-chan',
  'ねえちゃん': 'nee-chan',
};

/// Gives a database from before schema 26 the [siblingHonorifics] it does
/// not have. Reads the table by hand, so the step keeps working when the
/// table later gets columns this version does not know.
Future<void> addSiblingHonorificsImpl(AppDatabase db) async {
  final table = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type='table' "
        "AND name = 'glossary_entries'",
      )
      .get();
  if (table.isEmpty) return;
  final rows = await db
      .customSelect('SELECT term FROM glossary_entries WHERE is_system = 1')
      .get();
  final existing = {for (final row in rows) row.read<String>('term')};
  for (final MapEntry(key: term, value: english) in siblingHonorifics.entries) {
    if (existing.contains(term)) continue;
    await db
        .into(db.glossaryEntries)
        .insert(
          GlossaryEntriesCompanion.insert(
            term: term,
            preferredEn: english,
            priority: const Value(100),
            aliases: [],
            isSystem: const Value(true),
            updatedAt: DateTime.now(),
            uid: Value(honorificUid(term)),
          ),
        );
  }
}

/// Corrects 兄ちゃん and 姉ちゃん, which the built-in glossary gave as
/// onii-chan and onee-chan until schema 31, as if they had the お. An entry
/// that says anything else is left alone.
Future<void> correctSiblingHonorificsImpl(AppDatabase db) async {
  for (final (term, wrong, right) in const [
    ('兄ちゃん', 'onii-chan', 'nii-chan'),
    ('姉ちゃん', 'onee-chan', 'nee-chan'),
  ]) {
    await db.customStatement(
      'UPDATE glossary_entries SET preferred_en = ? '
      'WHERE is_system = 1 AND term = ? AND preferred_en = ?',
      [right, term, wrong],
    );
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
    '兄ちゃん': 'nii-chan',
    '姉ちゃん': 'nee-chan',
    'お爺さん': 'ojii-san',
    'お婆さん': 'obaa-san',
    '様': 'sama',
    '殿': 'dono',
    'どの': 'dono',
    '氏': 'shi',
    ...siblingHonorifics,
  };

  return honorifics.entries
      .map(
        (e) => GlossaryEntriesCompanion.insert(
          term: e.key,
          preferredEn: e.value,
          notes: const Value(null),
          priority: const Value(100),
          aliases: [],
          isSystem: const Value(true),
          updatedAt: DateTime.now(),
          uid: Value(honorificUid(e.key)),
        ),
      )
      .toList();
}
