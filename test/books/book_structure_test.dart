import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/data/own_book_files.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/input/domain/syosetu/chapter_numbers.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import 'package:sqlite3/sqlite3.dart' show sqlite3;

import '../helpers/texts.dart';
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
      ownFiles: OwnBookFiles(
        documents: () async => Directory('${tmp.path}/docs'),
        support: () async => Directory('${tmp.path}/support'),
      ),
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
    return ProjectLibrary(db).addOrOpen(projectId: project, path: file.path);
  }

  test('a PDF brings its pictures and its cover', () async {
    final file = await File(
      'test/fixtures/pdf/pictures.pdf',
    ).copy('${tmp.path}/painted.pdf');
    final project = await db.projectsDao.ensureProject();
    final book = await ProjectLibrary(
      db,
    ).addOrOpen(projectId: project, path: file.path);

    Future<BookCoverPicture?> cover() async =>
        images.coverOf((await db.booksDao.getBook(book.id))!);

    await structure.takeFromFile(book.id);

    expect(await images.find(book.id, 'pictures/p0002-1.png'), isNotNull);
    expect(await images.find(book.id, 'pictures/p0003-1.png'), isNotNull);
    expect((await cover())!.path, 'pictures/cover.jpg');

    // Another cover can be chosen, and the book's own come back.
    await images.setCover(book.id, 'pictures/p0003-1.png');
    await images.resetCover(book.id);
    expect((await cover())!.path, 'pictures/cover.jpg');
  });

  test(
    'an EPUB is stored whole at import and reads without its file',
    () async {
      final book = await addEpub('tiny.epub');

      await structure.takeFromFile(book.id);

      expect(await db.chaptersDao.getChaptersByBook(book.id), isNotEmpty);
      expect(
        (await db.paragraphsDao.firstSources(book.id)).join(),
        contains('朝が来た'),
      );
      final stored = await db.booksDao.getBook(book.id);
      expect(stored!.imagesStoredAt, isNotNull);

      // The book is the one in the library now. The user's own file stays
      // theirs, and may go.
      expect(stored.epubPath, isNull);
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
    },
  );

  test('a book stored before pictures were kept gets them from its '
      'file', () async {
    final book = await addEpub('old.epub', picture: [9, 9]);
    await db.seedChapter(book.id, 0, [('朝が来た。', 'Morning came.')]);
    expect(book.imagesStoredAt, isNull);

    await structure.takeFromFile(book.id);

    expect(await images.find(book.id, 'Images/pic.png'), [9, 9]);
    final stored = (await db.booksDao.getBook(book.id))!;
    expect(stored.imagesStoredAt, isNotNull);
    expect(stored.epubPath, isNull);
    // Its chapters are as they were.
    expect(await db.chaptersDao.getChaptersByBook(book.id), hasLength(1));
  });

  test('a prologue is a chapter, a copyright page is not', () async {
    Future<int> chapters(String type) async {
      final file = await writeTinyEpub(
        '${tmp.path}/$type.epub',
        secondType: type,
      );
      final book = await ProjectLibrary(db).addOrOpen(
        projectId: await db.projectsDao.ensureProject(),
        path: file.path,
      );
      await structure.takeFromFile(book.id);
      return (await db.chaptersDao.getChaptersByBook(book.id)).length;
    }

    expect(await chapters('prologue'), 2);
    expect(await chapters('copyright-page'), 1);
  });

  test('a file that can\'t be read stays the book\'s until it can', () async {
    final file = File('${tmp.path}/broken.epub')..writeAsStringSync('no zip');
    final project = await db.projectsDao.ensureProject();
    final book = await ProjectLibrary(
      db,
    ).addOrOpen(projectId: project, path: file.path);
    await expectLater(structure.takeFromFile(book.id), throwsA(anything));
    expect((await db.booksDao.getBook(book.id))!.epubPath, file.path);
  });

  test('a web novel imported by an older version gets what only its file '
      'had, and the file goes', () async {
    final folder = Directory('${tmp.path}/docs/HonyakuAI/syosetu')
      ..createSync(recursive: true);
    const novel = SyosetuNovelRef(
      host: SyosetuNovelRef.kakuyomuHost,
      ncode: '168',
    );
    final file = File('${folder.path}/kakuyomu-168.html')
      ..writeAsStringSync(
        buildCombinedHtml(
          novel: novel,
          title: '小説',
          author: null,
          episodes: [
            for (final (number, id) in [(3, '11'), (4, '12')])
              (
                number,
                SyosetuEpisode(
                  title: '$number話',
                  bodyHtml:
                      '<div class="js-novel-text p-novel__text">'
                      '<p>朝。</p><p><br></p><p><br></p><p>夜$number。</p></div>',
                  source: 'https://kakuyomu.jp/works/168/episodes/$id',
                ),
              ),
          ],
        ),
      );
    final project = await db.projectsDao.ensureProject();
    final book = await ProjectLibrary(db).addOrOpen(
      projectId: project,
      path: file.path,
      inputStyle: 'syosetu_html',
    );
    expect(book.id, 'kakuyomu-168');
    final first = await db.seedChapter(book.id, 0, [
      ('朝。', 'Morning.'),
      ('夜3。', 'Night.'),
    ], title: '3話');
    // The second one's Japanese never came from another device.
    await db.seedChapter(book.id, 1, const [], title: '4話');
    await db.customStatement(
      'UPDATE chapters SET paragraph_count = 2 WHERE chapter_index = 1',
    );

    await structure.takeFromFile(book.id);

    final stored = (await db.booksDao.getBook(book.id))!;
    expect(stored.epubPath, isNull);
    expect(stored.sourceUrl, 'https://kakuyomu.jp/works/168');
    expect(file.existsSync(), isFalse);
    final held = (await HeldChapters.of(db, book.id))!;
    expect((held.count, held.first, held.last), (2, 3, 4));
    expect(held.lastUrl, 'https://kakuyomu.jp/works/168/episodes/12');
    final rows = await db.paragraphsDao.rowsOf(first);
    expect(rows.map((r) => r.gapBefore), [false, true]);
    expect(rows.map((r) => r.translation), ['Morning.', 'Night.']);
    final chapters = await db.chaptersDao.getChaptersByBook(book.id);
    expect(
      (await db.paragraphsDao.rowsOf(chapters.last.id)).map((r) => r.source),
      ['朝。', '夜4。'],
    );
  });

  test('the app\'s copies go once no library needs them', () async {
    File copy(String name) => File('${tmp.path}/docs/HonyakuAI/$name')
      ..createSync(recursive: true)
      ..setLastModifiedSync(DateTime(2026));
    final unused = copy('books/old.epub');
    final here = copy('books/here.epub');
    final theirs = copy('syosetu/n1ab.html');
    final pages = copy('syosetu/n1ab/1.html').parent;
    final fresh = File('${tmp.path}/docs/HonyakuAI/books/picked.epub')
      ..createSync();
    final own = File('${tmp.path}/mine/old.epub')..createSync(recursive: true);
    await db.seedBook('here');
    await db.booksDao.setPath('here', '/moved/HonyakuAI/books/here.epub');
    // Another account's library on this device still has to read its novel.
    final other = Directory('${tmp.path}/support/databases/accounts/a')
      ..createSync(recursive: true);
    final library = sqlite3.open('${other.path}/app_database.sqlite')
      ..execute('CREATE TABLE books (id TEXT, epub_path TEXT)')
      ..execute("INSERT INTO books VALUES ('x', '/d/syosetu/n1ab.html')");
    library.close();

    await structure.ownFiles.removeUnused(db);

    expect(unused.existsSync(), isFalse);
    expect(here.existsSync(), isTrue);
    expect(theirs.existsSync(), isTrue);
    expect(fresh.existsSync(), isTrue);
    expect(own.existsSync(), isTrue);
    // New pages belong to an import that was just stopped.
    expect(pages.existsSync(), isTrue);
  });

  test('pictures no book uses any more are removed', () async {
    final a = await addEpub('a.epub', picture: [1]);
    final b = await addEpub('b.epub', picture: [2]);
    await structure.takeFromFile(a.id);
    await structure.takeFromFile(b.id);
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
