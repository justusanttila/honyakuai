import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

void main() {
  test(
    'the title, the synopsis and tags, and the chapter titles are '
    'reset each on their own, and the series is named after the book again',
    () async {
      final db = AppDatabase.connect(
        DatabaseConnection(NativeDatabase.memory()),
      );
      addTearDown(db.close);
      final series = await db.projectsDao.createProject('本');
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: 'book',
              title: '本',
              language: 'ja',
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
              projectId: Value(series),
              synopsis: const Value('あらすじ。'),
              tags: const Value('["異世界"]'),
            ),
          );
      for (var i = 0; i < 3; i++) {
        await db.chaptersDao.insertChapter(
          ChaptersCompanion.insert(
            bookId: 'book',
            chapterIndex: i,
            title: '第$i話',
            translatedTitle: '',
            htmlPrefix: '',
            htmlSuffix: '',
            sourceHref: '$i',
            imageRefs: '[]',
          ),
        );
      }
      final first = (await db.chaptersDao.getChaptersByBook('book')).first;
      await db.chaptersDao.updateTranslatedTitle(first.id, 'Episode 0');
      await db.booksDao.updateTranslatedMetadata('book', 'Book', 'Author');
      await db.booksDao.saveTranslatedDetails(
        'book',
        synopsis: 'A synopsis.',
        tags: ['Isekai'],
      );
      expect((await db.projectsDao.getProject(series))!.name, 'Book');

      await db.booksDao.clearTranslatedTitle('book');
      var book = (await db.booksDao.getBook('book'))!;
      expect(book.translatedTitle, isNull);
      expect(book.translatedAuthor, isNull);
      expect(book.translatedSynopsis, 'A synopsis.');

      await db.booksDao.clearTranslatedAbout('book');
      book = (await db.booksDao.getBook('book'))!;
      expect(book.translatedSynopsis, isNull);
      expect(book.translatedTags, isNull);
      expect(book.synopsis, 'あらすじ。');
      expect((await db.projectsDao.getProject(series))!.name, '本');

      final repo = TranslationRepository(db: db);
      await repo.resetChapterTitles('book');
      expect(
        (await repo.getChaptersByBook('book')).map((c) => c.translatedTitle),
        ['', '', ''],
      );
    },
  );
}
