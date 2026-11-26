import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/review/domain/batch_document.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

void main() {
  group('passagesForSelection', () {
    const pieces = [
      PageTextPiece(ParagraphRef(1, 4), 'the end of one paragraph.'),
      PageTextPiece(ParagraphRef(1, 5), 'Another one starts here and goes on.'),
      PageTextPiece(null, 'Chapter Two'),
    ];

    test('finds one paragraph and the words chosen', () {
      expect(passagesForSelection(pieces, 'starts here'), [
        const SelectedPassage(ParagraphRef(1, 5), 'starts here'),
      ]);
    });

    test('spans paragraphs however the selection joins them', () {
      for (final joined in [
        'one paragraph.\nAnother one',
        'one paragraph.Another one',
        'one paragraph.\n\nAnother  one',
      ]) {
        expect(passagesForSelection(pieces, joined), [
          const SelectedPassage(ParagraphRef(1, 4), 'one paragraph.'),
          const SelectedPassage(ParagraphRef(1, 5), 'Another one'),
        ]);
      }
    });

    test('ignores text without a paragraph, such as titles', () {
      expect(passagesForSelection(pieces, 'Chapter Two'), isEmpty);
      expect(passagesForSelection(pieces, '   '), isEmpty);
    });
  });

  group('passagesForRanges', () {
    test('keeps the paragraph a repeated word was selected in', () {
      const first = PageTextPiece(ParagraphRef(1, 1), 'He said yes.');
      const second = PageTextPiece(ParagraphRef(1, 2), 'Then he left.');
      // "he" in the second paragraph; matching by words would find the
      // first.
      expect(passagesForRanges([(second, 5, 7)]), [
        const SelectedPassage(ParagraphRef(1, 2), 'he'),
      ]);
      expect(passagesForRanges([(first, 8, 11), (second, 0, 4)]), [
        const SelectedPassage(ParagraphRef(1, 1), 'yes'),
        const SelectedPassage(ParagraphRef(1, 2), 'Then'),
      ]);
    });

    test('takes ranges either way round and skips empty ones', () {
      const piece = PageTextPiece(ParagraphRef(2, 4), 'A quiet night.');
      expect(passagesForRanges([(piece, 7, 2)]), [
        const SelectedPassage(ParagraphRef(2, 4), 'quiet'),
      ]);
      expect(passagesForRanges([(piece, 1, 2)]), isEmpty);
      expect(
        passagesForRanges([(const PageTextPiece(null, 'Title'), 0, 5)]),
        isEmpty,
      );
    });
  });

  group('stored flags', () {
    late AppDatabase db;
    late ReviewRepository repo;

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
          originalText: '<p>一。</p><p>二。</p>',
          translatedText: '',
        ),
      );
      await db.batchesDao.saveReviewedTranslation(
        id,
        translatedText: '<p>One.</p><p>Two.</p>',
        sourceMarkdown: BatchDocument.encodePages(['一。\n二。']),
        translatedMarkdown: BatchDocument.encodePages(['One.\nTwo.']),
        reviewStatus: ReviewStatus.clean,
        issues: '[]',
        isTranslated: true,
        chapterTitles: '[]',
      );
    });

    tearDown(() => db.close());

    test('flagging stores a note issue the review screen lists', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(1, 2), 'Two.'),
      ], note: 'name is wrong');
      final batch = await repo.batch('book', 1);
      final flags = readingFlags([batch]);
      expect(flags, hasLength(1));
      expect(flags.single.alias, 'b1.2');
      expect(flags.single.note, 'name is wrong');
      expect(flags.single.issue.quote, 'Two.');
      expect(batch.status, ReviewStatus.needsReview);
      expect(
        recheckRequest(flags),
        contains('b1.2: "Two." (my note: name is wrong)'),
      );

      await clearFlags(repo, 'book', [const ParagraphRef(1, 2)]);
      expect(readingFlags([await repo.batch('book', 1)]), isEmpty);
    });

    test('flagging a flagged passage edits its flag', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(1, 2), 'Two.'),
      ], note: 'name is wrong');
      expect(
        await flagNoteOf(repo, 'book', const ParagraphRef(1, 2)),
        'name is wrong',
      );
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(1, 2), 'Two.'),
      ], note: 'tense is off');
      var flags = readingFlags([await repo.batch('book', 1)]);
      expect(flags, hasLength(1));
      expect(flags.single.note, 'tense is off');

      await editFlagNote(repo, 'book', flags.single, '');
      flags = readingFlags([await repo.batch('book', 1)]);
      expect(flags, hasLength(1));
      expect(flags.single.note, isEmpty);
      expect(flags.single.issue.quote, 'Two.');
    });

    test('editing a flagged paragraph answers its flag only', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(1, 1), 'One.'),
        SelectedPassage(ParagraphRef(1, 2), 'Two.'),
      ]);
      await repo.replaceParagraphs(
        bookId: 'book',
        batchIndex: 1,
        from: 2,
        to: 2,
        lines: ['Second.'],
        glossary: const [],
      );
      final left = readingFlags([await repo.batch('book', 1)]);
      expect(left.map((f) => f.alias), ['b1.1']);
    });

    test('editing a paragraph closes the review notes on it', () async {
      TranslationIssue review(String alias, String suggestion) =>
          TranslationIssue(
            code: 'review',
            severity: IssueSeverity.warning,
            origin: IssueOrigin.review,
            message: 'Reads oddly',
            alias: alias,
            suggestion: suggestion,
          );
      await repo.addIssue('book', 1, review('b1.1', 'First.'));
      await repo.addIssue('book', 1, review('b1.2', 'Second.'));
      await repo.replaceParagraphs(
        bookId: 'book',
        batchIndex: 1,
        from: 2,
        to: 2,
        lines: ['Second.'],
        glossary: const [],
      );
      var issues = (await repo.batch('book', 1)).issues;
      expect(issues.map((i) => i.alias), ['b1.1']);

      // A different wording than suggested is a fix too.
      await repo.replaceParagraphs(
        bookId: 'book',
        batchIndex: 1,
        from: 1,
        to: 1,
        lines: ['Uno.'],
        glossary: const [],
      );
      issues = (await repo.batch('book', 1)).issues;
      expect(issues, isEmpty);
    });
  });
}
