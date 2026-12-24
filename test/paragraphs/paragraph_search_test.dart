import 'package:conversation_ui/conversation_ui.dart' show SearchPattern;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/data/paragraph_search.dart';
import 'package:honyakuai/features/reader/data/reader_search_source.dart';
import 'package:honyakuai/features/reader/domain/original_text.dart';
import 'package:honyakuai/features/reader/domain/reader_book_builder.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';

import '../helpers/texts.dart';

/// Searches let the database pick the paragraphs, so what they find is
/// checked against looking at every one of them.
void main() {
  late AppDatabase db;
  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db.seedBook('book');
    await db.seedChapter(
      'book',
      0,
      [
        ('{野中|のなか}が来た。', 'Nonaka came to the *har*bour, 100% sure_ly.'),
        ('彼は{剣|けん}を', 'He took “the sword” — and\nleft.'),
        ('取った。{中|なか}へ。', null),
        (
          'Élan の町。',
          'The town of ÉLAN, [see here](https://a.example/harbour).',
        ),
        ('海が', null),
        ('荒れていた。harbour', null),
        ('{{IMG:0}}', '{{IMG:0}}'),
        ('の中に。', '==The== Harbour^x^ is a_b.'),
      ],
      joined: {3, 6},
    );
    await db.seedChapter('book', 1, [
      ('港。', 'The harbour again, and the harbour.'),
      ('{剣|けん}。', null),
    ]);
  });
  tearDown(() => db.close());

  const words = [
    'harbour', 'HARBOUR', 'nonaka', '野中', 'のなか', 'の中', '剣を取った', //
    'を取', '取った。中へ', '海が荒れ', 'élan', 'ÉLAN', '100%', 'sure_ly', 'a_b',
    '"the sword"', 'sword” -', 'and left', 'the harbour', 'example', 'see here',
    'けん', '剣', 'IMG', 'x', '。', 'nowhere', '{', '==', '*',
  ];

  test('finds the paragraphs that hold the words', () async {
    for (final word in words) {
      final query = word.toLowerCase();
      final found = await db.findParagraphs('book', word);
      expect(
        [
          for (final f in found)
            ('c${f.chapterIndex + 1}.${f.number}', f.inTranslation),
        ],
        [
          for (final c in await db.chapterTexts('book'))
            for (final p in c.paragraphs)
              if ((p.translation ?? '').toLowerCase().contains(query))
                (p.alias, true)
              else if (p.source.toLowerCase().contains(query))
                (p.alias, false),
        ],
        reason: word,
      );
    }
    expect(
      await db.findParagraphs('book', 'harbour', chapterIndex: 1),
      hasLength(1),
    );
    expect(await db.findParagraphs('book', '港', inSource: false), isEmpty);
  });

  test('Find in the book counts what the pages show', () async {
    final source = ReaderSearchSource(db);
    for (final original in [false, true]) {
      final chapters = [
        for (final c in await db.chapterTexts('book'))
          buildReaderChapter(
            ReaderSourceChapter(
              id: c.chapterId,
              title: '',
              translatedTitle: '',
              sourceHref: 'a.xhtml',
              paragraphs: (original ? originalText(c) : c).paragraphs,
            ),
          ),
      ];
      for (final word in words) {
        final pattern = SearchPattern.of(word)!;
        expect(await source.count(chapters, word, original: original), [
          for (final chapter in chapters)
            [
              for (final block in chapter.blocks)
                if (block is ReaderTextBlock)
                  pattern.allMatches(block.text.plain).length,
            ].fold(0, (a, b) => a + b),
        ], reason: '$word, original: $original');
      }
    }
  });

  test('a search leaves the text it has no use for in the database', () async {
    final like = ReaderSearchSource.likeOf('harbour');
    final ids = [for (final c in await db.chapterTexts('book')) c.chapterId];
    final read = await db.shownParagraphs(ids, like: like, original: false);
    expect(read[ids.last]!.map((p) => p.number), [1]);
  });
}
