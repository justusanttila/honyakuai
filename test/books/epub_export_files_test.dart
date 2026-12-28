import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/epub/domain/services/epub_file.dart';
import 'package:honyakuai/features/epub/domain/services/epub_parser.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';
import 'package:xml/xml.dart';

/// What the EPUB of a book with awkward names holds.
void main() {
  late Directory tmp;
  late AppDatabase db;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('epub_export_files');
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    await db
        .into(db.books)
        .insert(
          BooksCompanion.insert(
            id: 'b',
            title: '本',
            language: 'ja',
            createdAt: DateTime(2026),
            lastAccessedAt: DateTime(2026),
            translatedTitle: const Value('The Book'),
          ),
        );
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  Future<void> chapter(
    int index, {
    String title = '',
    String? file,
    String source = '朝。',
    required String translation,
    List<String> pictures = const [],
  }) async {
    final id = await db
        .into(db.chapters)
        .insert(
          ChaptersCompanion.insert(
            bookId: 'b',
            chapterIndex: index,
            title: title,
            translatedTitle: title,
            htmlPrefix:
                "<html lang='ja' xml:lang=\"ja\"><head><title/></head><body>",
            htmlSuffix: '</body></html>',
            imageRefs: jsonEncode(pictures),
            sourceHref: file ?? 'chapter_$index.xhtml',
            originalFilename: Value(file),
          ),
        );
    await db
        .into(db.paragraphs)
        .insert(
          ParagraphsCompanion.insert(
            chapterId: id,
            position: 0,
            source: source,
            translation: Value(translation),
          ),
        );
  }

  Uint8List picture(int byte) => Uint8List.fromList([byte]);

  Future<Map<String, String>> export({
    Map<String, Uint8List> images = const {},
    BookCoverPicture? cover,
    String language = 'en',
  }) async {
    final out = '${tmp.path}/out.epub';
    await ExportTranslationUsecase(
      repository: TranslationRepository(db: db),
    ).exportAsEpub(
      bookId: 'b',
      outputPath: out,
      images: images,
      cover: cover,
      language: language,
    );
    final zip = ZipDecoder().decodeBytes(File(out).readAsBytesSync());
    final names = [for (final f in zip.files) f.name];
    expect(names.toSet(), hasLength(names.length));
    final files = {
      for (final f in zip.files)
        f.name: utf8.decode(f.content as List<int>, allowMalformed: true),
    };

    // Every page is well-formed, and every id and address in the package is
    // there once and leads to a file.
    for (final MapEntry(:key, :value) in files.entries) {
      if (!key.endsWith('.xhtml')) continue;
      expect(value, isNot(contains('&nbsp;')), reason: key);
      XmlDocument.parse(value);
    }
    final items = XmlDocument.parse(
      files['content.opf']!,
    ).findAllElements('item').toList();
    final ids = [for (final item in items) item.getAttribute('id')!];
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(id, matches(RegExp('^[a-zA-Z_]')));
    }
    for (final item in items) {
      final href = item.getAttribute('href')!;
      expect(href, matches(RegExp(r'^[\x21-\x7E]+$')));
      expect(files, contains(Uri.decodeFull(href)));
    }
    return files;
  }

  test('chapters whose files have like names are all there', () async {
    final names = [
      '第一章.xhtml',
      '第二章.xhtml',
      'a/part1.xhtml',
      'b/Part1.xhtml',
      'nav.xhtml',
      'css.xhtml',
      '1.xhtml',
    ];
    for (final (i, name) in names.indexed) {
      await chapter(i, title: 'C$i', file: name, translation: 'Text $i.');
    }

    final files = await export();
    final pages = [
      for (final MapEntry(:key, :value) in files.entries)
        if (key.startsWith('xhtml/')) value,
    ];
    expect(pages, hasLength(names.length));
    for (final (i, page) in pages.indexed) {
      expect(page, contains('Text $i.'));
    }

    // It can be imported again, titles and all.
    final again = await EpubParser(
      book: await readEpub(File('${tmp.path}/out.epub').readAsBytesSync()),
    ).extractChapters();
    expect(again.map((c) => c.title), containsAllInOrder(['C0', 'C1', 'C6']));
  });

  test('pictures are found from the page, whatever they are called', () async {
    await chapter(
      0,
      title: 'One',
      file: 'Text/deep/c1.xhtml',
      translation: 'A {{IMG:0}} {{IMG:1}} {{IMG:2}} {{IMG:3}}.',
      pictures: [
        '../../Images/挿絵 1.png',
        'beside%20it.png',
        'gone.png',
        'https://example.com/a.png',
      ],
    );

    final files = await export(
      images: {
        'Images/挿絵 1.png': picture(1),
        'Images/挿絵_2.png': picture(2),
        'Text/deep/beside%20it.png': picture(3),
        'Images/cover.png': picture(4),
      },
      cover: BookCoverPicture(
        'picked',
        StoredPicture(picture(5), 'image/png', 'x'),
      ),
    );
    final page = files['xhtml/c1.xhtml']!;
    expect(
      [
        for (final img in XmlDocument.parse(page).findAllElements('img'))
          Uri.decodeFull(img.getAttribute('src')!),
      ],
      ['../Images/挿絵 1.png', '../Text/deep/beside it.png'],
    );
    // The cover chosen doesn't replace the book's own picture of that name.
    expect(files['Images/cover.png'], '\x04');
    expect(files['Images/cover_2.png'], '\x05');
    expect(files['cover.xhtml'], contains('src="Images/cover_2.png"'));
  });

  test('a page says its language, title and marks properly', () async {
    await chapter(
      0,
      file: 'c1.xhtml',
      translation:
          'Un\u00A0mot\x02 ==fort== et [note](n.xhtml#1), '
          '[site](https://example.com).',
    );
    final files = await export(language: 'fr');
    final page = files['xhtml/c1.xhtml']!;

    expect(files['content.opf'], contains('<dc:language>fr</dc:language>'));
    expect(page, contains('<html lang="fr" xml:lang="fr">'));
    expect('<title'.allMatches(page), hasLength(1));
    expect(page, contains('<h1><a href="../toc.xhtml">Chapter 1</a></h1>'));
    expect(page, contains('Un&#160;mot '));
    expect(page, contains('<span class="em-sesame">fort</span> et note, '));
    expect(page, contains('<a href="https://example.com">site</a>'));

    final id = RegExp('urn:uuid:[^<"]+');
    expect(
      id.firstMatch(files['toc.ncx']!)!.group(0),
      id.firstMatch(files['content.opf']!)!.group(0),
    );
  });

  test('a page that is only a picture has no heading', () async {
    await chapter(0, title: 'One', translation: 'Text.');
    await chapter(
      1,
      source: '{{IMG:0}}',
      translation: '{{IMG:0}}',
      pictures: ['a.png'],
    );
    final files = await export(images: {'a.png': picture(1)});
    final page = files['xhtml/chapter_1.xhtml'];
    expect(page, isNotNull);
    expect(page, isNot(contains('<h1>')));
    expect(files['nav.xhtml'], isNot(contains('></a>')));
  });
}
