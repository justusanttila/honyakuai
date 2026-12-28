import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/glossary/data/repositories/glossary_repository.dart';
import 'package:honyakuai/features/glossary/domain/services/glossary_yaml.dart';

void main() {
  const yaml = GlossaryYaml();

  group('a file', () {
    String written(List<GlossaryEntry> entries) => yaml.encode(
      yaml.toYamlMap(
        title: 'T',
        author: 'A',
        summary: const BookSummary(),
        entries: entries,
      ),
    );

    for (final text in [
      'Demon King',
      'Called "the Fool", by friends',
      r'back\slash, x',
      '- dash',
      'Title:',
      '#1 Guild',
      '"Quoted"',
      "'Tis",
      'null',
      '~',
      'yes',
      '100',
      '0x1F',
      'a: "b"',
      'one\n\n  two\nthree',
      ' spaces ',
      '=',
      '2026-01-01',
      'a\tb',
      '「あ」…',
    ]) {
      test('gives back ${text.replaceAll('\n', r'\n')} as it was', () {
        final entry = yaml
            .parse(
              written([
                GlossaryEntry(
                  term: text,
                  preferredEnglish: text,
                  reading: text,
                  notes: text,
                  aliases: [text, 'b'],
                  gender: 'female',
                  priority: 3,
                  updatedAt: DateTime(2026),
                ),
                GlossaryEntry(term: '魔王', preferredEnglish: 'Demon King'),
              ]),
            )
            .entries
            .first;

        expect(entry.term, text);
        expect(entry.preferredEnglish, text);
        expect(entry.reading, text);
        expect(entry.notes, text);
        expect(entry.aliases, [text, 'b']);
        expect(entry.gender, 'female');
        expect(entry.priority, 3);
        expect(entry.updatedAt, DateTime(2026));
      });
    }

    test('with an empty glossary reads as one', () {
      expect(yaml.parse(written([])).entries, isEmpty);
    });

    test('older versions wrote without escaping can be read', () {
      final entries = yaml.parse('''
glossary:
  - term: 愚者
    preferred_en: "Called "the Fool", by friends"
    notes: - dash
    priority: 0
    updated_at: "2026-01-01T00:00:00.000"

  - term: 店
    preferred_en: "Title: Shop"
    aliases:
      - "a, "b""
      - 'Tis
''').entries;

      expect(entries.map((e) => e.preferredEnglish), [
        'Called "the Fool", by friends',
        'Title: Shop',
      ]);
      expect(entries.first.notes, '- dash');
      expect(entries.last.aliases, ['a, "b"', "'Tis"]);
    });

    test('written by hand may have numbers and one alias', () {
      final entry = yaml
          .parse('''
glossary:
  - term: 100
    preferred_en: 7
    aliases: Hundred
    updated_at: yesterday
''')
          .entries
          .single;

      expect(entry.term, '100');
      expect(entry.preferredEnglish, '7');
      expect(entry.aliases, ['Hundred']);
    });

    test('that holds something else is refused', () {
      for (final text in ['', 'just text', 'name: app\nversion: 1', '- a']) {
        expect(() => yaml.parse(text), throwsFormatException, reason: text);
      }
    });
  });

  group('importing', () {
    late AppDatabase db;
    late Directory dir;
    setUp(() async {
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      dir = await Directory.systemTemp.createTemp('glossary');
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    Future<int> import(int project, String text) async {
      final file = File('${dir.path}/g.yaml');
      await file.writeAsString(text);
      return GlossaryRepository(
        database: db,
      ).importFromYaml(file.path, projectId: project);
    }

    test('keeps your own word for a built-in honorific', () async {
      final project = await db.projectsDao.ensureProject();
      final builtIn = (await db.glossaryDao.getSystemEntries()).first;

      final added = await import(
        project,
        'glossary:\n  - term: ${builtIn.term}\n    preferred_en: Mine\n',
      );

      expect(added, 1);
      final own = await db.glossaryDao.getProjectUserEntries(project);
      expect(own.single.preferredEn, 'Mine');
    });

    test('tells entries without a term apart by their word', () async {
      final project = await db.projectsDao.ensureProject();
      await db.glossaryDao.upsertEntry(
        GlossaryEntriesCompanion.insert(
          term: '',
          preferredEn: 'Guild',
          aliases: const [],
          updatedAt: DateTime(2026),
          projectId: Value(project),
        ),
      );

      final added = await import(project, '''
glossary:
  - preferred_en: Guild
  - preferred_en: Party
  - term: 王
    preferred_en: King
  - term: 王
    preferred_en: Ruler
''');

      expect(added, 2);
      final own = await db.glossaryDao.getProjectUserEntries(project);
      expect(own.map((e) => e.preferredEn), ['Guild', 'Party', 'King']);
    });
  });
}
