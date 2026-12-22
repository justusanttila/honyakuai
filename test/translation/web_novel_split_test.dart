import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/batch_resplit.dart';
import 'package:honyakuai/features/translation/domain/services/markdown_converter.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';

/// The text of line [i]; every few lines somebody speaks.
String _line(int i) =>
    i % 7 == 3 ? '「第$i行目だ。早く来い！」' : '第$i行目。彼は静かに尋ねた。窓の外では雨が降り続いていた。';

/// A Narou chapter of [lines] lines as the import makes it.
TranslatableChapter _chapter(int lines) {
  final body = [
    for (var i = 0; i < lines; i++) '<p id="L$i">${_line(i)}</p>',
  ].join('\n');
  final page = SyosetuHtmlParser().parseContent(
    '<html><head><title>本</title></head><body><article class="p-novel">'
    '<h1 class="p-novel__title p-novel__title--rensai">第一話</h1>'
    '<div class="p-novel__body"><div class="js-novel-text p-novel__text">'
    '$body</div></div></article></body></html>',
  );
  final html = page.chapters.single.htmlContent;
  return TranslatableChapter(
    id: 'ch_000',
    title: '第一話',
    htmlContent: html,
    pageType: 'chapter',
    sourceHref: 'ch_0.xhtml',
  );
}

List<String> _lines(String html) => [
  for (final line in MarkdownConverter.htmlToMarkdown(html).split('\n'))
    if (line.trim().isNotEmpty) line.trim(),
];

void main() {
  final measure = BatchMeasure(maxAnswerTokens: 2000);

  test('a long web novel chapter is cut between lines, never in a tag or a '
      'sentence', () {
    for (var count = 300; count < 380; count += 9) {
      final chapter = _chapter(count);
      final parts = [
        for (final batch in EpubBatchBuilder().buildContentBatches(
          pages: [chapter],
          measure: measure,
          firstIndex: 0,
          oneChapterPerContentBatch: true,
        ))
          batch.chapters.single.htmlContent,
      ];
      expect(parts.length, greaterThan(2));
      expect(parts.join(), chapter.htmlContent);
      expect(
        [for (final part in parts) ..._lines(part)],
        [for (var i = 0; i < count; i++) _line(i)],
      );
      for (final part in parts) {
        expect(measure.answerTokens(part), lessThanOrEqualTo(2100));
      }
    }
  });

  test('half tags at the ends of a part do not show', () {
    for (final (html, text) in [
      ('p>彼は来た。</p>', '彼は来た。'),
      ('an>彼は来た。</p>', '彼は来た。'),
      ('pan id="L12">彼は来た。</span></p>', '彼は来た。'),
      ('2">彼は来た。</span></p>', '彼は来た。'),
      ('<p>彼は来た。</sp', '彼は来た。'),
      ('<p>彼は来た。<br><span id="L1', '彼は来た。'),
      ('<p>彼は来た。<', '彼は来た。'),
      ('<p>彼は来た。<\n/p><p>雨。</p>', '彼は来た。\n雨。'),
    ]) {
      expect(_lines(html).join('\n'), text, reason: html);
    }
  });

  test('the novel\'s own angle brackets still show', () {
    expect(_lines('<p>&lt;火球&gt;を放つ。</p><p>&gt;引用</p><p>a &lt; b</p>'), [
      '<火球>を放つ。',
      '>引用',
      'a < b',
    ]);
  });

  test('an untranslated chapter an older version cut in its tags is put '
      'right', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final repo = TranslationRepository(db: db);
    final chapter = _chapter(320);
    final html = chapter.htmlContent;
    final ids = await repo.saveChaptersBulk(
      bookId: 'novel',
      chapters: [chapter],
      bookMetadata: {'title': '本', 'author': '作者'},
    );
    await db.customStatement(
      "UPDATE books SET input_style = 'syosetu_html' WHERE id = 'novel'",
    );
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: [chapter],
      bookTitle: '本',
      bookAuthor: '作者',
      measure: measure,
      oneChapterPerContentBatch: true,
    );
    await repo.saveBatchesBulk(
      bookId: 'novel',
      batches: batches,
      chapterIdMap: ids,
    );
    Future<List<QueryRow>> stored() => db
        .customSelect(
          "SELECT id, original_text FROM batches WHERE batch_type = 'content' "
          'ORDER BY batch_index',
        )
        .get();

    // Cut inside a tag and inside a sentence, one part already split again
    // once with a line break left in a tag and in a sentence.
    final rows = await stored();
    final cuts = [0];
    for (var i = 1; i < rows.length; i++) {
      final near = html.length * i ~/ rows.length;
      cuts.add(i.isOdd ? html.indexOf('<span', near) + 3 : near);
    }
    cuts.add(html.length);
    for (var i = 0; i < rows.length; i++) {
      var part = html.substring(cuts[i], cuts[i + 1]);
      if (i == 0) {
        part = part.replaceFirst('<br>', '<\nbr>').replaceFirst('静かに', '静\nかに');
        part = '${BatchResplit.marker}\n$part';
      }
      await db.customStatement(
        'UPDATE batches SET original_text = ? WHERE id = ?',
        [part, rows[i].read<int>('id')],
      );
    }

    final result = await BatchResplit(db).run('novel', measure);
    expect(result.changed, isTrue);
    expect(
      [
        for (final row in await stored())
          ..._lines(
            row
                .read<String>('original_text')
                .replaceAll(BatchResplit.marker, ''),
          ),
      ],
      [for (var i = 0; i < 320; i++) _line(i)],
    );
    expect((await BatchResplit(db).run('novel', measure)).changed, isFalse);
  });
}
