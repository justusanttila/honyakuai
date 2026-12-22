import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';

import 'review_view_test.dart' show seededDatabase;

void main() {
  test('a run locks only the chapters it still has to translate', () {
    final run = ActiveRun(
      bookId: 'book',
      epubPath: '/b/book.epub',
      pendingChapters: {1},
    );
    expect(run.locks('book', 1), isTrue);
    expect(run.locks('book', 0), isFalse);
    expect(run.locks('other', 1), isFalse);
    // Before the run knows its chapters, the whole book waits.
    final starting = ActiveRun(bookId: 'book', epubPath: '/b/book.epub');
    expect(starting.locks('book', 0), isTrue);
  });

  test('a chapter the run still has is not edited; a finished one is', () async {
    final db = await seededDatabase();
    addTearDown(db.close);
    var run = ActiveRun(
      bookId: 'book',
      epubPath: '/b/book.epub',
      pendingChapters: {1},
    );
    final repo = ReviewRepository(
      database: db,
      isChapterBusy: (bookId, chapterIndex) => run.locks(bookId, chapterIndex),
    );

    await expectLater(
      repo.replaceParagraphs(
        bookId: 'book',
        chapterIndex: 1,
        from: 1,
        to: 1,
        lines: ['Three!'],
        glossary: const [],
      ),
      throwsA(isA<ChapterBusyException>()),
    );
    await expectLater(
      repo.dismissIssues('book', 1, (_) => true),
      throwsA(isA<ChapterBusyException>()),
    );

    final edit = await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 0,
      from: 1,
      to: 1,
      lines: ['One!'],
      glossary: const [],
    );
    expect(edit.chapterIndex, 0);

    // Once the run is past it, chapter 2 is free again.
    run = run.copyWith(pendingChapters: {});
    await repo.replaceParagraphs(
      bookId: 'book',
      chapterIndex: 1,
      from: 1,
      to: 1,
      lines: ['Three!'],
      glossary: const [],
    );
    expect(
      (await repo.chapter('book', 1)).document.paragraphs.first.translation,
      'Three!',
    );
  });
}
