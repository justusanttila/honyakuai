import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:drift_row_sync/testing/memory_row_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/core/sync/sync_tables.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

import '../helpers/texts.dart';

GlossaryEntry _builtIn(String term, String english) => GlossaryEntry(
  term: term,
  preferredEnglish: english,
  priority: 100,
  isSystem: true,
);

void main() {
  test('aniki and the other words for siblings are built in', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final entries = {
      for (final e in await db.glossaryDao.getSystemEntries())
        e.term: e.preferredEn,
    };
    expect(entries['兄貴'], 'aniki');
    expect(entries['アニキ'], 'aniki');
    expect(entries['お姉ちゃん'], 'onee-chan');
  });

  test('a database from before them gets them once', () async {
    final tmp = await Directory.systemTemp.createTemp('siblings');
    addTearDown(() => tmp.delete(recursive: true));
    final file = File('${tmp.path}/v25.sqlite');
    final first = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    final all = await first.glossaryDao.getSystemEntries();
    await first.close();

    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) {
            raw.execute("DELETE FROM glossary_entries WHERE term = '兄貴'");
            raw.execute('PRAGMA user_version = 25');
          },
        ),
      ),
    );
    addTearDown(db.close);
    final after = await db.glossaryDao.getSystemEntries();
    expect(after, hasLength(all.length));
    final aniki = after.singleWhere((e) => e.term == '兄貴');
    expect(aniki.preferredEn, 'aniki');
    expect(aniki.uid, 'honorific-兄貴');
  });

  test('only the words with お get the o of onii-chan', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    for (final e in await db.glossaryDao.getSystemEntries()) {
      final english = e.preferredEn;
      if (!RegExp('^o?(nii|nee)').hasMatch(english)) continue;
      expect(
        english.startsWith('o'),
        e.term.startsWith('お'),
        reason: '${e.term}: $english',
      );
    }
  });

  test('a database with onii-chan for 兄ちゃん is corrected, and tells the '
      'other devices', () async {
    final tmp = await Directory.systemTemp.createTemp('siblings');
    addTearDown(() => tmp.delete(recursive: true));
    final file = File('${tmp.path}/v30.sqlite');
    final log = MemoryRowLog();
    RowSync syncOf(AppDatabase db, String device) =>
        RowSync(db, honyakuSyncTables(), device: device, log: log);
    Future<Map<String, String>> words(AppDatabase db) async => {
      for (final e in await db.glossaryDao.getSystemEntries())
        e.term: e.preferredEn,
    };
    const wrong =
        "UPDATE glossary_entries SET preferred_en = 'o' || preferred_en "
        "WHERE term IN ('兄ちゃん', '姉ちゃん')";

    // Two devices of before, in sync.
    final other = AppDatabase.connect(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(other.close);
    final old = AppDatabase.connect(DatabaseConnection(NativeDatabase(file)));
    for (final db in [old, other]) {
      await db.customStatement(wrong);
    }
    final oldSync = syncOf(old, 'a');
    final otherSync = syncOf(other, 'b');
    await oldSync.install();
    await otherSync.install();
    await oldSync.sync([libraryScope]);
    await otherSync.sync([libraryScope]);
    expect((await words(other))['兄ちゃん'], 'onii-chan');
    await old.close();

    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase(
          file,
          setup: (raw) => raw.execute('PRAGMA user_version = 30'),
        ),
      ),
    );
    addTearDown(db.close);
    final after = await words(db);
    expect(after['兄ちゃん'], 'nii-chan');
    expect(after['姉ちゃん'], 'nee-chan');
    expect(after['お兄ちゃん'], 'onii-chan');

    final sync = syncOf(db, 'a');
    await sync.install();
    await sync.sync([libraryScope]);
    await otherSync.sync([libraryScope]);
    expect((await words(other))['兄ちゃん'], 'nii-chan');
    expect((await words(other))['姉ちゃん'], 'nee-chan');
  });

  test('a series\' own entry goes before the built-in one', () {
    final own = GlossaryEntry(term: '兄貴', preferredEnglish: 'Boss');
    for (final glossary in [
      [_builtIn('兄貴', 'aniki'), own],
      [own, _builtIn('兄貴', 'aniki')],
    ]) {
      final relevant = TranslationEngine.filterRelevantGlossary(
        japaneseText: '兄貴、待ってくれ。',
        fullGlossary: glossary,
      );
      expect(relevant.map((e) => e.preferredEnglish), ['Boss']);
    }
  });

  group('the glossary check', () {
    List<TranslationIssue> check(
      String source,
      String translation, {
      List<GlossaryEntry> own = const [],
      LanguagePair languages = LanguagePair.japaneseToEnglish,
    }) => TranslationChecks.run(
      paired(source, translation).paragraphs,
      languages: languages,
      glossary: [
        _builtIn('お姉ちゃん', 'onee-chan'),
        _builtIn('姉ちゃん', 'nee-chan'),
        _builtIn('兄貴', 'aniki'),
        _builtIn('ちゃん', 'chan'),
        _builtIn('先生', 'sensei'),
        ...own,
      ],
    ).where((i) => i.code == 'glossary').toList();

    test('notes an onee-chan the model wrote as something else, once', () {
      final issues = check('「お姉ちゃん、待って」', '"Big sister, wait."');
      expect(issues.single.quote, 'お姉ちゃん');
      expect(issues.single.alias, 'c1.1');
      expect(check('兄貴は笑った。', 'My brother laughed.'), hasLength(1));
    });

    test('takes any spelling of it', () {
      for (final text in [
        '"Onee-chan, wait."',
        '"Nee-chan, wait."',
        '"Oneechan, wait."',
      ]) {
        expect(check('「お姉ちゃん、待って」', text), isEmpty, reason: text);
      }
    });

    test('leaves the other built-in honorifics and own entries alone', () {
      expect(check('先生と美咲ちゃんが来た。', 'The teacher and Misaki came.'), isEmpty);
      expect(
        check(
          '兄貴は笑った。',
          'Boss laughed.',
          own: [GlossaryEntry(term: '兄貴', preferredEnglish: 'Boss')],
        ),
        isEmpty,
      );
    });
  });
}
