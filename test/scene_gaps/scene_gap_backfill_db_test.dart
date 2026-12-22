import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/input/domain/scene_gap_backfill.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';

import '../helpers/texts.dart';

const _file = '''
<html><head><title>本</title></head><body>
<article class="p-novel">
<h1 class="p-novel__title p-novel__title--rensai">一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">
<p id="L1">朝だった。</p>
<p id="L2"><br /></p>
<p id="L3"><br /></p>
<p id="L4">夜になった。</p>
</div></div></article></body></html>''';

void main() {
  test('an older translated chapter gets its break in source, '
      'translation and export', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final dir = await Directory.systemTemp.createTemp('gaps');
    try {
      await db.seedBook('b');
      final chapter = await db.seedChapter('b', 0, [
        ('朝だった。', 'It was morning.'),
        ('夜になった。', 'Night came.'),
      ]);
      final path = '${dir.path}/novel.html';
      await File(path).writeAsString(_file);

      expect(await SceneGapBackfill.run(db, 'b', path), 1);
      final rows = await db.paragraphsDao.rowsOf(chapter);
      expect([for (final row in rows) row.gapBefore], [false, true]);
      final text = await db.chapterText(chapter);
      expect(text!.renderTranslation(), contains('<br/>\n<br/>'));
      // Running again changes nothing.
      expect(await SceneGapBackfill.run(db, 'b', path), 0);
    } finally {
      await db.close();
      await dir.delete(recursive: true);
    }
  });
}
