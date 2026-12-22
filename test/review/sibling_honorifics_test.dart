import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/language/language_profile.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_checks.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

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
      BatchDocument(
        batchIndex: 1,
        sourcePages: [source],
        translatedPages: [translation],
      ),
      languages: languages,
      glossary: [
        _builtIn('お姉ちゃん', 'onee-chan'),
        _builtIn('姉ちゃん', 'onee-chan'),
        _builtIn('兄貴', 'aniki'),
        _builtIn('ちゃん', 'chan'),
        _builtIn('先生', 'sensei'),
        ...own,
      ],
    ).where((i) => i.code == 'glossary').toList();

    test('notes an onee-chan the model wrote as something else, once', () {
      final issues = check('「お姉ちゃん、待って」', '"Big sister, wait."');
      expect(issues.single.quote, 'お姉ちゃん');
      expect(issues.single.alias, 'b1.1');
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
