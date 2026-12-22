import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/batch_estimates.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';

/// Chapter [i], [lines] paragraphs of about 25 answer tokens each.
TranslatableChapter chapter(int i, int lines) => TranslatableChapter(
  id: 'ch_${i.toString().padLeft(3, '0')}',
  title: '第$i話',
  htmlContent: [
    for (var j = 0; j < lines; j++)
      '<p class="calibre1">第$i話の$j行目。彼は静かに尋ねた。窓の外では雨が降り続いていた。</p>',
  ].join('\n\n'),
  pageType: 'chapter',
  sourceHref: 'ch_$i.xhtml',
);

void main() {
  late AppDatabase db;
  const bookId = 'file-book';

  setUp(
    () => db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory())),
  );
  tearDown(() => db.close());

  test('each stored batch is measured as batches are sized', () async {
    final repo = TranslationRepository(db: db);
    final chapters = [chapter(0, 10), chapter(1, 40), chapter(2, 20)];
    final ids = await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: {'title': '本', 'author': '作者'},
    );
    final measure = BatchMeasure(maxAnswerTokens: 1000);
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: chapters,
      bookTitle: '本',
      bookAuthor: '作者',
      measure: measure,
      oneChapterPerContentBatch: true,
    );
    await repo.saveBatchesBulk(
      bookId: bookId,
      batches: batches,
      chapterIdMap: ids,
    );
    final rows = await db
        .customSelect(
          "SELECT batch_index, original_text FROM batches "
          "WHERE book_id = ? AND batch_type = 'content' ORDER BY batch_index",
          variables: [Variable.withString(bookId)],
        )
        .get();
    expect(rows, hasLength(3));
    // A web novel batch whose Japanese is still on another device.
    final missing = rows.last.read<int>('batch_index');
    await db.customStatement(
      "UPDATE batches SET original_text = '' WHERE book_id = ? "
      'AND batch_index = ?',
      [bookId, missing],
    );

    final estimates = await BatchEstimates.forBook(db, bookId, measure);

    final first = rows[0].read<int>('batch_index');
    final second = rows[1].read<int>('batch_index');
    expect(
      estimates.of(first),
      measure.answerTokens(rows[0].read<String>('original_text')),
    );
    // Four times the paragraphs, about four times the tokens.
    expect(estimates.of(second) / estimates.of(first), closeTo(4, 0.3));
    expect(estimates.answerTokens.containsKey(missing), isFalse);
    expect(estimates.of(missing), greaterThan(0));
  });

  test('a chapter split into three batches counts all three, also when only '
      'they are measured', () async {
    final repo = TranslationRepository(db: db);
    final chapters = [chapter(0, 240), chapter(1, 20)];
    final ids = await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: {'title': '本', 'author': '作者'},
    );
    final measure = BatchMeasure(maxAnswerTokens: 2500);
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: chapters,
      bookTitle: '本',
      bookAuthor: '作者',
      measure: measure,
      oneChapterPerContentBatch: true,
    );
    await repo.saveBatchesBulk(
      bookId: bookId,
      batches: batches,
      chapterIdMap: ids,
    );
    final all = await BatchEstimates.forBook(db, bookId, measure);
    final parts = [1, 2, 3];
    final some = await BatchEstimates.forBook(
      db,
      bookId,
      measure,
      only: parts.toSet(),
    );
    expect(all.of(4), greaterThan(0), reason: 'the short chapter is batch 4');
    expect(some.total(parts), all.total(parts));
    expect(
      some.total(parts),
      closeTo(measure.answerTokens(chapters.first.htmlContent), 200),
    );
    expect(some.total(parts), greaterThan(2 * some.of(1)));
  });
}
