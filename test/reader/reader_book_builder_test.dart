import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/daos/bookmarks_dao.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_bookmarks.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';

import '../helpers/loaded_book.dart';
import '../helpers/texts.dart';

/// A chapter with [lines] of the original and their translations.
ReaderSourceChapter chapter(
  int id,
  String title,
  List<Line> lines, {
  Set<int> joined = const {},
  Set<int> gaps = const {},
  Set<String> flagged = const {},
  List<String> images = const [],
}) => ReaderSourceChapter(
  id: id,
  title: '第$id話',
  number: id,
  translatedTitle: title,
  sourceHref: 'Text/ch1.xhtml',
  imageRefs: images,
  flagged: flagged,
  paragraphs: textOf(
    lines,
    chapterIndex: id - 1,
    joined: joined,
    gaps: gaps,
  ).paragraphs,
);

List<String> texts(ReaderChapter c) => [
  for (final b in c.blocks)
    if (b is ReaderTextBlock) b.text.plain,
];

void main() {
  test('shows each chapter under its title, with the numbers Review '
      'gives', () {
    final book = loadedBook([
      chapter(1, 'One', [('あ', 'A.')]),
      chapter(
        2,
        'Two',
        [('い', 'I.'), ('う', 'U.'), ('え', ''), ('お', 'O.\nO again.')],
        joined: {3},
      ),
    ]);
    expect(book.chapters.map((c) => c.title), ['One', 'Two']);
    expect(texts(book.chapters[0]), ['One', 'A.']);
    expect(texts(book.chapters[1]), ['Two', 'I.', 'U.', 'O.', 'O again.']);
    final refs = [
      for (final b in book.chapters[1].blocks)
        if (b is ReaderTextBlock && b.ref != null) b.ref!.alias,
    ];
    expect(refs, ['c2.1', 'c2.2', 'c2.4', 'c2.4']);
  });

  test('a picture whose name has a percent sign does not keep the chapter '
      'from opening', () {
    final book = loadedBook([
      chapter(
        1,
        'One',
        [('あ', 'A.'), ('{{IMG:0}}', '{{IMG:0}}')],
        images: ['../Images/100%.jpg'],
      ),
    ]);
    final picture = book.chapters.single.blocks
        .whereType<ReaderImageBlock>()
        .single;
    expect(picture.image.archivePath, 'Images/100%.jpg');
  });

  test('shows the original where a paragraph has no translation', () {
    final book = loadedBook([
      chapter(
        1,
        'One',
        [('あ', 'A.'), ('{野中|のなか}', null), ('う', null), ('え', 'E.')],
        joined: {3},
        gaps: {2},
      ),
    ]);
    final blocks = book.chapters.single.blocks;
    expect(texts(book.chapters.single), ['One', 'A.', '野中う', 'E.']);
    expect(blocks[2], isA<ReaderSceneGap>());
    expect(
      [
        for (final b in blocks)
          if (b is ReaderTextBlock && b.untranslated) b.ref!.alias,
      ],
      ['c1.2'],
    );
  });

  test('a picture alone does not make a chapter translated', () {
    final book = loadedBook([
      chapter(1, 'One', [('{{IMG:0}}', '{{IMG:0}}'), ('あ', null)]),
    ]);
    expect(book.nothingToRead, isTrue);
    expect(book.chapters.single.isMissing, isTrue);
  });

  test('chapters in a row with nothing translated share a page', () {
    final book = loadedBook([
      chapter(1, 'One', [('あ', null)]),
      chapter(2, 'Two', [('い', 'I.')]),
      chapter(3, 'Three', [('う', null)]),
      // A picture has nothing to translate, so nothing is missing.
      chapter(4, '', [('{{IMG:0}}', null)]),
      chapter(5, 'Five', [('え', null)]),
    ]);
    expect(book.chapters.map((c) => c.key), ['c1', 'c2', 'c3']);
    expect(
      [for (final c in book.chapters) c.missing.map((m) => m.title)],
      [
        ['One'],
        <String>[],
        ['Three', 'Five'],
      ],
    );
    // A place in a chapter that is missing now is its page.
    expect(book.indexOfKey('c5'), 2);
  });

  test('a page that is only a picture fills a page; one in the text does '
      'not', () {
    const images = ['../Images/p1.jpg', 'https://example.com/x.png'];
    final book = loadedBook([
      chapter(1, '', [('{{IMG:0}}', '{{IMG:0}}')], images: images),
      chapter(2, 'Two', [
        ('文{{IMG:1}}後', 'Text {{IMG:1}} after'),
      ], images: images),
    ]);
    expect(
      [
        for (final chapter in book.chapters)
          for (final b in chapter.blocks)
            if (b is ReaderImageBlock) (b.image.key, b.fullPage),
      ],
      [('Images/p1.jpg', true), ('https://example.com/x.png', false)],
    );
    expect(texts(book.chapters.last), ['Two', 'Text', 'after']);
  });

  test('marks flagged paragraphs, headings and scene breaks', () {
    final book = loadedBook([
      chapter(
        1,
        '',
        [('# 見出し', '# Heading'), ('一', 'One.'), ('◇◇◇', '◇◇◇')],
        flagged: {'c1.2'},
      ),
    ]);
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

  test('a bookmark on a line since joined to the one above is there', () {
    final book = loadedBook([
      chapter(
        1,
        'One',
        [('あ', 'A.'), ('い', 'B and C.'), ('う', null)],
        joined: {3},
      ),
      chapter(2, 'Two', [('え', null)]),
    ]);
    final placed = placeBookmarks(book, [
      PlacedBookmark(
        id: 1,
        chapterIndex: 0,
        position: 2,
        paragraph: 1,
        source: 'い',
        translation: '*B* and C.',
        createdAt: DateTime(2026),
      ),
      PlacedBookmark(
        id: 2,
        chapterIndex: 1,
        position: 0,
        createdAt: DateTime(2026),
      ),
    ]);
    expect(placed.first.excerpt, 'B and C.');
    expect(placed.first.paragraph, 2);
    expect(book.chapters.first.blockOf(2), 2);
    expect(placed.last.isMissing, isTrue);
    expect(placed.last.number, 2);
  });

  test('in a book that is downloading, each chapter not here yet has a page '
      'of its own; after that, one without lines is left out', () {
    ReaderListing listed(
      int id, {
      required bool here,
      bool downloading = true,
    }) => readerListing(
      (
        id: id,
        chapterIndex: id - 1,
        title: '第$id話',
        translatedTitle: '',
        suggestedTitle: null,
        sourceUrl: null,
        hasText: here,
        hasTranslation: here,
        hasPicture: false,
        hasDonePicture: false,
        heading: null,
        flags: 0,
        lacksLines: !here,
      ),
      original: false,
      downloading: downloading,
    );
    final book = buildReaderBook(
      title: 'Book',
      listings: [
        listed(1, here: true),
        listed(2, here: false),
        listed(3, here: false),
        listed(4, here: true),
      ],
    );
    expect([for (final c in book.chapters) c.key], ['c1', 'c2', 'c3', 'c4']);
    expect(
      [for (final c in book.chapters) c.isDownloading],
      [false, true, true, false],
    );

    final done = buildReaderBook(
      title: 'Book',
      listings: [
        listed(1, here: true, downloading: false),
        listed(2, here: false, downloading: false),
      ],
    );
    expect([for (final c in done.chapters) c.key], ['c1']);
  });
}
