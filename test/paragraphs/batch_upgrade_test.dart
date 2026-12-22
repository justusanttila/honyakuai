import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/batch_upgrade.dart';

const _schema26 = '''
  CREATE TABLE books (id TEXT NOT NULL PRIMARY KEY, title TEXT NOT NULL,
    author TEXT, language TEXT NOT NULL, epub_path TEXT, yaml_path TEXT,
    translated_title TEXT, translated_author TEXT,
    created_at INTEGER NOT NULL, last_accessed_at INTEGER NOT NULL);
  CREATE TABLE chapters (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    book_id TEXT NOT NULL REFERENCES books (id), chapter_index INTEGER NOT NULL,
    title TEXT NOT NULL, translated_title TEXT NOT NULL,
    html_prefix TEXT NOT NULL, html_suffix TEXT NOT NULL,
    source_href TEXT NOT NULL, original_filename TEXT, image_refs TEXT NOT NULL,
    translated_html TEXT NULL DEFAULT NULL, source_url TEXT, uid TEXT,
    UNIQUE (book_id, chapter_index));
  CREATE TABLE batches (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    book_id TEXT NOT NULL REFERENCES books (id), batch_index INTEGER NOT NULL,
    batch_type TEXT NOT NULL, original_text TEXT NOT NULL,
    translated_text TEXT NOT NULL, is_translated INTEGER NOT NULL DEFAULT 0,
    translated_at INTEGER, is_exported INTEGER NOT NULL DEFAULT 0,
    summary TEXT NOT NULL DEFAULT '', chapter_titles TEXT NOT NULL DEFAULT '[]',
    source_markdown TEXT NOT NULL DEFAULT '[]',
    translated_markdown TEXT NOT NULL DEFAULT '[]',
    review_status TEXT NOT NULL DEFAULT 'pending',
    issues TEXT NOT NULL DEFAULT '[]', revision INTEGER NOT NULL DEFAULT 0,
    uid TEXT, UNIQUE (book_id, batch_index));
  CREATE TABLE chapter_batch_junction (
    id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, chapter_id INTEGER NOT NULL,
    batch_id INTEGER NOT NULL, sequence_order INTEGER NOT NULL,
    part_number INTEGER, uid TEXT, UNIQUE (chapter_id, batch_id, part_number));
  CREATE TABLE glossary_entries (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    term TEXT NOT NULL, preferred_en TEXT NOT NULL, notes TEXT,
    priority INTEGER NOT NULL DEFAULT 0, aliases TEXT NOT NULL,
    last_seen_chapter TEXT, is_system INTEGER NOT NULL DEFAULT 0,
    updated_at INTEGER NOT NULL, project_id INTEGER, uid TEXT);
  CREATE TABLE ai_sessions (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
    book_id TEXT NOT NULL, kind TEXT NOT NULL,
    messages TEXT NOT NULL DEFAULT '[]', state TEXT NOT NULL DEFAULT '{}',
    active INTEGER NOT NULL DEFAULT 1, updated_at INTEGER NOT NULL);
  INSERT INTO books VALUES
    ('b', 'Book', NULL, 'ja', NULL, NULL, NULL, NULL, 0, 0);
  PRAGMA user_version = 26;
''';

class _Old {
  final _sql = StringBuffer(_schema26);
  var _chapters = 0;
  var _batches = 0;

  static String _q(String? s) =>
      s == null ? 'NULL' : "'${s.replaceAll("'", "''")}'";

  void chapter({String refs = '[]', String? translatedHtml}) {
    final n = _chapters++;
    _sql.write(
      'INSERT INTO chapters (id, book_id, chapter_index, title, '
      'translated_title, html_prefix, html_suffix, source_href, image_refs, '
      "translated_html) VALUES (${n + 1}, 'b', $n, 't', '', '', '', '', "
      '${_q(refs)}, ${_q(translatedHtml)});',
    );
  }

  void batch(
    List<(int, int?)> chapters,
    List<String> html, {
    List<String?>? source,
    List<String?>? translated,
    String oldTranslation = '',
    List<Map<String, String>> issues = const [],
  }) {
    final n = ++_batches;
    final done = source != null || oldTranslation.isNotEmpty;
    _sql.write(
      'INSERT INTO batches (id, book_id, batch_index, batch_type, '
      'original_text, translated_text, is_translated, source_markdown, '
      "translated_markdown, issues) VALUES ($n, 'b', $n, 'content', "
      '${_q(html.join('\n\n<!-- PAGE_SEPARATOR -->\n\n'))}, '
      '${_q(oldTranslation)}, ${done ? 1 : 0}, '
      '${_q(jsonEncode(source ?? []))}, ${_q(jsonEncode(translated ?? []))}, '
      '${_q(jsonEncode(issues))});',
    );
    for (final (i, (chapter, part)) in chapters.indexed) {
      _sql.write(
        'INSERT INTO chapter_batch_junction (chapter_id, batch_id, '
        'sequence_order, part_number) VALUES ($chapter, $n, $i, $part);',
      );
    }
  }

