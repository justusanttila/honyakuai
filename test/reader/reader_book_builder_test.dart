import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

ReaderSourceChapter chapter(
  int id,
  String title, {
  List<String> images = const [],
  String href = 'Text/ch.xhtml',
}) => ReaderSourceChapter(
  id: id,
  title: '第$id話',
  translatedTitle: title,
  sourceHref: href,
  imageRefs: images,
);

List<String> texts(ReaderChapter c) => [
  for (final b in c.blocks)
    if (b is ReaderTextBlock) b.text.plain,
];

void main() {
  test(
    'splits a batch of several chapters by page and joins a split chapter',
    () {
      final one = chapter(1, 'One');
      final two = chapter(2, 'Two');
      final book = buildReaderBook(
        title: 'Book',
        batches: [
          ReaderSourceBatch(
            batchIndex: 1,
            originalPages: const ['<p>あ</p>', '<p>い</p>'],
            document: BatchDocument(
              batchIndex: 1,
              sourcePages: const ['あ', 'い\nう'],
              translatedPages: const ['A.', 'I.\nU.'],
            ),
            chapters: [one, two],
          ),
          ReaderSourceBatch(
            batchIndex: 2,
            originalPages: const ['<p>え</p>'],
            document: BatchDocument(
              batchIndex: 2,
              sourcePages: const ['え'],
              translatedPages: const ['E.'],
            ),
            chapters: [two],
          ),
        ],
      );
      expect(book.chapters.map((c) => c.title), ['One', 'Two']);
      expect(texts(book.chapters[0]), ['One', 'A.']);
      expect(texts(book.chapters[1]), ['Two', 'I.', 'U.', 'E.']);
      final refs = [
        for (final b in book.chapters[1].blocks)
          if (b is ReaderTextBlock && b.ref != null) b.ref!.alias,
      ];
      // Numbers count across the batch's pages, as in Review & edit.
      expect(refs, ['b1.2', 'b1.3', 'b2.1']);
    },
  );

  test('leaves out chapters with nothing translated and counts them', () {
    final book = buildReaderBook(
      title: 'Book',
      batches: [
        ReaderSourceBatch(
          batchIndex: 1,
          originalPages: const ['<p>あ</p>'],
          document: BatchDocument(
            batchIndex: 1,
            sourcePages: const [],
            translatedPages: const [],
          ),
          chapters: [chapter(1, 'One')],
        ),
        ReaderSourceBatch(
          batchIndex: 2,
          originalPages: const ['<p>い</p>'],
          document: BatchDocument(
            batchIndex: 2,
            sourcePages: const ['い'],
            translatedPages: const ['I.'],
          ),
          chapters: [chapter(2, 'Two')],
        ),
      ],
    );
    expect(book.chapters.map((c) => c.key), ['c2']);
    expect(book.untranslatedChapters, 1);
  });

  test('finds pictures in text, image-only pages and SVG covers', () {
    final c = chapter(
      1,
      'One',
      images: ['../Images/p1.jpg', 'https://example.com/x.png'],
      href: 'Text/ch1.xhtml',
    );
    final book = buildReaderBook(
      title: 'Book',
      batches: [
        ReaderSourceBatch(
          batchIndex: 1,
          originalPages: const [
            '<p>{{IMG:0}}</p>',
            '<p>文</p>',
            '<svg><image width="1" xlink:href="../Images/p2.jpg"/></svg>',
          ],
          document: BatchDocument(
            batchIndex: 1,
            sourcePages: const ['{{IMG:0}}', '文{{IMG:1}}後', ''],
            translatedPages: const [null, 'Text {{IMG:1}} after', null],
          ),
          chapters: [c],
        ),
      ],
    );
    final blocks = book.chapters.single.blocks;
    final images = [
      for (final b in blocks)
        if (b is ReaderImageBlock) (b.image.key, b.fullPage),
    ];
    expect(images, [
      ('Images/p1.jpg', true),
      ('https://example.com/x.png', false),
      ('Images/p2.jpg', true),
    ]);
    expect(texts(book.chapters.single), ['One', 'Text', 'after']);
  });

  test('marks flagged paragraphs, headings and scene breaks', () {
    final book = buildReaderBook(
      title: 'Book',
      batches: [
        ReaderSourceBatch(
          batchIndex: 3,
          originalPages: const ['<p>x</p>'],
          document: BatchDocument(
            batchIndex: 3,
            sourcePages: const ['# 見出し\n一\n◇◇◇'],
            translatedPages: const ['# Heading\nOne.\n◇◇◇'],
          ),
          chapters: [chapter(1, '')],
          issues: const [
            TranslationIssue(
              code: readerFlagCode,
              severity: IssueSeverity.warning,
              origin: IssueOrigin.note,
              message: 'Flagged while reading',
              alias: 'b3.2',
            ),
          ],
        ),
      ],
    );
    final blocks = book.chapters.single.blocks.cast<ReaderTextBlock>().skip(1);
    // Without a translated title the Japanese one heads the chapter.
    expect(book.chapters.single.title, '第1話');
    expect(blocks.map((b) => b.kind), [
      TextBlockKind.heading,
      TextBlockKind.paragraph,
      TextBlockKind.centered,
    ]);
    expect(blocks.map((b) => b.flagged), [false, true, false]);
  });

  test('reads batches translated before Markdown was kept', () {
    final book = buildReaderBook(
      title: 'Book',
      batches: [
        ReaderSourceBatch(
          batchIndex: 1,
          originalPages: const ['<p>あ</p>'],
          document: BatchDocument(
            batchIndex: 1,
            sourcePages: const [],
            translatedPages: const [],
          ),
          chapters: [chapter(1, 'One')],
          legacyPages: const ['<p>Old <em>text</em>.</p><p>More.</p>'],
        ),
      ],
    );
    expect(texts(book.chapters.single), ['One', 'Old text.', 'More.']);
    final paragraph = book.chapters.single.blocks[1] as ReaderTextBlock;
    expect(paragraph.ref, isNull);
  });

  test('silent dialogue is not taken for a scene break', () {
    for (final line in ['* * *', '◇◇◇', '＊＊＊', '◆　◆　◆', '-----']) {
      expect(isSceneBreak(line), isTrue, reason: line);
    }
    for (final line in [
      '"........"',
      '“……”',
      '「……」',
      '『……！？』',
      '(...)',
      '……',
      '...!?',
      "'...'",
    ]) {
      expect(isSceneBreak(line), isFalse, reason: line);
    }
  });
}
