import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/text/chapter_headings.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/input/domain/text/text_input_parser.dart';
import 'package:honyakuai/features/paragraphs/domain/source_lines.dart';

BookParseResult txt(String text, {String name = 'novel'}) =>
    TextInputParser.parseText(text, name: name);
BookParseResult md(String text) =>
    TextInputParser.parseText(text, name: 'novel', isMarkdown: true);

List<String> titles(BookParseResult book) => [
  for (final c in book.chapters) c.title,
];

/// A chapter's paragraphs as they are stored; `¶` is a break before one.
List<String> lines(BookParseResult book, [int chapter = 0]) => [
  for (final line in sourceLinesOf(book.chapters[chapter].htmlContent)) '$line',
];

void main() {
  group('encodings', () {
    Future<BookParseResult> read(String name) =>
        TextInputParser().parse('test/fixtures/text/$name.txt');

    for (final (name, title, line) in [
      ('shift_jis', '第一章　旅立ち', '彼女は「はい」と言った。①Ⅱ髙﨑～ｶﾅ'),
      ('utf16', '第一章　旅立ち', '彼女は「はい」と言った。①Ⅱ髙﨑～ｶﾅ'),
      ('euc_jp', '第一章　旅立ち', '彼女は「はい」と言った。ｶﾅ'),
      ('gbk', '第一章 开始', '他说：“你好。”她在等我——这是一个很长的故事……'),
      ('big5', '第一章 開始', '他說：「你好。」她在等我，這是一個很長的故事。'),
      ('euc_kr', '제1화 시작', '그는 “안녕”이라고 말했다. 똠방각하는 웃었다.'),
      (
        'cp1251',
        'Глава 1',
        'Она сказала: «Да». Наступило утро, и ёлка стояла у окна.',
      ),
      ('cp1252', 'Kapitel 1', 'Sie sagte „Ja“ – und für Käthe war das schön.'),
    ]) {
      test('reads a $name file', () async {
        final book = await read(name);
        expect(book.title, name);
        expect(book.chapters, hasLength(2));
        expect(book.chapters.first.title, title);
        expect(lines(book).first, line);
      });
    }
  });

  group('chapters of plain text', () {
    test('a sentence about a chapter is no heading', () {
      final book = txt('第一章\n　第三章で述べる。\n　第二話は長い\n第二章　森\n　森だ。\n');
      expect(titles(book), ['第一章', '第二章　森']);
      expect(lines(book), ['第三章で述べる。', '　第二話は長い']);
    });

    test('the contents at the start are left out, and a part goes before '
        'its first chapter', () {
      final book = txt(
        'Part One\nChapter 1: Dawn\nChapter 2: Dusk\nPart Two\n'
        'Chapter 3: Night\n\n\n'
        'Part One\n\nChapter 1: Dawn\n\nIt was morning.\n\n'
        'Chapter 2: Dusk\n\nIt was late.\n\n'
        'Part Two\n\nChapter 3: Night\n\nIt was dark.\n',
      );
      expect(titles(book), [
        'Part One Chapter 1: Dawn',
        'Chapter 2: Dusk',
        'Part Two Chapter 3: Night',
      ]);
      expect(lines(book, 2), ['It was dark.']);
    });

    test('the name of a chapter may be on the line below its number', () {
      final book = txt(
        'CHAPTER I.\nDown the Rabbit-Hole\n\nAlice was tired.\n\n'
        'CHAPTER II.\nThe Pool of Tears\n\n“Curiouser!” cried Alice.\n',
      );
      expect(titles(book), [
        'CHAPTER I. Down the Rabbit-Hole',
        'CHAPTER II. The Pool of Tears',
      ]);
    });

    test('chapters can be bare numbers that count up', () {
      expect(titles(txt('1\n\nOne day.\n\n2\n\nAnother.\n\n3\n\nEnd.\n')), [
        '1',
        '2',
        '3',
      ]);
      expect(titles(txt('I.\n\nEin Tag.\n\nII.\n\nEin anderer.\n')), [
        'I.',
        'II.',
      ]);
    });

    test('without headings the book is one chapter named after the file', () {
      final book = txt('朝が来た。\n夜になった。\n', name: '小さな本');
      expect(book.title, '小さな本');
      expect(titles(book), ['小さな本']);
      expect(lines(book), ['朝が来た。', '夜になった。']);
    });

    test('a long text without headings is cut into numbered chapters', () {
      final book = txt('${'朝が来た。' * 20}\n' * 700);
      expect(titles(book), ['1', '2', '3', '4']);
      expect(
        [
          for (var i = 0; i < 4; i++) lines(book, i).length,
        ].reduce((a, b) => a + b),
        700,
      );
    });

    test('a text this app exported comes back with its chapters', () {
      final book = txt(
        'The Small Book\n\nby Jane Doe\n\n=== One ===\n\nMorning came.\n\n'
        '=== Two ===\n\nNight fell.\n',
      );
      expect(book.title, 'The Small Book');
      expect(book.author, 'Jane Doe');
      expect(titles(book), ['One', 'Two']);
    });

    test('a file without text is refused', () {
      expect(() => txt(' \n\n'), throwsA(isA<UnreadableBookException>()));
    });
  });

  group('paragraphs of plain text', () {
    test('lines broken at a fixed width are put together', () {
      const wrapped =
          'It was the best of times, it was the worst of times, it was the\n'
          'age of wisdom, it was the age of foolishness, it was the epoch of\n'
          'belief, it was the epoch of incredulity, it was the season of\n'
          'Light.\n\n';
      final book = txt(wrapped * 5);
      expect(lines(book), hasLength(5));
      expect(lines(book).first, endsWith('the season of Light.'));
      expect(lines(book).first, contains('it was the age of wisdom'));
    });

    test('Japanese lines are put together without a space', () {
      const wrapped =
          '　どこで生れたかとんと見当がつかぬ。何でも薄暗いじ\n'
          'めじめした所で泣いていた事だけは記憶している。吾輩\n'
          'はここで始めて人間というものを見た。\n';
      final book = txt(wrapped * 5);
      expect(lines(book), hasLength(5));
      expect(lines(book).first, contains('薄暗いじめじめした'));
    });

    test('a line to a paragraph stays so', () {
      final book = txt('短い。\n「はい」\n${'長い文が続いていく。' * 12}\n終わり。\n' * 5);
      expect(lines(book), hasLength(20));
    });

    test('more blank lines than elsewhere are a break between scenes', () {
      expect(lines(txt('One.\n\nTwo.\n\n\nThree.\n')), [
        'One.',
        'Two.',
        '¶ Three.',
      ]);
      // A book without blank lines uses a single one.
      expect(lines(txt('${'朝。\n' * 12}\n夜。\n')).last, '¶ 夜。');
    });

    test('readings in 《 》 are kept as readings, other words are not', () {
      final book = txt('｜宿敵《ライバル》と漢字《かんじ》。《《強く》》\n《火球》を撃つ。\n');
      expect(lines(book), ['{宿敵|ライバル}と{漢字|かんじ}。*強く*', '<火球>を撃つ。']);
    });

    test('marks of HTML are only text', () {
      expect(lines(txt('a < b & <p>c</p>\n')), ['a < b & <p>c</p>']);
    });
  });

  test('chapter numbers may mix wide and narrow digits', () {
    expect(ChapterHeadings.numberOf('１2')?.number, 12);
    expect(ChapterHeadings.numberOf('1２')?.number, 12);
    expect(ChapterHeadings.numberOf('１２')?.number, 12);
  });

  test('an Aozora Bunko text is read without its notes', () {
    final book = txt(
      '小さな本\n山田太郎\n\n${'-' * 55}\n【テキスト中に現れる記号について】\n\n'
      '《》：ルビ\n（例）朝《あさ》\n${'-' * 55}\n\n'
      '［＃８字下げ］一［＃「一」は中見出し］\n\n　朝《あさ》が来た［＃「来た」に傍点］。\n'
      '［＃改ページ］\n［＃８字下げ］二［＃「二」は中見出し］\n\n'
      '　※［＃「てへん＋劣」、U+6318、10-1］。\n\n\n底本：「全集」\n入力：だれか\n',
    );
    expect(book.title, '小さな本');
    expect(book.author, '山田太郎');
    expect(titles(book), ['一', '二']);
    expect(lines(book), ['{朝|あさ}が*来た*。']);
    expect(lines(book, 1), ['挘。']);
  });

  group('Markdown', () {
    test('the one top heading is the title, those under it chapters', () {
      final book = md(
        '# The Small Book\n\n*Jane Doe*\n\n## One\n\n'
        'Morning *came*,\n\n### Later\n\nand **went**.\n\n* * *\n\n'
        'Night.\n\n## Two\n\n> Quoted _words_ in snake_case.\n',
      );
      expect(book.title, 'The Small Book');
      expect(book.author, 'Jane Doe');
      expect(titles(book), ['One', 'Two']);
      expect(lines(book), [
        'Morning *came*,',
        '### Later',
        'and **went**.',
        '¶ Night.',
      ]);
      expect(lines(book, 1), ['Quoted *words* in snake_case.']);
    });

    test('front matter names the book', () {
      final book = md(
        '---\ntitle: "小さな本"\nauthor: 山田\n---\n# 一\n\n朝。\n\n# 二\n\n夜。\n',
      );
      expect(book.title, '小さな本');
      expect(book.author, '山田');
      expect(titles(book), ['一', '二']);
    });

    test('ruby tags, pictures and escapes', () {
      final book = md(
        '<ruby>朝<rt>あさ</rt></ruby>が来た。\n\n![x](a.png)\n\n1\\. A &amp; B\n',
      );
      expect(lines(book), ['{朝|あさ}が来た。', '1. A & B']);
    });
  });
}
