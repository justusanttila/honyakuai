import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/presentation/reader_providers.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/tiny_epub.dart';

void main() {
  test('the reader shows a book read as is in its own words, and the '
      'translation once it is translated instead', () async {
    BookPaths.clear();
    final tmp = await Directory.systemTemp.createTemp('read_as_is_reader');
    addTearDown(() => tmp.delete(recursive: true));
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    final file = await writeTinyEpub('${tmp.path}/tiny.epub');
    final series = await db.projectsDao.createProject('Saga');
    final book = await ProjectLibrary(
      db,
    ).addOrOpen(projectId: series, path: file.path);
    await BookStructure(
      repository: TranslationRepository(db: db),
      images: BookImageStore(
        db,
        directory: () async => Directory('${tmp.path}/images'),
      ),
    ).storeFromFile(bookId: book.id, path: file.path);
    await db.booksDao.setReadAsIs(book.id, true);

    SharedPreferences.setMockInitialValues({});
    final c = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(readerBookProvider(book.id), (_, _) {});
    addTearDown(sub.close);

    final reader = await c.read(readerBookProvider(book.id).future);
    expect(reader.original, isTrue);
    expect(reader.title, '小さな本');
    expect(reader.chapters.any((c) => c.isMissing), isFalse);
    expect(reader.chapters.map((ch) => ch.title), ['第一章', '第二章']);
    final at = readerChapterProvider((
      bookId: book.id,
      chapterId: chapterIdOfKey(reader.chapters.first.key)!,
    ));
    addTearDown(c.listen(at, (_, _) {}).close);
    final first = await c.read(at.future);
    final words = [
      for (final b in first.blocks)
        if (b is ReaderTextBlock) b.text.plain,
    ];
    expect(words, contains('朝が来た。'));
    expect(first.blocks.whereType<ReaderImageBlock>(), isNotEmpty);

    // Translating instead: nothing is translated yet, so there is only the
    // page that offers to.
    await db.booksDao.setReadAsIs(book.id, false);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final translated = await c.read(readerBookProvider(book.id).future);
    expect(translated.original, isFalse);
    expect(translated.nothingToRead, isTrue);
    expect(translated.chapters.single.missing, hasLength(2));
  });
}
