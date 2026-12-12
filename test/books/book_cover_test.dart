import 'dart:io';

import 'package:archive/archive.dart';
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
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';

import '../helpers/tiny_epub.dart';

final _png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3, 4]);
final _jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 7, 7, 7]);
final _picked = Uint8List.fromList([0xFF, 0xD8, 0xFF, 5, 5]);

const _pic1 = 'https://1.mitemin.net/userpageimage/viewimagebig/icode/i1/';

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
<p id="L2"><img src="$_pic1"></p>
</div></div></article>
</body></html>''';

void main() {
  late Directory tmp;
  late AppDatabase db;
  late BookImageStore images;
  late BookStructure structure;

  setUp(() async {
    BookPaths.clear();
    tmp = await Directory.systemTemp.createTemp('book_cover_test');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    images = BookImageStore(
      db,
      directory: () async => Directory('${tmp.path}/book_images'),
      oldWebCache: () async => null,
      fetch: (uri) async => uri.toString() == _pic1 ? _png : null,
      sleep: (_) async {},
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

  Future<Book> book(String id) async => (await db.booksDao.getBook(id))!;

  Future<String> addEpub({List<int>? cover}) async {
    final file = await writeTinyEpub(
      '${tmp.path}/tiny.epub',
      picture: _png,
      cover: cover,
    );
    final project = await db.projectsDao.ensureProject();
    final added = await ProjectLibrary(
      db,
    ).addOrOpenFile(projectId: project, path: file.path);
    await structure.storeIfMissing(
      bookId: added.id,
      path: file.path,
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    return added.id;
  }

  Future<String> addNovel() async {
    final file = File('${tmp.path}/n1234.html')..writeAsStringSync(_novel());
    final project = await db.projectsDao.ensureProject();
    final added = await ProjectLibrary(db).addOrOpenFile(
      projectId: project,
      path: file.path,
      inputStyle: 'syosetu_html',
      bookId: 'syosetu-n1234',
    );
    await structure.storeFromFile(
      bookId: added.id,
      path: file.path,
      measure: BatchMeasure(maxAnswerTokens: 6000),
    );
    await images.storeFromWeb(added.id);
    return added.id;
  }

  Future<void> translateAll(String bookId) =>
      (db.update(db.batches)..where((b) => b.bookId.equals(bookId))).write(
        const BatchesCompanion(
          translatedText: Value('<p>Morning.</p>'),
          isTranslated: Value(true),
        ),
      );

  Future<Archive> export(String bookId) async {
    final out = '${tmp.path}/out.epub';
    await ExportTranslationUsecase(
      repository: TranslationRepository(db: db),
    ).exportAsEpub(
      bookId: bookId,
      outputPath: out,
      images: await images.allOf(bookId),
      webImages: await images.webOf(bookId),
      cover: await images.coverOf(await book(bookId)),
    );
    return ZipDecoder().decodeBytes(File(out).readAsBytesSync());
  }

  String text(Archive zip, String suffix) => String.fromCharCodes(
    zip.files.firstWhere((f) => f.name.endsWith(suffix)).content,
  );

  test('an EPUB keeps the cover its file names', () async {
    final id = await addEpub(cover: _jpg);
    expect((await book(id)).coverPicture, 'Images/front.jpg');
    expect((await images.coverOf(await book(id)))!.picture.bytes, _jpg);
  });

  test('an EPUB without a cover shows none', () async {
    final id = await addEpub();
    expect((await book(id)).coverPicture, '');
    expect(await images.coverOf(await book(id)), isNull);
  });

  test('an EPUB stored before covers finds its cover later', () async {
    final id = await addEpub(cover: _jpg);
    await (db.update(db.books)..where((b) => b.id.equals(id))).write(
      const BooksCompanion(coverPicture: Value(null)),
    );
    await images.ensureCover(id);
    expect((await book(id)).coverPicture, 'Images/front.jpg');

    // Without its file, a picture named "cover" is taken.
    await (db.update(db.books)..where((b) => b.id.equals(id))).write(
      const BooksCompanion(coverPicture: Value(null)),
    );
    await File((await book(id)).epubPath!).delete();
    await images.ensureCover(id);
    expect((await book(id)).coverPicture, '');
  });

  test('a web novel gets a picture file or an illustration as cover', () async {
    final id = await addNovel();
    expect((await book(id)).coverPicture, isNull);
    expect((await images.picturesOf(id)).map((p) => p.path), [_pic1]);

    await images.setCoverFromBytes(id, _picked);
    final picked = (await book(id)).coverPicture!;
    expect(BookImageStore.isPickedCover(picked), isTrue);
    expect((await images.coverOf(await book(id)))!.picture.bytes, _picked);
    // The chosen file is not offered as one of the book's pictures, nor
    // exported as one.
    expect((await images.picturesOf(id)).map((p) => p.path), [_pic1]);
    expect(await images.allOf(id), isEmpty);

    await images.setCover(id, _pic1);
    expect((await book(id)).coverPicture, _pic1);
    // The picked file is let go once another cover is chosen.
    final rows = await db.select(db.bookImages).get();
    expect(rows.map((r) => r.path), [_pic1]);

    await images.clearCover(id);
    expect((await book(id)).coverPicture, '');
    await images.resetCover(id);
    expect((await book(id)).coverPicture, isNull);
  });

  test('not a picture is refused', () async {
    final id = await addNovel();
    expect(
      () => images.setCoverFromBytes(id, '<html>'.codeUnits),
      throwsA(isA<NotAPictureException>()),
    );
  });

  test('an export opens with the chosen cover', () async {
    final id = await addNovel();
    await translateAll(id);
    await images.setCoverFromBytes(id, _picked);

    final zip = await export(id);
    final opf = text(zip, '.opf');
    expect(
      zip.files
          .where((f) => f.name.endsWith('Images/cover.jpg'))
          .single
          .content,
      _picked,
    );
    expect(
      opf,
      contains(
        'href="Images/cover.jpg" media-type="image/jpeg" '
        'properties="cover-image"',
      ),
    );
    expect(
      opf,
      contains('<meta name="cover" content="img_Images_cover_jpg"/>'),
    );
    // The cover page comes first.
    final spine = RegExp(
      r'<itemref idref="([^"]+)"/>',
    ).allMatches(opf).map((m) => m.group(1)).toList();
    expect(spine.first, 'cover_page');
    expect(text(zip, 'cover.xhtml'), contains('src="Images/cover.jpg"'));
  });

  test('an illustration chosen as cover is not added twice', () async {
    final id = await addNovel();
    await translateAll(id);
    await images.setCover(id, _pic1);

    final zip = await export(id);
    final opf = text(zip, '.opf');
    expect(zip.files.where((f) => f.name.contains('Images/cover')), isEmpty);
    expect(
      RegExp(
        r'Images/web/\w+\.png" media-type="image/png" '
        r'properties="cover-image"',
      ).hasMatch(opf),
      isTrue,
    );
    expect(text(zip, 'cover.xhtml'), contains('src="Images/web/'));
  });

  test('an EPUB export marks its own cover picture', () async {
    final id = await addEpub(cover: _jpg);
    await translateAll(id);
    // Without the file, the stored pictures go in and a cover page shows
    // the cover.
    await File((await book(id)).epubPath!).delete();

    final zip = await export(id);
    final opf = text(zip, '.opf');
    expect(
      opf,
      contains(
        'href="Images/front.jpg" media-type="image/jpeg" '
        'properties="cover-image"',
      ),
    );
    expect(text(zip, 'cover.xhtml'), contains('src="Images/front.jpg"'));
  });
}