  void run(String sql) => _sql.write(sql);

  AppDatabase open() {
    final db = AppDatabase.connect(
      DatabaseConnection(
        NativeDatabase.memory(setup: (raw) => raw.execute('$_sql')),
      ),
    );
    addTearDown(db.close);
    return db;
  }
}

/// `source|translation` of each row; `+` before a joined one, `¶` after a
/// scene break.
Future<List<String>> rows(AppDatabase db, int chapter) async => [
  for (final p in await db.paragraphsDao.rowsOf(chapter))
    '${p.joined ? '+' : ''}${p.gapBefore ? '¶' : ''}'
        '${p.source}|${p.translation}',
];

void main() {
  test('a translated batch of two chapters becomes their paragraphs, with '
      'the readings the stored Markdown lacked', () async {
    final old = _Old()
      ..chapter()
      ..chapter()
      ..batch(
        [(1, null), (2, null)],
        [
          '<p><ruby>野<rt>の</rt>中<rt>なか</rt></ruby>が来た。</p>'
              '<p><br/></p><p><br/></p><p>「やあ」</p>',
          '<h1>二</h1><p>終わり。</p>',
        ],
        source: ['野中が来た。\n\n\n「やあ」', '# 二\n終わり。'],
        translated: ['Nonaka came.\n\n\n"Hey."', '# Two\nThe end.'],
        issues: [
          {
            'code': 'review',
            'severity': 'warning',
            'origin': 'review',
            'message': 'Flat',
            'alias': 'b1.4',
            'quote': 'end',
          },
        ],
      );
    final db = old.open();
    expect(await rows(db, 1), ['{野中|のなか}が来た。|Nonaka came.', '¶「やあ」|"Hey."']);
    expect(await rows(db, 2), ['# 二|# Two', '終わり。|The end.']);
    final note = (await db.paragraphsDao.notesOf(2)).single;
    expect(note.paragraphId, (await db.paragraphsDao.rowsOf(2)).last.id);
    expect((note.code, note.quote), ('review', 'end'));
    final counts = await db.paragraphsDao.countsOf('b');
    expect(counts.map((c) => c.isTranslated), [true, true]);
    expect(counts.map((c) => c.warnings), [0, 1]);
  });

  test(
    'lines the translation joined stay joined, each with its original',
    () async {
      final old = _Old()
        ..chapter()
        ..batch(
          [(1, null)],
          ['<p>隣の皆女の</p><p>子とは友人だ。</p><p>次。</p>'],
          source: ['隣の皆女の子とは友人だ。\n次。'],
          translated: ['We are friends.\nNext.'],
        );
      expect(await rows(old.open(), 1), [
        '隣の皆女の|We are friends.',
        '+子とは友人だ。|',
        '次。|Next.',
      ]);
    },
  );

  test('parts of a long chapter come together in order', () async {
    final old = _Old()
      ..chapter()
      ..batch([(1, 2)], ['<p>三。</p>'])
      ..batch(
        [(1, 1)],
        ['<p>一。</p><p>二。</p>'],
        source: ['一。\n二。'],
        translated: ['One.\nTwo.'],
      );
    final db = old.open();
    expect(await rows(db, 1), ['一。|One.', '二。|Two.', '三。|']);
    final counts = (await db.paragraphsDao.countsOf('b')).single;
    expect(counts.isPartlyTranslated, isTrue);
    expect(counts.paragraphCount, 3);
  });

  test('a paragraph that kept its Japanese is untranslated', () async {
    final old = _Old()
      ..chapter()
      ..batch(
        [(1, null)],
        ['<p>一。</p><p>二。</p>'],
        source: ['一。\n二。'],
        translated: ['One.\n二。'],
        issues: [
          {
            'code': 'paragraph_missing',
            'severity': 'error',
            'origin': 'check',
            'message': 'x',
            'alias': 'b1.2',
          },
        ],
      );
    final db = old.open();
    expect(await rows(db, 1), ['一。|One.', '二。|']);
    expect((await db.paragraphsDao.notesOf(1)).single.severity, 'error');
  });

  test('picture pages keep their picture, also one in an svg', () async {
    final old = _Old()
      ..chapter(refs: '["a.jpg"]')
      ..batch(
        [(1, null)],
        [
          '<div>{{IMG:0}}</div><svg viewBox="0 0 1 1">'
              '<image xlink:href="b.jpg"/></svg>',
        ],
        source: ['{{IMG:0}}'],
        translated: [null],
      );
    final db = old.open();
    expect((await rows(db, 1)).first, startsWith('{{IMG:0}}'));
    final chapter = (await db.chaptersDao.getChaptersByBook('b')).single;
    expect(jsonDecode(chapter.imageRefs), ['a.jpg', 'b.jpg']);
  });

  test('a translation from before Markdown pairs line by line, or stays '
      'readable where it cannot', () async {
    final old = _Old()
      ..chapter()
      ..chapter()
      ..batch(
        [(1, null)],
        ['<p>一。</p><p>二。</p>'],
        oldTranslation: '<p>One.</p><p>Two.</p>',
      )
      ..batch(
        [(2, null)],
        ['<p>一。</p><p>二。</p>'],
        oldTranslation: '<p>One.</p><p>And.</p><p>Two.</p>',
      );
    final db = old.open();
    expect(await rows(db, 1), ['一。|One.', '二。|Two.']);
    expect(await rows(db, 2), ['一。|One.\nAnd.', '二。|Two.']);
    expect((await db.paragraphsDao.notesOf(2)).single.code, 'old_translation');
  });

  test(
    'a web novel chapter whose Japanese is elsewhere lacks its source',
    () async {
      final old = _Old()
        ..chapter()
        ..batch([(1, null)], ['']);
      final counts = (await old.open().paragraphsDao.countsOf('b')).single;
      expect(counts.lacksSource, isTrue);
      expect(counts.isTranslated, isFalse);
    },
  );

  test('the old tables, columns and translator conversations are gone, and '
      'sync starts new logs for the books', () async {
    final old = _Old()
      ..chapter()
      ..batch([(1, null)], ['<p>一。</p>'])
      ..run('''
        INSERT INTO ai_sessions (book_id, kind, updated_at)
          VALUES ('b', 'translator', 0), ('b', 'editor', 0);
        CREATE TABLE sync_applying (one INTEGER PRIMARY KEY);
        CREATE TABLE sync_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE sync_outbox (seq INTEGER PRIMARY KEY AUTOINCREMENT,
          tbl TEXT NOT NULL, uid TEXT, op TEXT NOT NULL, cols TEXT NOT NULL,
          at INTEGER NOT NULL);
        CREATE TABLE sync_rows (tbl TEXT NOT NULL, uid TEXT NOT NULL,
          scope TEXT NOT NULL, PRIMARY KEY (tbl, uid));
        CREATE TABLE sync_clocks (tbl TEXT NOT NULL, uid TEXT NOT NULL,
          col TEXT NOT NULL, hlc TEXT NOT NULL, PRIMARY KEY (tbl, uid, col));
        CREATE TABLE sync_tombstones (tbl TEXT NOT NULL, uid TEXT NOT NULL,
          scope TEXT NOT NULL, hlc TEXT NOT NULL, PRIMARY KEY (tbl, uid));
        CREATE TABLE sync_pending (seq INTEGER PRIMARY KEY AUTOINCREMENT,
          id TEXT NOT NULL UNIQUE, scope TEXT NOT NULL, bytes BLOB NOT NULL);
        CREATE TABLE sync_scopes (scope TEXT PRIMARY KEY,
          position INTEGER NOT NULL);
        CREATE TABLE sync_parked (seq INTEGER PRIMARY KEY AUTOINCREMENT,
          scope TEXT NOT NULL, bytes BLOB NOT NULL);
        INSERT INTO sync_rows VALUES ('books', 'b', 'library'),
          ('chapters', 'b/chapter/0', 'b');
        INSERT INTO sync_scopes VALUES ('library', 4), ('b', 9);
        INSERT INTO sync_outbox (tbl, uid, op, cols, at)
          VALUES ('batches', 'b/batch/1', 'put', 'issues,', 1);
        CREATE TRIGGER sync_chapters_update AFTER UPDATE ON chapters
          WHEN OLD.translated_html IS NOT NEW.translated_html BEGIN
          SELECT 1; END;
      ''');
    final db = old.open();
    Future<List<Object?>> column(String sql) async => [
      for (final row in await db.customSelect(sql).get()) row.data.values.first,
    ];
    expect(
      await column(
        "SELECT name FROM sqlite_master WHERE name IN ('batches', "
        "'chapter_batch_junction', 'sync_chapters_update')",
      ),
      isEmpty,
    );
    expect(await column('SELECT kind FROM ai_sessions'), ['editor']);
    expect(await column('SELECT scope FROM sync_rows'), ['library']);
    expect(await column('SELECT scope FROM sync_scopes'), ['library']);
    expect(await column('SELECT seq FROM sync_outbox'), isEmpty);
    expect(await column('SELECT value FROM sync_meta'), [movedHere]);
    expect(
      await column(
        "SELECT name FROM pragma_table_info('glossary_entries') "
        "WHERE name IN ('reading', 'gender', 'last_seen_chapter')",
      ),
      unorderedEquals(['reading', 'gender']),
    );
  });
}
