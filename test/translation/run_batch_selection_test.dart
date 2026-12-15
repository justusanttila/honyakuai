import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart';
import 'package:honyakuai/features/translation/domain/run/run_batch_selection.dart';

TranslatableChapter _chapter(int i) => TranslatableChapter(
  id: 'chapter_$i',
  title: '$i',
  htmlContent: '',
  pageType: 'chapter',
  sourceHref: 'ch_$i.xhtml',
);

TranslationBatch _batch(int index, List<int> chapters, {String? type}) =>
    TranslationBatch(
      id: index,
      label: 'Batch ${index + 1}',
      pageIds: [for (final c in chapters) 'chapter_$c'],
      chapters: [for (final c in chapters) _chapter(c)],
      pageCount: chapters.length,
      approxContentLength: 0,
      batchType: type ?? 'content',
      batchIndex: index,
    );

/// Book details, then chapters 0 and 1 together, then chapter 2.
final _book = [
  _batch(0, const [], type: 'metadata'),
  _batch(1, const [0, 1]),
  _batch(2, const [2]),
];

RunBatchSelection _pick({
  List<int> chapters = const [],
  bool wholeBook = false,
  bool metadata = false,
  Set<int> translated = const {},
  Set<int> failed = const {},
  Set<int>? only,
  bool skipTranslated = false,
}) => RunBatchSelection.pick(
  allBatches: _book,
  chapterIndices: chapters,
  wholeBook: wholeBook,
  translateMetadata: metadata,
  translated: translated,
  failed: failed,
  onlyBatchIds: only,
  skipTranslated: skipTranslated,
);

List<int> _ids(List<TranslationBatch> batches) => [
  for (final b in batches) b.id,
];

void main() {
  test('takes only the chosen chapters of a batch', () {
    final picked = _pick(chapters: [1]);
    expect(_ids(picked.batches), [1]);
    expect(picked.batches.single.chapters.map((c) => c.id), ['chapter_1']);
  });

  test('the whole book takes every chapter, and the details first when '
      'asked for', () {
    expect(_ids(_pick(wholeBook: true).batches), [1, 2]);
    expect(_ids(_pick(wholeBook: true, metadata: true).batches), [0, 1, 2]);
    expect(
      _ids(_pick(wholeBook: true, metadata: true, translated: {0}).batches),
      [1, 2],
    );
  });

  test('translated batches are translated again, or skipped', () {
    final again = _pick(wholeBook: true, translated: {1});
    expect(_ids(again.batches), [1, 2]);
    expect(_ids(again.toReset), [1]);

    final skipped = _pick(
      wholeBook: true,
      translated: {1},
      skipTranslated: true,
    );
    expect(_ids(skipped.batches), [2]);
    expect(skipped.toReset, isEmpty);
  });

  test('a failed batch is taken even when it reads as translated', () {
    final picked = _pick(
      wholeBook: true,
      translated: {1},
      failed: {1},
      skipTranslated: true,
    );
    expect(_ids(picked.batches), [1, 2]);
    expect(picked.toReset, isEmpty);
  });

  test('a retry keeps only the batches it names', () {
    expect(_ids(_pick(wholeBook: true, only: {2}).batches), [2]);
  });
}
