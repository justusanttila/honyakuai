import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/input/domain/scene_gap_backfill.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

/// A chapter as the import stored it before scene breaks were kept.
const _oldHtml =
    '<p><span id="L1">朝だった。</span></p>'
    '<p><span id="L4">夜になった。</span></p>';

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
      final repo = TranslationRepository(db: db);
      final chapters = [
        const TranslatableChapter(
          id: 'chapter_0',
          title: '一話',
          htmlContent: _oldHtml,
          htmlPrefix: '',
          htmlSuffix: '',
          imageRefs: [],
          originalFilename: 'chapter_0.xhtml',
          pageType: 'chapter',
          sourceHref: 'chapter_0.xhtml',
        ),
      ];
      final ids = await repo.saveChaptersBulk(
        bookId: 'b',
        chapters: chapters,
        bookMetadata: const {'title': '本', 'author': '誰'},
      );
      await repo.saveBatchesBulk(
        bookId: 'b',
        batches: await EpubBatchBuilder().buildTranslationBatches(
          allPages: chapters,
          bookTitle: '本',
          bookAuthor: '誰',
          oneChapterPerContentBatch: true,
        ),
        chapterIdMap: ids,
      );
      final content = (await db.batchesDao.getBatchesByBook(
        'b',
      )).firstWhere((b) => b.batchType == 'content');
      await (db.update(
        db.batches,
      )..where((b) => b.id.equals(content.id))).write(
        BatchesCompanion(
          isTranslated: const Value(true),
          sourceMarkdown: Value(jsonEncode(['朝だった。\n夜になった。'])),
          translatedMarkdown: Value(
            jsonEncode(['It was morning.\nNight came.']),
          ),
        ),
      );
      final path = '${dir.path}/novel.html';
      await File(path).writeAsString(_file);

      expect(await SceneGapBackfill.run(db, 'b', path), 1);
      final row = (await db.batchesDao.getBatchesByBook(
        'b',
      )).firstWhere((b) => b.id == content.id);
      expect(jsonDecode(row.sourceMarkdown), ['朝だった。\n\n\n夜になった。']);
      expect(jsonDecode(row.translatedMarkdown), [
        'It was morning.\n\n\nNight came.',
      ]);
      expect(row.translatedText, contains('<br/>\n<br/>'));
      // Running again changes nothing.
      expect(await SceneGapBackfill.run(db, 'b', path), 0);
    } finally {
      await db.close();
      await dir.delete(recursive: true);
    }
  });
}
