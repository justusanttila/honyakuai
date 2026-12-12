import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/epub/domain/services/epub_batch_builder.dart';
import 'package:honyakuai/features/translation/data/models/translatable_chapter.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';
import 'package:honyakuai/features/translation/domain/session/translation_context_settings.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

TranslatableChapter chapter(int i, int lines) => TranslatableChapter(
  id: 'ch_${i.toString().padLeft(3, '0')}',
  title: '第$i話',
  htmlContent: [
    for (var j = 0; j < lines; j++) '<p>第$i話の$j行目。彼は静かに尋ねた。窓の外では雨が降り続いていた。</p>',
  ].join('\n\n'),
  pageType: 'chapter',
  sourceHref: 'ch_$i.xhtml',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const bookId = 'file-book';

  test('translating a chapter again splits it with the Max batch size set '
      'now', () async {
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    // Split at 2.5k: chapter 1 is one batch at the end of the book.
    final repo = TranslationRepository(db: db);
    final chapters = [chapter(0, 60), chapter(1, 100)];
    final ids = await repo.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: {'title': '本', 'author': '作者'},
    );
    await repo.saveBatchesBulk(
      bookId: bookId,
      batches: await EpubBatchBuilder().buildTranslationBatches(
        allPages: chapters,
        bookTitle: '本',
        bookAuthor: '作者',
        measure: BatchMeasure(maxAnswerTokens: 2500),
      ),
      chapterIdMap: ids,
    );
    await db.customStatement(
      "UPDATE batches SET is_translated = 1, translated_text = '<p>x</p>' "
      'WHERE book_id = ?',
      [bookId],
    );
    Future<int> contentBatches() async =>
        (await db
                .customSelect(
                  'SELECT count(*) AS n FROM batches WHERE book_id = ? '
                  "AND batch_type = 'content'",
                  variables: [Variable.withString(bookId)],
                )
                .getSingle())
            .read<int>('n');
    expect(await contentBatches(), 2);

    final settings = container.read(translationContextSettingsProvider);
    await container
        .read(translationContextSettingsProvider.notifier)
        .update(settings.copyWith(maxBatchTokens: 1000));
    await container
        .read(translationStateProvider.notifier)
        .resetChapterTranslation(bookId, 1);

    // Chapter 0 stays translated as it was; chapter 1 is in parts now.
    expect(await contentBatches(), greaterThan(3));
    final parts = await db
        .customSelect(
          'SELECT j.part_number FROM chapter_batch_junction j '
          'JOIN chapters c ON c.id = j.chapter_id '
          'WHERE c.book_id = ? AND c.chapter_index = 1',
          variables: [Variable.withString(bookId)],
        )
        .get();
    expect(
      parts.every((p) => p.readNullable<int>('part_number') != null),
      isTrue,
    );
  });
}
