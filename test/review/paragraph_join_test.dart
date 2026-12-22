import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/glossary/data/models/glossary.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/paragraph_join.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/domain/services/constants.dart';
import 'package:honyakuai/features/translation/domain/services/paragraph_joins.dart';
import 'package:honyakuai/features/translation/domain/services/translation_engine.dart';

const _broken = '姫宮梢ちゃんは、あまり友達のいないタイプだと聞いていたけれど、隣の皆女の';
const _rest = '子とは友人みたいだ。';

void main() {
  late AppDatabase db;
  late ReviewRepository repo;
  final glossary = <GlossaryEntry>[];

  // Translated before lines were joined: the broken sentence is two
  // paragraphs, b1.2 and b1.3. The second page is another chapter.
  final page1 =
      '<p><span id="L1">僕は眺めていた。</span><br>'
      '<span id="L2">$_broken</span><br>'
      '<span id="L3">$_rest</span></p><p><span id="L4">「またね！」</span></p>';
  const page2 = '<p>次の章。</p>';

  setUp(() async {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = ReviewRepository(database: db);
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'book',
            title: 'Book',
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
          ),
        );
    final id = await db.batchesDao.insertBatch(
      BatchesCompanion.insert(
        bookId: 'book',
        batchIndex: 1,
        batchType: 'content',
        originalText: '$page1$batchPageSeparator$page2',
        translatedText: '',
      ),
    );
    await db.batchesDao.saveReviewedTranslation(
      id,
      translatedText: '',
      sourceMarkdown: BatchDocument.encodePages([
        '僕は眺めていた。\n$_broken\n$_rest\n「またね！」',
        '次の章。',
      ]),
      translatedMarkdown: BatchDocument.encodePages([
        'I watched.\nShe was friends with the Minazuki Girls\'\ngirl beside her.\n"See you!"',
        'Next chapter.',
      ]),
      reviewStatus: ReviewStatus.clean,
      issues: TranslationIssue.encodeList(const [
        TranslationIssue(
          code: readerFlagCode,
          severity: IssueSeverity.warning,
          origin: IssueOrigin.note,
          alias: 'b1.4',
          message: 'Odd',
        ),
        TranslationIssue(
          code: readerFlagCode,
          severity: IssueSeverity.warning,
          origin: IssueOrigin.note,
          alias: 'b1.5',
          message: 'Next chapter note',
        ),
      ]),
      isTranslated: true,
    );
  });
  tearDown(() => db.close());

  test(
    'joining makes one paragraph of both languages and keeps notes in place',
    () async {
      final alias = await repo.joinParagraphs(
        bookId: 'book',
        batchIndex: 1,
        number: 2,
        glossary: glossary,
      );
      expect(alias, 'b1.2');
      final batch = await repo.batch('book', 1);
      final paragraphs = batch.document.paragraphs;
      expect(paragraphs.map((p) => p.source), [
        '僕は眺めていた。',
        '$_broken$_rest',
        '「またね！」',
        '次の章。',
      ]);
      expect(
        paragraphs[1].translation,
        "She was friends with the Minazuki Girls' girl beside her.",
      );
      expect(
        {for (final i in batch.issues) i.alias: i.message},
        {'b1.3': 'Odd', 'b1.4': 'Next chapter note'},
      );
      expect(batch.row.translatedText, contains("Minazuki Girls' girl beside"));
      expect(batch.revision, greaterThan(1));

      // Translating the batch again keeps the two lines joined.
      final pages = PreparedBatch.splitBatchPages(batch.row.originalText);
      expect(ParagraphJoins.read(pages.first), {1});
      expect(
        BatchDocument.contentLines(
          PreparedBatch.fromBatchText(batch.row.originalText).sourcePages.first,
        ),
        ['僕は眺めていた。', '$_broken$_rest', '「またね！」'],
      );
    },
  );

  test(
    'a chapter\'s last paragraph is not joined with the next chapter',
    () async {
      expect(
        () => repo.joinParagraphs(
          bookId: 'book',
          batchIndex: 1,
          number: 4,
          glossary: glossary,
        ),
        throwsArgumentError,
      );
    },
  );

  group('splitting', () {
    Future<void> join({int number = 2}) => repo.joinParagraphs(
      bookId: 'book',
      batchIndex: 1,
      number: number,
      glossary: glossary,
    );

    Future<List<String>> split({JoinedHalves? halves}) => repo.splitParagraph(
      bookId: 'book',
      batchIndex: 1,
      number: 2,
      glossary: glossary,
      halves: halves,
    );

    test('a join taken back leaves the batch as it was', () async {
      final before = await repo.batch('book', 1);
      final was = before.document.paragraphs;
      await join();
      expect(await split(halves: JoinedHalves.of(was[1], was[2])), [
        'b1.2',
        'b1.3',
      ]);
      final after = await repo.batch('book', 1);
      expect(after.document.sourcePages, before.document.sourcePages);
      expect(after.document.translatedPages, before.document.translatedPages);
      expect(after.row.originalText, before.row.originalText);
      expect(
        {for (final i in after.issues) i.alias: i.message},
        {'b1.4': 'Odd', 'b1.5': 'Next chapter note'},
      );
    });

    test('a join made long ago splits its English by the original', () async {
      await join();
      final joined = await repo.batch('book', 1);
      expect(
        joinedParagraphs(
          originalText: joined.row.originalText,
          document: joined.document,
        ),
        {2},
      );
      await split();
      final batch = await repo.batch('book', 1);
      final paragraphs = batch.document.paragraphs;
      expect(paragraphs, hasLength(5));
      expect(paragraphs[1].source, _broken);
      expect(paragraphs[2].source, _rest);
      expect(
        '${paragraphs[1].translation} ${paragraphs[2].translation}',
        "She was friends with the Minazuki Girls' girl beside her.",
      );
      expect(
        joinedParagraphs(
          originalText: batch.row.originalText,
          document: batch.document,
        ),
        isEmpty,
      );
    });

    test('three lines joined come apart into three', () async {
      await join();
      await join();
      final page = (await repo.batch('book', 1)).document.paragraphs;
      expect(page, hasLength(3));
      expect(await split(), ['b1.2', 'b1.3', 'b1.4']);
      final batch = await repo.batch('book', 1);
      expect(batch.document.paragraphs.map((p) => p.source), [
        '僕は眺めていた。',
        _broken,
        _rest,
        '「またね！」',
        '次の章。',
      ]);
      expect(batch.row.originalText, '$page1$batchPageSeparator$page2');
    });

    test('a paragraph that is one line is not split', () {
      expect(split, throwsArgumentError);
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
