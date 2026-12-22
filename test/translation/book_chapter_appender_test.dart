import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/input/domain/book_input_parser.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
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
    await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: parsed.chapters,
      bookMetadata: {'title': parsed.title, 'author': parsed.author},
    );
  }

  test('a book not opened yet is left alone', () async {
    expect(
      await appendNewChapters(
        repository: repo,
        bookId: bookId,
        parsed: book(3),
      ),
      isA<BookNotLoadedYet>(),
    );
  });

  test('adds the new chapters after the stored ones and keeps the '
      'translation', () async {
    await load(book(2));
    // Translate the first chapter and both titles.
    final [first, second] = await repo.getChaptersByBook(bookId);
    await db.paragraphsDao.saveTranslations({
      (await db.paragraphsDao.rowsOf(first.id)).single.id: 'Text 0.',
    });
    await repo.updateChapterTranslatedTitle(first.id, 'Chapter 0');
    await repo.updateChapterTranslatedTitle(second.id, 'Chapter 1');
    await repo.updateTranslatedMetadata(bookId, 'Test Novel', 'Taro Yamada');
    expect(await repo.bookDetailsTranslated(bookId), isTrue);

    final outcome = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4),
    );
    expect(outcome, isA<ChaptersAppended>());
    expect((outcome as ChaptersAppended).added, 2);
    expect(outcome.total, 4);

    final chapters = await repo.getChaptersByBook(bookId);
    expect(chapters.map((c) => c.chapterIndex), [0, 1, 2, 3]);
    expect(chapters.first.translatedTitle, 'Chapter 0');

    Future<List<List<(String, String)>>> texts() async => [
      for (final chapter in await db.chapterTexts(bookId))
        [for (final p in chapter.paragraphs) (p.source, p.translation ?? '')],
    ];
    final after = await texts();
    expect(after, [
      [('本文0。', 'Text 0.')],
      [('本文1。', '')],
      [('本文2。', '')],
      [('本文3。', '')],
    ]);
    // The next run also translates the new chapters' titles.
    expect(await repo.bookDetailsTranslated(bookId), isFalse);

    // Nothing new: nothing changes.
    final again = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4),
    );
    expect((again as ChaptersAppended).added, 0);
    expect(await texts(), after);
  });

  test('a file whose first chapters differ is not appended', () async {
    await load(book(2));
    final outcome = await appendNewChapters(
      repository: repo,
      bookId: bookId,
      parsed: book(4, title: (i) => i == 1 ? '別の話' : null),
    );
    expect(outcome, isA<ChaptersDoNotMatch>());
    expect((outcome as ChaptersDoNotMatch).firstDifference, 2);
    expect(await repo.getChaptersByBook(bookId), hasLength(2));
  });
}
