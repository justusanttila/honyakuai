import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/domain/reader_flags.dart';
import 'package:honyakuai/features/review/domain/passage_retranslator.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';

import '../helpers/texts.dart';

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
      await db.seedBook('book', title: 'Book');
      await db.seedChapter('book', 0, [('一。', 'One.'), ('二。', 'Two.')]);
    });

    tearDown(() => db.close());

    test('flagging stores a note issue the review screen lists', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(0, 2), 'Two.'),
      ], note: 'name is wrong');
      final chapter = await repo.chapter('book', 0);
      final flags = readingFlags([chapter]);
      expect(flags, hasLength(1));
      expect(flags.single.alias, 'c1.2');
      expect(flags.single.note, 'name is wrong');
      expect(flags.single.issue.quote, 'Two.');
      expect(chapter.issues, hasLength(1));
      expect(
        fixFlaggedRequest(issuesToFix([chapter])),
        contains(
          '- c1.2: The reader flagged it ("Two."): '
          'Flagged while reading: name is wrong',
        ),
      );

      await clearFlags(repo, 'book', [const ParagraphRef(0, 2)]);
      expect(readingFlags([await repo.chapter('book', 0)]), isEmpty);
    });

    test('flagging a flagged passage edits its flag', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(0, 2), 'Two.'),
      ], note: 'name is wrong');
      expect(
        await flagNoteOf(repo, 'book', const ParagraphRef(0, 2)),
        'name is wrong',
      );
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(0, 2), 'Two.'),
      ], note: 'tense is off');
      var flags = readingFlags([await repo.chapter('book', 0)]);
      expect(flags, hasLength(1));
      expect(flags.single.note, 'tense is off');

      await editFlagNote(repo, 'book', flags.single, '');
      flags = readingFlags([await repo.chapter('book', 0)]);
      expect(flags, hasLength(1));
      expect(flags.single.note, isEmpty);
      expect(flags.single.issue.quote, 'Two.');
    });

    test('editing a flagged paragraph answers its flag only', () async {
      await flagPassages(repo, 'book', const [
        SelectedPassage(ParagraphRef(0, 1), 'One.'),
        SelectedPassage(ParagraphRef(0, 2), 'Two.'),
      ]);
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        to: 2,
        lines: ['Second.'],
        glossary: const [],
      );
      final left = readingFlags([await repo.chapter('book', 0)]);
      expect(left.map((f) => f.alias), ['c1.1']);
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
      await repo.addIssue('book', 0, review('c1.1', 'First.'));
      await repo.addIssue('book', 0, review('c1.2', 'Second.'));
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 2,
        to: 2,
        lines: ['Second.'],
        glossary: const [],
      );
      var issues = (await repo.chapter('book', 0)).issues;
      expect(issues.map((i) => i.alias), ['c1.1']);

      // A different wording than suggested is a fix too.
      await repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 0,
        from: 1,
        to: 1,
        lines: ['Uno.'],
        glossary: const [],
      );
      issues = (await repo.chapter('book', 0)).issues;
      expect(issues, isEmpty);
    });
  });
}
