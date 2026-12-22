import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/translation/data/models/translation_batch.dart'
    as model;
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_row_tile.dart';
import 'package:honyakuai/features/translation/presentation/widgets/chapter_selection/chapter_selection_display_utils.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('metadata translated in part can be deleted: titles, synopsis and '
      'tags go, and the series is named after the book again', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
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
    Future<bool> started() =>
        db.chaptersDao.watchHasTranslatedMetadata('book').first;
    expect(await started(), isFalse);

    // One title of three, as Translate book details leaves a long novel.
    final first = (await db.chaptersDao.getChaptersByBook('book')).first;
    await db.chaptersDao.updateTranslatedTitle(first.id, 'Episode 0');
    expect(await started(), isTrue);
    await db.booksDao.updateTranslatedMetadata('book', 'Book', 'Author');
    await db.booksDao.saveTranslatedDetails(
      'book',
      synopsis: 'A synopsis.',
      tags: ['Isekai'],
    );
    expect((await db.projectsDao.getProject(series))!.name, 'Book');

    await TranslationRepository(db: db).resetMetadataTranslation('book');
    expect(await started(), isFalse);
    final book = (await db.booksDao.getBook('book'))!;
    expect(book.translatedTitle, isNull);
    expect(book.translatedSynopsis, isNull);
    expect(book.translatedTags, isNull);
    expect(book.synopsis, 'あらすじ。');
    expect((await db.projectsDao.getProject(series))!.name, '本');
  });

  testWidgets('the metadata row offers its reset once a part is translated, '
      'and can still be chosen for the rest', (tester) async {
    const batch = model.TranslationBatch(
      id: 0,
      label: 'Metadata',
      pageIds: [],
      chapters: [],
      pageCount: 0,
      approxContentLength: 0,
      batchType: 'metadata',
      batchIndex: 0,
    );
    final chosen = ValueNotifier(false);
    var resets = 0;
    Future<void> show({required bool started}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChapterRowTile(
            item: groupItemsForDisplay(const [batch]).single,
            translatedChapters: const {},
            translatedBatches: const {},
            failedBatches: const {},
            selectedChapters: ValueNotifier({}),
            selectedMetadata: chosen,
            metadataStarted: started,
            onReset: () => resets++,
          ),
        ),
      ),
    );

    await show(started: false);
    expect(find.byIcon(Icons.refresh), findsNothing);

    await show(started: true);
    await tester.tap(find.byIcon(Icons.refresh));
    expect(resets, 1);
    await tester.tap(find.textContaining('Book Metadata'));
    expect(chosen.value, isTrue);
  });
}
