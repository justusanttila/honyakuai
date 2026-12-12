import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/translation/domain/session/batch_sizing.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import '../helpers/tiny_epub.dart';

void main() {
  late Directory tmp;
  late AppDatabase db;
  late BookImageStore images;
  late BookStructure structure;

  setUp(() async {
    BookPaths.clear();
    tmp = await Directory.systemTemp.createTemp('book_structure_test');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    images = BookImageStore(
      db,
      directory: () async => Directory('${tmp.path}/book_images'),
    );
    structure = BookStructure(
      repository: TranslationRepository(db: db),
      images: images,
    );
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<Book> addEpub(
    String name, {
    List<int> picture = const [1, 2, 3],
  }) async {
    final file = await writeTinyEpub('${tmp.path}/$name', picture: picture);
    final project = await db.projectsDao.ensureProject();
    return ProjectLibrary(
      db,
    ).addOrOpenFile(projectId: project, path: file.path);
  }

  test(
    'an EPUB is stored whole at import and reads without its file',
    () async {
      final book = await addEpub('tiny.epub');

      expect(
        await structure.storeIfMissing(
          bookId: book.id,
          path: book.epubPath!,
          measure: BatchMeasure(maxAnswerTokens: 6000),
        ),
        isTrue,
      );

      expect(await db.chaptersDao.getChaptersByBook(book.id), isNotEmpty);
      final batches = await db.batchesDao.getBatchesByBook(book.id);
      expect(batches.map((b) => b.originalText).join(), contains('朝が来た'));
      final stored = await db.booksDao.getBook(book.id);
      expect(stored!.imagesStoredAt, isNotNull);

      // The file goes; the book and its picture stay.
      await File(book.epubPath!).delete();
      expect(await images.find(book.id, '../Images/pic.png'), [1, 2, 3]);
      expect(await images.find(book.id, 'OEBPS/Images/pic.png'), [1, 2, 3]);
      expect(await images.find(book.id, 'pic.png'), [1, 2, 3]);
      expect(await images.find(book.id, 'other.png'), isNull);
      expect(await images.allOf(book.id), {
        'Images/pic.png': [1, 2, 3],
      });
      expect(
        await ProjectLibrary.isUsable(db, ProjectLibrary.pathOf(stored)),
        isTrue,
      );

      // Stored once: opening it again reads nothing.
      expect(
        await structure.storeIfMissing(
          bookId: book.id,
          path: book.epubPath!,
          measure: BatchMeasure(maxAnswerTokens: 6000),
        ),
        isFalse,
      );
    },
  );

  test(
    'a book stored before pictures were kept gets them on first use',
    () async {
      final book = await addEpub('old.epub', picture: [9, 9]);
      expect(book.imagesStoredAt, isNull);

      await images.ensureStored(book.id);

      expect(await images.find(book.id, 'Images/pic.png'), [9, 9]);
      expect((await db.booksDao.getBook(book.id))!.imagesStoredAt, isNotNull);
    },
  );

  test('pictures no book uses any more are removed', () async {
    final a = await addEpub('a.epub', picture: [1]);
    final b = await addEpub('b.epub', picture: [2]);
    await images.ensureStored(a.id);
    await images.ensureStored(b.id);
    final dir = Directory('${tmp.path}/book_images');
    expect(dir.listSync(), hasLength(2));

    await (db.delete(db.bookImages)..where((i) => i.bookId.equals(a.id))).go();
    await images.removeUnused();

    expect(dir.listSync(), hasLength(1));
    expect(await images.find(b.id, 'pic.png'), [2]);
  });

  test('a book without its file or chapters is not usable', () async {
    expect(await ProjectLibrary.isUsable(db, '/nowhere/gone.epub'), isFalse);
    expect(await ProjectLibrary.isUsable(db, missingFilePath('x')), isFalse);
  });
}
