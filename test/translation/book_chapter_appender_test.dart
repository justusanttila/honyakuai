import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/services/book_chapter_appender.dart';

TranslatableChapter chapter(int i, {String? title}) => TranslatableChapter(
  id: 'chapter_$i',
  title: title ?? '第$i話',
  htmlContent: '<p id="L1">本文$i。</p>',
  htmlPrefix: '',
  htmlSuffix: '',
  imageRefs: const [],
  originalFilename: 'chapter_$i.xhtml',
  pageType: 'chapter',
  sourceHref: 'chapter_$i.xhtml',
);

BookParseResult book(int chapters, {String? Function(int)? title}) =>
    BookParseResult(
      title: 'テスト小説',
      author: '山田太郎',
      chapters: [
        for (var i = 0; i < chapters; i++) chapter(i, title: title?.call(i)),
      ],
    );

void main() {
  late AppDatabase db;
  late TranslationRepository repo;
  const bookId = 'book';

  setUp(() {
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    repo = TranslationRepository(db: db);
  });
  tearDown(() => db.close());

  /// Stores [parsed] the way opening a book does.
  Future<void> load(BookParseResult parsed) async {
    final ids = await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: parsed.chapters,
      bookMetadata: {'title': parsed.title, 'author': parsed.author},
    );
    final batches = await EpubBatchBuilder().buildTranslationBatches(
      allPages: parsed.chapters,
      bookTitle: parsed.title,
      bookAuthor: parsed.author,
      oneChapterPerContentBatch: true,
    );
    await repo.saveBatchesBulk(
      bookId: bookId,
      batches: batches,
      chapterIdMap: ids,
    );
  }

  test('a book not opened yet is left alone', () async {
    expect(
      await appendNewChapters(
        repository: repo,
        bookId: bookId,
        parsed: book(3),
        measure: BatchMeasure(maxAnswerTokens: 6000),
      ),
      isA<BookNotLoadedYet>(),
    );
  });

  test('adds the new chapters after the stored ones and keeps the '
      'translation', () async {
    await load(book(2));
    final before = await repo.getBatchesForBook(bookId);
    expect(before.map((b) => b.batchType), ['metadata', 'content', 'content']);
    // Translate the title batch and the first chapter.
    await repo.markBatchAsTranslated(before[0].id, 'meta');
    await repo.markBatchAsTranslated(before[1].id, '<p>Text 0.</p>');
    final first = await repo.getChapterByBookAndIndex(bookId, 0);
    await repo.updateChapterTranslatedTitle(first!.id, 'Chapter 0');

    final outcome = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4),
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    expect(outcome, isA<ChaptersAppended>());
    expect((outcome as ChaptersAppended).added, 2);
    expect(outcome.total, 4);

    final chapters = await repo.getChaptersByBook(bookId);
    expect(chapters.map((c) => c.chapterIndex), [0, 1, 2, 3]);
    expect(chapters.first.translatedTitle, 'Chapter 0');

    final after = await repo.getBatchesForBook(bookId);
    expect(after.map((b) => b.batchIndex), [0, 1, 2, 3, 4]);
    expect(after.where((b) => b.batchType == 'metadata'), hasLength(1));
    expect(after[1].isTranslated, isTrue);
    expect(after[1].translatedText, '<p>Text 0.</p>');
    expect(after[3].originalText, contains('本文2'));
    expect(after[4].originalText, contains('本文3'));
    // The title batch runs again for the new chapters' titles.
    expect(after[0].isTranslated, isFalse);

    final linked = await repo.getChaptersForBatch(after[4].id);
    expect(linked.single.chapterIndex, 3);

    // Nothing new: nothing changes.
    final again = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4),
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    expect((again as ChaptersAppended).added, 0);
    expect(await repo.getBatchesForBook(bookId), hasLength(5));
  });

  test('a file whose first chapters differ is not appended', () async {
    await load(book(2));
    final outcome = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4, title: (i) => i == 1 ? '別の話' : null),
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    expect(outcome, isA<ChaptersDoNotMatch>());
    expect((outcome as ChaptersDoNotMatch).firstDifference, 2);
    expect(await repo.getChaptersByBook(bookId), hasLength(2));
  });
}
