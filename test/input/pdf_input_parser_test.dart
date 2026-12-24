import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/input/domain/pdf/pdf_input_parser.dart';
import 'package:honyakuai/features/input/domain/pdf/pdf_text.dart';
import 'package:honyakuai/features/paragraphs/domain/source_lines.dart';
import 'package:image/image.dart' as img;

List<String> titles(BookParseResult book) => [
  for (final c in book.chapters) c.title,
];

List<String> lines(BookParseResult book, [int chapter = 0]) => [
  for (final line in sourceLinesOf(book.chapters[chapter].htmlContent)) '$line',
];

/// A page of a typewriter's letters, each [text] printed from the left edge
/// (or [left]) at a height of its own.
PdfPageText page(
  List<({String text, double top, double size, double left})> rows,
) => PdfPageText(
  width: 400,
  height: 600,
  chars: [
    for (final row in rows)
      for (final (i, code) in row.text.runes.indexed)
        PdfChar(
          code,
          left: row.left + i * row.size * 0.5,
          right: row.left + (i + 1) * row.size * 0.5,
          top: row.top,
          bottom: row.top + row.size,
        ),
  ],
);

({String text, double top, double size, double left}) row(
  String text,
  double top, {
  double size = 10,
  double left = 40,
}) => (text: text, top: top, size: size, left: left);

void main() {
  Future<BookParseResult> read(String name) =>
      PdfInputParser().parse('test/fixtures/pdf/$name.pdf');

  Matcher refuses(String reason) => throwsA(
    isA<UnreadableBookException>().having(
      (e) => e.toString(),
      'reason',
      contains(reason),
    ),
  );

  group('files', () {
    test('reads a novel set in columns, with its readings', () async {
      final book = await read('vertical');
      expect(book.title, '小さな本');
      expect(titles(book), ['第一章 朝', '第二章 朝', '第三章 朝']);
      // Whole, though the chapter goes on over pages with a title above and
      // a number below the columns.
      expect(lines(book, 1), [
        '{彼女|かのじょ}は窓を開けて、まだ暗い庭の向こうに見える山を長いあいだ眺めていた。'
            '鳥の声が聞こえて、朝が来たのだと分かった。',
        '「おはよう」',
        '「{宿敵|ライバル}が来たよ」',
        '空は少しずつ明るくなり、村の家々の屋根が光りはじめた。だれかが井戸で水をくむ音がする。'
            '今日は長い一日になりそうだと思いながら、彼女は静かに窓を閉めて、階段を下りていった。',
        '台所には、もう火が入っていた。母は振り向かずに、早く食べなさいとだけ言った。'
            '外では犬が吠えて、郵便屋の自転車が坂を上ってくる。',
      ]);
    });

    test('reads a justified novel with italics and broken words', () async {
      final book = await read('horizontal');
      expect(book.title, 'The Small Town');
      expect(titles(book), ['Chapter 1', 'Chapter 2', 'Chapter 3']);
      expect(lines(book, 2), [
        'It was a bright cold day in the small town, and the old clock on the '
            'tower had already struck *twelve* before anyone thought of '
            'opening the shutters.',
        '“You are late,” said the well-known baker.',
        'Nobody answered him. The road was empty from one end to the other, '
            'and only a cat sat in the middle of it, washing its paws with '
            'great care and looking at the closed doors as if it were waiting '
            'for something remarkable to happen at last.',
        'Then a well-known voice called out from the bridge, and everybody '
            'ran to the windows at once to see what had become of the poor '
            'old cat.',
      ]);
    });

    test('says why a scanned book is not read', () {
      expect(read('scanned'), refuses('pictures of its pages'));
    });

    test('says that a file is locked', () {
      expect(read('locked'), refuses('locked with a password'));
    });

    test('keeps the pictures between the paragraphs, and the cover', () async {
      final book = await read('pictures');
      // The ornament on every page and the paper behind a page of text are
      // no pictures of the book.
      expect(
        [for (final p in book.pictures) p.path],
        ['pictures/cover.jpg', 'pictures/p0002-1.png', 'pictures/p0003-1.png'],
      );
      expect(book.cover, 'pictures/cover.jpg');
      for (final picture in book.pictures) {
        expect(BookImageStore.pictureTypeOf(picture.bytes), picture.mediaType);
      }

      expect(titles(book), ['Chapter 1', 'Chapter 2']);
      final first = book.chapters.first;
      expect(first.imageRefs, ['pictures/p0002-1.png', 'pictures/p0003-1.png']);
      final text = lines(book);
      expect(text.last, '{{IMG:1}}');
      final at = text.indexOf('{{IMG:0}}');
      expect(
        text.take(at).any((l) => l.startsWith('Before the picture')),
        isTrue,
      );
      expect(text[at + 1], startsWith('After the picture'));
      expect(book.chapters.last.imageRefs, isEmpty);
    });

    test('draws a picture of several strips whole', () async {
      final picture = (await read('pictures')).pictures.last;
      final image = img.decodePng(picture.bytes)!;
      expect((image.width, image.height), (250, 360));
      // Its ground is dark red from edge to edge, with no white between.
      for (var y = 0; y < image.height; y++) {
        expect(img.getBlue(image.getPixel(1, y)), lessThan(200));
      }
    });

    test('two files at once are read one after the other', () async {
      final books = await Future.wait([read('vertical'), read('horizontal')]);
      expect([for (final b in books) b.chapters.length], [3, 3]);
    });
  });

  group('layout', () {
    BookParseResult parse(List<PdfPageText> pages, {List<PdfBookmark>? toc}) =>
        PdfInputParser.parsePdf(
          PdfText(pages: pages, outline: toc ?? const []),
          name: 'novel',
        );

    test('refuses text whose letters are not known', () {
      expect(
        () => parse([
          page([
            for (var i = 0; i < 20; i++)
              row('\uE012\uE013\uE014 abc \uE015', 40 + i * 14),
          ]),
        ]),
        refuses('garbled'),
      );
    });

    test('takes chapters from the bookmarks', () {
      final book = parse(
        [
          for (final name in ['Dawn', 'Dusk'])
            page([
              row(name, 40),
              for (var i = 0; i < 10; i++)
                row('The words of this chapter go on and on here', 70 + i * 14),
            ]),
        ],
        toc: const [
          PdfBookmark('Dawn', page: 0, level: 1),
          PdfBookmark('Dusk', page: 1, level: 1),
        ],
      );
      expect(titles(book), ['Dawn', 'Dusk']);
      expect(lines(book), hasLength(1));
    });

    test('leaves out page numbers and the running title beside them, and '
        'keeps a page\'s first and last lines', () {
      const words = [
        ['river', 'stone'],
        ['forest', 'window'],
        ['garden', 'candle'],
        ['harbour', 'letter'],
      ];
      final book = parse([
        for (final (i, w) in words.indexed)
          page([
            row('${w[0]} was the first word on this page of ours', 40),
            for (var l = 1; l < 9; l++)
              row('and here the same line comes again as before', 40 + l * 14),
            row('while the last line of the page has ${w[1]} here', 166),
            row('My Novel', 400, size: 8),
            row('${i + 12}', 400, size: 8, left: 300),
          ]),
      ]);
      final text = lines(book).join(' ');
      expect(text, isNot(contains('My Novel')));
      expect(text, isNot(contains(RegExp(r'\d'))));
      for (final word in words.expand((w) => w)) {
        expect(text, contains(word));
      }
    });
  });
}
