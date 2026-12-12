import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/batch_resplit.dart';
import 'package:honyakuai/features/translation/domain/services/constants.dart';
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
  late TranslationRepository repo;
  const bookId = 'file-book';

  setUp(() {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = TranslationRepository(db: db);
  });
  tearDown(() => db.close());

  BatchMeasure measure(int tokens) => BatchMeasure(maxAnswerTokens: tokens);

  /// Stores [chapters] split for [tokens] answer tokens, as opening a book
  /// does.
  Future<void> load(
    List<TranslatableChapter> chapters,
    int tokens, {
    String id = bookId,
    bool webNovel = false,
  }) async {
    final ids = await repo.saveChaptersBulk(
      bookId: id,
      chapters: chapters,
      bookMetadata: {'title': '本', 'author': '作者'},
    );
    if (webNovel) {
      await db.customStatement(
        "UPDATE books SET input_style = 'syosetu_html' WHERE id = ?",
        [id],
      );
    }
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: chapters,
      bookTitle: '本',
      bookAuthor: '作者',
      measure: measure(tokens),
      oneChapterPerContentBatch: webNovel,
    );
    await repo.saveBatchesBulk(bookId: id, batches: batches, chapterIdMap: ids);
  }

  /// Each content batch's number and pages, `3` for chapter 3 and `3.2`
  /// for its second part.
  Future<List<Batch>> outline([String id = bookId]) async {
    final rows = await db
        .customSelect(
          'SELECT b.batch_index, c.chapter_index, j.part_number '
          'FROM batches b JOIN chapter_batch_junction j ON j.batch_id = b.id '
          'JOIN chapters c ON c.id = j.chapter_id '
          "WHERE b.book_id = ? AND b.batch_type = 'content' "
          'ORDER BY b.batch_index, j.sequence_order',
          variables: [Variable.withString(id)],
        )
        .get();
    final result = <Batch>[];
    for (final row in rows) {
      final index = row.read<int>('batch_index');
      final part = row.readNullable<int>('part_number');
      final page =
          '${row.read<int>('chapter_index')}'
          '${part == null ? '' : '.$part'}';
      if (result.isEmpty || result.last.index != index) {
        result.add(Batch(index, [page]));
      } else {
        result.last.pages.add(page);
      }
    }
    return result;
  }

  /// The paragraphs of the book's content batches, in order.
  Future<List<String>> paragraphs([String id = bookId]) async {
    final batches = await db
        .customSelect(
          'SELECT original_text FROM batches WHERE book_id = ? '
          "AND batch_type = 'content' ORDER BY batch_index",
          variables: [Variable.withString(id)],
        )
        .get();
    return [
      for (final b in batches)
        ...RegExp(
          '<p[^>]*>(.*?)</p>',
        ).allMatches(b.read<String>('original_text')).map((m) => m.group(1)!),
    ];
  }

  Future<void> markTranslated(int batchIndex) => db.customStatement(
    "UPDATE batches SET is_translated = 1, translated_text = '<p>done</p>', "
    "translated_markdown = '[\"done\"]' WHERE book_id = ? AND batch_index = ?",
    [bookId, batchIndex],
  );

  test('a smaller size splits the untranslated end of the book into more '
      'batches, keeping every paragraph in order', () async {
    final chapters = [for (var i = 0; i < 6; i++) chapter(i, 40)];
    await load(chapters, 6000);
    final before = await paragraphs();
    final start = await outline();

    final result = await BatchResplit(db).run(bookId, measure(500));

    expect(result.changed, isTrue);
    final after = await outline();
    expect(after.length, greaterThan(start.length + 6));
    // Numbered on from the batches the book had.
    expect(
      [for (final b in after) b.index],
      [for (var i = 0; i < after.length; i++) after.first.index + i],
    );
    expect(await paragraphs(), before);

    // Splitting again with the same size changes nothing.
    final again = await BatchResplit(db).run(bookId, measure(500));
    expect(again.changed, isFalse);
    expect(await outline(), after);
  });

  test('a chapter split into parts is joined back when a larger size has '
      'room for it', () async {
    await load([chapter(0, 60), chapter(1, 5)], 1000);
    expect((await outline()).first.pages, ['0.1']);
    final before = await paragraphs();

    await BatchResplit(db).run(bookId, measure(6000));

    expect(
      [for (final b in await outline()) b.pages],
      [
        ['0', '1'],
      ],
    );
    expect(await paragraphs(), before);
  });

  test('translated batches never change; between them a stretch is split '
      'again only into as many batches as it has', () async {
    final chapters = [for (var i = 0; i < 8; i++) chapter(i, 20)];
    await load(chapters, 1000);
    final start = await outline();
    // Translated: the first and the last content batch.
    await markTranslated(start.first.index);
    await markTranslated(start.last.index);
    final translated = await db
        .customSelect(
          'SELECT id, batch_index, original_text FROM batches '
          'WHERE book_id = ? AND is_translated = 1 ORDER BY batch_index',
          variables: [Variable.withString(bookId)],
        )
        .get();

    // More batches would not fit between the translated ones.
    final smaller = await BatchResplit(db).run(bookId, measure(500));
    expect(smaller.changed, isFalse);
    expect(smaller.skippedRuns, 1);
    expect(await outline(), start);

    // Fewer do: they take the stretch's first numbers, the rest go.
    final larger = await BatchResplit(db).run(bookId, measure(6000));
    expect(larger.changed, isTrue);
    final after = await outline();
    expect(after.first, start.first);
    expect(after.last, start.last);
    expect(after.length, lessThan(start.length));
    expect(after[1].index, start[1].index);
    expect(
      [for (final b in after.skip(1).take(after.length - 2)) ...b.pages],
      [
        for (final b in start.skip(1).take(start.length - 2)) ...b.pages,
      ].map((p) => p.split('.').first).toSet().toList(),
    );
    final stillTranslated = await db
        .customSelect(
          'SELECT id, batch_index, original_text FROM batches '
          'WHERE book_id = ? AND is_translated = 1 ORDER BY batch_index',
          variables: [Variable.withString(bookId)],
        )
        .get();
    expect(
      [for (final r in stillTranslated) r.data],
      [for (final r in translated) r.data],
    );
  });

  test(
    'a part of a chapter whose other part is translated stays as it is',
    () async {
      await load([chapter(0, 60), chapter(1, 5)], 1000);
      final start = await outline();
      expect(start.first.pages, ['0.1']);
      await markTranslated(start.first.index);

      await BatchResplit(db).run(bookId, measure(6000));

      final after = await outline();
      expect(after.first, start.first);
      // The other parts of chapter 0 keep their numbers; chapter 1 joins
      // the last of them.
      expect(after.skip(1).expand((b) => b.pages).toList(), [
        for (final b in start.skip(1)) ...b.pages,
      ]);
      expect(after.last.pages, contains('1'));
    },
  );

  test('a web novel keeps one chapter per batch, splits a long one into '
      'parts, and marks what it split again', () async {
    const novel = 'syosetu-n0001aa';
    await load(
      [chapter(0, 5), chapter(1, 60), chapter(2, 5)],
      6000,
      id: novel,
      webNovel: true,
    );
    expect(
      [for (final b in await outline(novel)) b.pages],
      [
        ['0'],
        ['1'],
        ['2'],
      ],
    );
    final before = await paragraphs(novel);

    await BatchResplit(db).run(novel, measure(1000));

    final after = [for (final b in await outline(novel)) b.pages];
    expect(after.first, ['0']);
    expect(after.last, ['2']);
    expect(after.length, greaterThan(3));
    for (final pages in after.skip(1).take(after.length - 2)) {
      expect(pages.single, startsWith('1.'));
    }
    expect(await paragraphs(novel), before);
    final texts = await db
        .customSelect(
          'SELECT original_text FROM batches WHERE book_id = ? '
          "AND batch_type = 'content'",
          variables: [Variable.withString(novel)],
        )
        .get();
    for (final t in texts) {
      final text = t.read<String>('original_text');
      expect(text, startsWith(BatchResplit.marker));
      expect(batchPageSeparatorRegex.hasMatch(text), isFalse);
    }
  });

  test('batches with anything on them are left alone', () async {
    await load([for (var i = 0; i < 4; i++) chapter(i, 20)], 1000);
    final start = await outline();
    // A failed answer kept for review.
    await db.customStatement(
      "UPDATE batches SET issues = '[{\"code\":\"x\"}]' "
      'WHERE book_id = ? AND batch_index = ?',
      [bookId, start.last.index],
    );

    await BatchResplit(db).run(bookId, measure(6000));

    expect((await outline()).last, start.last);
  });
}

/// A batch's number and its pages, compared by value.
class Batch {
  Batch(this.index, this.pages);

  final int index;
  final List<String> pages;

  @override
  bool operator ==(Object other) =>
      other is Batch &&
      other.index == index &&
      other.pages.join(',') == pages.join(',');

  @override
  int get hashCode => Object.hash(index, pages.join(','));

  @override
  String toString() => '$index:${pages.join(',')}';
}
