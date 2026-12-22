import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
final _jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 9, 9]);

const _pic1 = 'https://1.mitemin.net/userpageimage/viewimagebig/icode/i1/';
const _pic2 = 'https://2.mitemin.net/userpageimage/viewimagebig/icode/i2/';

String _novel() =>
    '''
<html><head><title>T</title>
<link rel="canonical" href="https://ncode.syosetu.com/n1234/">
</head><body>
<article class="p-novel" data-episode="1" data-source="https://ncode.syosetu.com/n1234/1/">
<h1 class="p-novel__title p-novel__title--rensai">第一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">
<p id="L1">朝が来た。</p>
<p id="L2"><a href="//1.mitemin.net/i1/"><img src="//1.mitemin.net/userpageimage/viewimagebig/icode/i1/"></a></p>
</div></div></article>
<article class="p-novel" data-episode="2" data-source="https://ncode.syosetu.com/n1234/2/">
<h1 class="p-novel__title p-novel__title--rensai">第二話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text">
<p id="L1">夜が来た。</p>
<p id="L2"><img src="$_pic2"></p>
</div></div></article>
</body></html>''';

void main() {
  late Directory tmp;
  late AppDatabase db;
  late List<Uri> fetched;
  late List<Duration> pauses;
  late Map<String, Uint8List?> site;

  BookImageStore store({Directory? oldCache}) => BookImageStore(
    db,
    directory: () async => Directory('${tmp.path}/book_images'),
    oldWebCache: () async => oldCache,
    fetch: (uri) async {
      fetched.add(uri);
      return site[uri.toString()];
    },
    sleep: (d) async => pauses.add(d),
  );

  setUp(() async {
    BookPaths.clear();
    tmp = await Directory.systemTemp.createTemp('web_pictures_test');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    fetched = [];
    pauses = [];
    site = {_pic1: _png, _pic2: _jpg};
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<String> addNovel(BookImageStore images) async {
    final file = File('${tmp.path}/n1234.html')..writeAsStringSync(_novel());
    final project = await db.projectsDao.ensureProject();
    final book = await ProjectLibrary(db).addOrOpenFile(
      projectId: project,
      path: file.path,
      inputStyle: 'syosetu_html',
      bookId: 'syosetu-n1234',
    );
    await BookStructure(
      repository: TranslationRepository(db: db),
      images: images,
    ).storeFromFile(bookId: book.id, path: file.path);
    return book.id;
  }

  test('a web novel\'s pictures are downloaded once, politely', () async {
    final images = store();
    final bookId = await addNovel(images);
    expect(await images.missingWebRefs(bookId), [_pic1, _pic2]);

    final progress = <(int, int)>[];
    final outcome = await images.storeFromWeb(
      bookId,
      onProgress: (done, total) => progress.add((done, total)),
    );

    expect(outcome.stored, 2);
    expect(outcome.failed, 0);
    expect(fetched.map((u) => u.toString()), [_pic1, _pic2]);
    expect(pauses, [const Duration(milliseconds: 500)]);
    expect(progress.last, (2, 2));
    expect(await images.findWeb(bookId, _pic1), _png);
    expect((await images.webOf(bookId))[_pic2]!.mediaType, 'image/jpeg');
    // Web pictures are not the book's own files.
    expect(await images.allOf(bookId), isEmpty);
    expect(await images.find(bookId, 'i1'), isNull);

    // Nothing is missing, so nothing is asked again.
    fetched.clear();
    expect((await images.storeFromWeb(bookId)).missing, 0);
    expect(fetched, isEmpty);
  });

  test('an error page is not kept, and is tried again next time', () async {
    site[_pic2] = Uint8List.fromList('<html>Not found</html>'.codeUnits);
    final images = store();
    final bookId = await addNovel(images);

    final outcome = await images.storeFromWeb(bookId);
    expect(outcome.stored, 1);
    expect(outcome.failed, 1);
    expect(await images.missingWebRefs(bookId), [_pic2]);

    site[_pic2] = _jpg;
    expect((await images.storeFromWeb(bookId)).stored, 1);
    expect(await images.missingWebRefs(bookId), isEmpty);
  });

  test('stopping leaves the rest for later', () async {
    final images = store();
    final bookId = await addNovel(images);
    var stop = false;
    await images.storeFromWeb(
      bookId,
      cancelled: () => stop,
      onProgress: (done, _) => stop = done >= 1,
    );
    expect(fetched, hasLength(1));
    expect(await images.missingWebRefs(bookId), [_pic2]);
  });

  test(
    'pictures the reader kept before are moved in, not downloaded',
    () async {
      final old = Directory('${tmp.path}/reader_images')..createSync();
      File(
        '${old.path}/${BookImageStore.webCacheName(_pic1)}',
      ).writeAsBytesSync(_png);
      final images = store(oldCache: old);
      final bookId = await addNovel(images);

      await images.storeFromWeb(bookId);

      expect(fetched.map((u) => u.toString()), [_pic2]);
      expect(pauses, isEmpty);
      expect(await images.findWeb(bookId, _pic1), _png);
    },
  );

  test('an export shows the original in gray where nothing is '
      'translated', () async {
    final bookId = await addNovel(store());
    final first = (await db.chaptersDao.getChaptersByBook(bookId)).first;
    await db.customStatement(
      'INSERT INTO paragraphs (chapter_id, position, source, translation) '
      "VALUES (?, 2, '昼が来た。', 'Noon.')",
      [first.id],
    );
    final out = '${tmp.path}/out.epub';

    await ExportTranslationUsecase(
      repository: TranslationRepository(db: db),
    ).exportAsEpub(bookId: bookId, outputPath: out);

    final zip = ZipDecoder().decodeBytes(File(out).readAsBytesSync());
    String read(String end) => utf8.decode(
      zip.files.firstWhere((f) => f.name.endsWith(end)).content as List<int>,
    );
    expect(
      read('chapter_0.xhtml'),
      matches(
        RegExp(
          r'<p class="untranslated">朝が来た。</p>.*<p>Noon\.</p>',
          dotAll: true,
        ),
      ),
    );
    expect(read('book.css'), contains('.untranslated'));
    // The chapter with nothing translated stays out.
    expect(zip.files.where((f) => f.name.endsWith('chapter_1.xhtml')), isEmpty);
  });

  test('an export carries the web pictures', () async {
    final images = store();
    final bookId = await addNovel(images);
    await images.storeFromWeb(bookId);
    await db.customStatement(
      "UPDATE paragraphs SET translation = CASE WHEN source LIKE '{{IMG%' "
      "THEN source ELSE 'Morning.' END",
    );
    final out = '${tmp.path}/out.epub';

    await ExportTranslationUsecase(
      repository: TranslationRepository(db: db),
    ).exportAsEpub(
      bookId: bookId,
      outputPath: out,
      webImages: await images.webOf(bookId),
    );

    final zip = ZipDecoder().decodeBytes(File(out).readAsBytesSync());
    final names = zip.files.map((f) => f.name).toList();
    final pngs = names.where(
      (n) => n.contains('Images/web/') && n.endsWith('.png'),
    );
    final jpgs = names.where(
      (n) => n.contains('Images/web/') && n.endsWith('.jpg'),
    );
    expect(pngs, hasLength(1));
    expect(jpgs, hasLength(1));
    final opf = String.fromCharCodes(
      zip.files.firstWhere((f) => f.name.endsWith('.opf')).content,
    );
    expect(opf, contains('image/png'));
    expect(opf, contains('image/jpeg'));
    final chapter = String.fromCharCodes(
      zip.files.firstWhere((f) => f.name.endsWith('chapter_0.xhtml')).content,
    );
    expect(
      chapter,
      contains(
        'src="../${pngs.single.replaceFirst(RegExp(r'^.*?(?=Images/)'), '')}"',
      ),
    );
    expect(chapter, isNot(contains('mitemin')));
  });

  test('picture types are told by their bytes', () {
    expect(BookImageStore.pictureTypeOf(_png), 'image/png');
    expect(BookImageStore.pictureTypeOf(_jpg), 'image/jpeg');
    expect(BookImageStore.pictureTypeOf('GIF89a'.codeUnits), 'image/gif');
    expect(BookImageStore.pictureTypeOf('<!DOCTYPE'.codeUnits), isNull);
  });

  test('import keeps the novel\'s and each chapter\'s page', () async {
    final bookId = await addNovel(store());
    final book = await db.booksDao.getBook(bookId);
    expect(book!.sourceUrl, 'https://ncode.syosetu.com/n1234/');
    final chapters = await db.chaptersDao.getChaptersByBook(bookId);
    expect(chapters.map((c) => c.sourceUrl), [
      'https://ncode.syosetu.com/n1234/1/',
      'https://ncode.syosetu.com/n1234/2/',
    ]);
  });

  test('a book from before gets its pages from its file', () async {
    final bookId = await addNovel(store());
    await db
        .update(db.books)
        .write(const BooksCompanion(sourceUrl: Value(null)));
    await db
        .update(db.chapters)
        .write(const ChaptersCompanion(sourceUrl: Value(null)));

    final parsed = await SyosetuHtmlParser().parse('${tmp.path}/n1234.html');
    await TranslationRepository(db: db).fillSourceUrls(
      bookId: bookId,
      bookUrl: parsed.sourceUrl,
      chapters: parsed.chapters,
    );

    expect(
      (await db.booksDao.getBook(bookId))!.sourceUrl,
      'https://ncode.syosetu.com/n1234/',
    );
    final chapters = await db.chaptersDao.getChaptersByBook(bookId);
    expect(chapters.last.sourceUrl, 'https://ncode.syosetu.com/n1234/2/');
  });
}
