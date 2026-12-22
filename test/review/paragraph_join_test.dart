import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/paragraph_join.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

import '../helpers/texts.dart';

const _broken = '姫宮梢ちゃんは、あまり友達のいないタイプだと聞いていたけれど、隣の皆女の';
const _rest = '子とは友人みたいだ。';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  final glossary = <GlossaryEntry>[];

  // The broken sentence is two paragraphs, c1.2 and c1.3.
  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db.seedBook('book');
    await db.seedChapter(
      'book',
      0,
      [
        ('僕は眺めていた。', 'I watched.'),
        (_broken, "She was friends with the Minazuki Girls'"),
        (_rest, 'girl beside her.'),
        ('「またね！」', '"See you!"'),
      ],
      issues: const [
        TranslationIssue(
          code: readerFlagCode,
          severity: IssueSeverity.warning,
          origin: IssueOrigin.note,
          alias: 'c1.4',
          message: 'Odd',
        ),
      ],
    );
    await db.seedChapter('book', 1, [('次の章。', 'Next chapter.')]);
  });
  tearDown(() => db.close());

  Future<OpenChapter> chapter() => repo.chapter('book', 0);

  Future<String> join({int number = 2}) => repo.joinParagraphs(
    bookId: 'book',
    chapterIndex: 0,
    number: number,
    glossary: glossary,
  );

  Future<({List<String> aliases, bool guessed})> split() => repo.splitParagraph(
    bookId: 'book',
    chapterIndex: 0,
    number: 2,
    glossary: glossary,
  );

  test('joining makes one paragraph of both languages, and the others keep '
      'their numbers and notes', () async {
    expect(await join(), 'c1.2');
    final now = await chapter();
    final paragraphs = now.document.paragraphs;
    expect(paragraphs.map((p) => p.alias), ['c1.1', 'c1.2', 'c1.4']);
    expect(paragraphs[1].source, '$_broken$_rest');
    expect(
      paragraphs[1].translation,
      "She was friends with the Minazuki Girls' girl beside her.",
    );
    expect({for (final i in now.issues) i.alias: i.message}, {'c1.4': 'Odd'});
    // The line that was joined names the paragraph it is part of.
    expect(now.document.paragraph(3)?.alias, 'c1.2');
  });

  test('a chapter\'s last paragraph has nothing to be joined with', () async {
    await expectLater(join(number: 4), throwsArgumentError);
  });

  group('splitting', () {
    test('a join taken back leaves the chapter as it was', () async {
      final before = await db.translationsOf('book', 0);
      await join();
      final result = await split();
      expect(result.aliases, ['c1.2', 'c1.3']);
      expect(result.guessed, isFalse);
      expect(await db.translationsOf('book', 0), before);
      final now = await chapter();
      expect({for (final i in now.issues) i.alias: i.message}, {'c1.4': 'Odd'});
    });

    test('a join edited since splits its English by the original', () async {
      await join();
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        to: 2,
        lines: ['I heard she had few friends, but here she was. She had one.'],
        glossary: glossary,
      );
      final result = await split();
      expect(result.guessed, isTrue);
      final paragraphs = (await chapter()).document.paragraphs;
      expect(paragraphs, hasLength(4));
      expect(paragraphs[1].source, _broken);
      expect(
        paragraphs[1].translation,
        'I heard she had few friends, but here she was.',
      );
      expect(paragraphs[2].source, _rest);
      expect(paragraphs[2].translation, 'She had one.');
      expect(paragraphs.every((p) => !p.isJoined), isTrue);
    });

    test('three lines joined come apart into three', () async {
      await join();
      await join();
      expect((await chapter()).document.paragraphs, hasLength(2));
      expect((await split()).aliases, contains('c1.2'));
      if ((await chapter()).document.paragraphs.length < 4) await split();
      expect((await chapter()).document.paragraphs.map((p) => p.source), [
        '僕は眺めていた。',
        _broken,
        _rest,
        '「またね！」',
      ]);
      expect(await db.translationsOf('book', 0), [
        'I watched.',
        "She was friends with the Minazuki Girls'",
        'girl beside her.',
        '"See you!"',
      ]);
    });

    test('a paragraph that is one line is not split', () async {
      await expectLater(split(), throwsArgumentError);
    });

    test('the translation is cut at the end of a sentence near the place', () {
      expect(
        divideTranslation('He left. "Wait!" she cried after him.', [
          '彼は去った。',
          '「待って！」と彼女は叫んだ。',
        ]),
        ['He left.', '"Wait!" she cried after him.'],
      );
      expect(divideTranslation('彼は去った。彼女は残った。', ['He left.', 'She stayed.']), [
        '彼は去った。',
        '彼女は残った。',
      ]);
      expect(divideTranslation('No', ['い', 'や']), ['N', 'o']);
      expect(() => divideTranslation('X', ['い', 'や']), throwsArgumentError);
    });
  });
}
