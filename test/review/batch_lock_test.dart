import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/review/domain/review_repository.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';

import 'review_view_test.dart' show seededDatabase;

void main() {
  test('a run locks only the batches it still has to translate', () {
    const run = ActiveRun(
      bookId: 'book',
      epubPath: '/b/book.epub',
      pendingBatches: {2},
    );
    expect(run.locks('book', 2), isTrue);
    expect(run.locks('book', 1), isFalse);
    expect(run.locks('other', 2), isFalse);
    // Before the run knows its batches, the whole book waits.
    const starting = ActiveRun(bookId: 'book', epubPath: '/b/book.epub');
    expect(starting.locks('book', 1), isTrue);
  });

  test('a batch the run still has is not edited; a finished one is', () async {
    final db = await seededDatabase();
    addTearDown(db.close);
    var run = const ActiveRun(
      bookId: 'book',
      epubPath: '/b/book.epub',
      pendingBatches: {2},
    );
    final repo = ReviewRepository(
      database: db,
      isBatchBusy: (bookId, batchIndex) => run.locks(bookId, batchIndex),
    );

    await expectLater(
      repo.replaceParagraphs(
        bookId: 'book',
        batchIndex: 2,
        from: 1,
        to: 1,
        lines: ['Three!'],
        glossary: const [],
      ),
      throwsA(isA<BatchBusyException>()),
    );
    await expectLater(
      repo.dismissIssues('book', 2, (_) => true),
      throwsA(isA<BatchBusyException>()),
    );

    final edit = await repo.replaceParagraphs(
      bookId: 'book',
      batchIndex: 1,
      from: 1,
      to: 1,
      lines: ['One!'],
      glossary: const [],
    );
    expect(edit.batchIndex, 1);

    // Once the run is past it, batch 2 is free again.
    run = run.copyWith(pendingBatches: {});
    await repo.replaceParagraphs(
      bookId: 'book',
      batchIndex: 2,
      from: 1,
      to: 1,
      lines: ['Three!'],
      glossary: const [],
    );
    expect(
      (await repo.batch('book', 2)).document.paragraphs.first.translation,
      'Three!',
    );
  });
}
