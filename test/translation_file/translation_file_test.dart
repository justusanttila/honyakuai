import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/presentation/app_snack_bar.dart';
import 'package:honyakuai/core/navigation/top_page.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/presentation/export_dialog.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/review/domain/translation_issue.dart';
import 'package:honyakuai/features/translation/presentation/providers/translation_state_provider.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/features/translation_file/domain/translation_file.dart';
import 'package:honyakuai/features/translation_file/domain/translation_file_export.dart';
import 'package:honyakuai/features/translation_file/domain/translation_file_import.dart';
import 'package:honyakuai/features/translation_file/presentation/translation_file_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

void main() {
  late Directory tmp;
  late AppDatabase from;
  late AppDatabase to;
  late BookImageStore fromImages;
  late BookImageStore toImages;

  BookImageStore store(AppDatabase db, String name) => BookImageStore(
    db,
    directory: () async => Directory('${tmp.path}/$name'),
    oldWebCache: () async => null,
    fetch: (_) async => null,
    sleep: (_) async {},
  );

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tmp = await Directory.systemTemp.createTemp('translation_file');
    from = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    to = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    fromImages = store(from, 'from');
    toImages = store(to, 'to');
  });
  tearDown(() async {
    await from.close();
    await to.close();
    await tmp.delete(recursive: true);
  });

  /// Stores the book "b" with [chapters] in a series with [terms].
  Future<int> seed(
    AppDatabase db,
    List<List<Line>> chapters, {
    Map<String, String> terms = const {},
    String? english,
  }) async {
    final project = await db.projectsDao.createProject('Saga');
    await db.seedBook('b', title: '本', projectId: project);
    if (english != null) {
      await db.booksDao.setTranslatedTitle('b', english);
    }
    for (final (i, lines) in chapters.indexed) {
      await db.seedChapter('b', i, lines);
    }
    await db.glossaryDao.batchInsertEntries([
      for (final MapEntry(:key, :value) in terms.entries)
        GlossaryEntriesCompanion.insert(
          term: key,
          preferredEn: value,
          aliases: const [],
          updatedAt: DateTime(2026),
          projectId: Value(project),
        ),
    ]);
    return project;
  }

  Future<TranslationFile> exported() async {
    final file = await translationFileOf(
      from,
      fromImages,
      'b',
      targetLanguage: 'en',
    );
    final path = '${tmp.path}/book.honyaku';
    await file.write(path);
    return TranslationFile.read(path);
  }

  TranslationFileImport import() => TranslationFileImport(to, toImages);

  test('a book goes to another device whole', () async {
    final project = await seed(from, const [], terms: {'野中': 'Nonaka'});
    await from.projectsDao.setHonorifics(project, 'keep');
    await from.seedChapter(
      'b',
      0,
      [
        ('{野中|のなか}が', 'Nonaka came.'),
        ('来た。', null),
        ('夜。', 'Night.'),
        ('{{IMG:0}}', null),
      ],
      translatedTitle: 'One',
      imageRefs: '["Images/a.png"]',
      joined: {2},
      gaps: {3},
      issues: const [
        TranslationIssue(
          code: 'x',
          severity: IssueSeverity.warning,
          message: 'Look',
          alias: 'c1.3',
        ),
      ],
    );
    await from.seedChapter('b', 1, [('朝。', null)]);
    final lines = await from.paragraphsDao.rowsOf(1);
    await from.summariesDao.setLine(lines[2].id, 'Night falls.');
    await (from.update(from.books)).write(
      const BooksCompanion(
        translatedTitle: Value('The Book'),
        synopsis: Value('あらすじ'),
        tags: Value('["恋愛"]'),
        translatedTags: Value('["Romance"]'),
        coverPicture: Value('Images/a.png'),
        readingPlace: Value('{"at":1}'),
      ),
    );
    final png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 1, 2, 3]);
    await fromImages.addRows(
      await fromImages.keepFilePictures('b', [
        FilePicture(path: 'Images/a.png', mediaType: 'image/png', bytes: png),
      ]),
    );

    final book = await import().create(await exported());
    expect(book.id, 'b');
    expect(book.translatedTitle, 'The Book');
    expect(book.tags, '["恋愛"]');
    expect(book.coverPicture, 'Images/a.png');
    // Where the sender was reading is theirs.
    expect(book.readingPlace, isNull);
    final series = (await to.projectsDao.getProject(book.projectId!))!;
    expect(series.name, 'Saga');
    expect(series.honorifics, 'keep');
    expect((await toImages.allOf('b'))['Images/a.png'], png);

    final chapters = await to.chaptersDao.getChaptersByBook('b');
    expect(chapters.map((c) => c.translatedTitle), ['One', '']);
    final a = await from.paragraphsDao.rowsOf(1);
    final b = await to.paragraphsDao.rowsOf(chapters.first.id);
    expect(
      [for (final r in b) (r.source, r.translation, r.joined, r.gapBefore)],
      [for (final r in a) (r.source, r.translation, r.joined, r.gapBefore)],
    );
    expect(
      (await to.paragraphsDao.notesOf(chapters.first.id)).single.message,
      'Look',
    );
    expect((await to.summariesDao.linesOf('b')).single.text, 'Night falls.');
    expect(
      (await to.glossaryDao.getProjectUserEntries(series.id)).single.term,
      '野中',
    );
    // Importing it again has nothing to add.
    expect((await import().preview(await exported())).isEmpty, isTrue);
  });

  test(
    'a book already here gets what it lacks, paragraph by paragraph',
    () async {
      await seed(
        from,
        [
          [('一。', 'File one.'), ('二。', 'File two.'), ('三。', 'File three.')],
          [('四。', 'File four.')],
        ],
        terms: {'野中': 'Nonaka', '剣': 'blade'},
        english: 'File title',
      );
      await seed(
        to,
        [
          // The author has rewritten the third line since.
          [('一。', 'My one.'), ('二。', null), ('三、改。', null)],
        ],
        terms: {'剣': 'sword'},
      );
      final file = await exported();
      final preview = await import().preview(file);
      expect(preview.newChapters, 1);
      expect(preview.fills, 1);
      expect(preview.differing, 1);
      expect(preview.differingChapters, 1);
      expect(preview.changedLines, ['Chapter 1: 三。']);
      expect(preview.newTerms, 1);
      expect(preview.differingTerms, 1);
      expect(preview.newTitles, 1);

      await import().merge(file, MergeChoice.keep);
      expect(await to.translationsOf('b', 0), ['My one.', '', '']);
      expect(await to.translationsOf('b', 1), ['File four.']);

      await import().merge(file, MergeChoice.fill);
      expect(await to.translationsOf('b', 0), ['My one.', 'File two.', '']);

      await import().merge(file, MergeChoice.file);
      expect(await to.translationsOf('b', 0), ['File one.', 'File two.', '']);
      final book = (await to.booksDao.getBook('b'))!;
      expect(book.translatedTitle, 'File title');
      final terms = {
        for (final t in await to.glossaryDao.getProjectUserEntries(
          book.projectId,
        ))
          t.term: t.preferredEn,
      };
      expect(terms, {'野中': 'Nonaka', '剣': 'sword'});
    },
  );

  test('lines joined on one side only are taken together', () async {
    final a = await from.projectsDao.createProject('Saga');
    await from.seedBook('b', projectId: a);
    await from.seedChapter(
      'b',
      0,
      [('一', 'One and two.'), ('二。', null), ('三。', 'Three.')],
      joined: {2},
    );
    await seed(to, [
      [('一', null), ('二。', null), ('三。', null)],
    ]);
    final file = await exported();
    expect((await import().preview(file)).fills, 2);
    await import().merge(file, MergeChoice.fill);
    final rows = await to.paragraphsDao.rowsOf(1);
    expect(rows.map((r) => r.joined), [false, true, false]);
    expect(rows.map((r) => r.translation), ['One and two.', '', 'Three.']);

    // The other way round: joined here, apart in the file.
    await to.paragraphsDao.saveJoined({rows[1].id: false, rows[2].id: true});
    await to.paragraphsDao.saveTranslations({
      for (final row in rows) row.id: '',
      rows[0].id: 'One.',
    });
    final preview = await import().preview(file);
    expect(preview.differing, 1);
    await import().merge(file, MergeChoice.file);
    expect(await to.translationsOf('b', 0), ['One and two.', '', 'Three.']);
  });

  test('a synced novel without its untranslated Japanese gets it from the '
      'file', () async {
    await seed(from, [
      [('一。', 'One.'), ('二。', 'Two.'), ('三。', null)],
    ]);
    final project = await to.projectsDao.createProject('Saga');
    await to.seedBook('b', projectId: project);
    final chapter = await to.seedChapter('b', 0, [('二。', 'Mine.')]);
    await (to.update(
      to.chapters,
    )).write(const ChaptersCompanion(paragraphCount: Value(3)));
    final file = await exported();
    final preview = await import().preview(file);
    expect((preview.fills, preview.differing), (1, 1));
    await import().merge(file, MergeChoice.fill);
    final rows = await to.paragraphsDao.rowsOf(chapter);
    expect(rows.map((r) => r.source), ['一。', '二。', '三。']);
    expect(rows.map((r) => r.translation), ['One.', 'Mine.', '']);
  });

  test('web novel chapters pair up by their page, and earlier ones are left '
      'out', () async {
    Future<void> novel(AppDatabase db, List<int> episodes) async {
      final project = await db.projectsDao.createProject('N');
      await db.seedBook('b', projectId: project);
      for (final (i, n) in episodes.indexed) {
        await db.seedChapter('b', i, [
          ('$n。', db == from ? 'File $n.' : null),
        ], sourceUrl: 'https://ncode.syosetu.com/n1111aa/$n/');
      }
    }

    await novel(from, [1, 2, 3, 4]);
    // Imported from its second chapter.
    await novel(to, [2, 3]);
    final file = await exported();
    final preview = await import().preview(file);
    expect(preview.newChapters, 1);
    expect(preview.unplacedChapters, hasLength(1));
    await import().merge(file, MergeChoice.fill);
    expect(
      [for (var i = 0; i < 3; i++) ...await to.translationsOf('b', i)],
      ['File 2.', 'File 3.', 'File 4.'],
    );
  });

  test('says what is wrong with a file it can\'t read', () {
    List<int> zip(Object json) {
      final bytes = utf8.encode(jsonEncode(json));
      return ZipEncoder().encode(
        Archive()..addFile(ArchiveFile('book.json', bytes.length, bytes)),
      )!;
    }

    Matcher says(String text) => throwsA(
      isA<TranslationFileException>().having(
        (e) => e.message,
        'text',
        contains(text),
      ),
    );
    expect(() => TranslationFile.decode([1, 2, 3]), says('can\'t be read'));
    expect(
      () => TranslationFile.decode(zip({'format': 'other'})),
      says('not a HonyakuAI'),
    );
    expect(
      () => TranslationFile.decode(
        zip({'format': TranslationFile.format, 'version': 99}),
      ),
      says('newer HonyakuAI'),
    );
    expect(
      () => TranslationFile.decode(
        zip({'format': TranslationFile.format, 'version': 1, 'id': 'b'}),
      ),
      says('can\'t be read'),
    );
  });

  test('version 1 stays readable', () {
    // Written out, not made by the code: a file someone has.
    final bytes = utf8.encode(
      jsonEncode({
        'format': 'honyaku-translation',
        'version': 1,
        'id': 'syosetu-n1111aa',
        'target_language': 'en',
        'book': {'title': '本', 'language': 'ja', 'translated_title': 'Book'},
        'series': {'name': 'Saga'},
        'glossary': [
          {'term': '剣', 'translation': 'sword'},
        ],
        'chapters': [
          {
            'index': 0,
            'title': '一',
            'html_prefix': '',
            'html_suffix': '',
            'source_href': '',
            'image_refs': '[]',
            'line_count': 2,
            'lines': [
              {'at': 0, 's': '朝。', 't': 'Morning.'},
              {'at': 1, 's': '夜。', 'gap': true},
            ],
          },
        ],
        'pictures': <Object>[],
      }),
    );
    final file = TranslationFile.decode(
      ZipEncoder().encode(
        Archive()..addFile(ArchiveFile('book.json', bytes.length, bytes)),
      )!,
    );
    expect(file.title, 'Book');
    expect(file.glossary.single.translation, 'sword');
    expect(file.chapters.single.isComplete, isTrue);
    expect(file.chapters.single.lines.last.gap, isTrue);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('importing over a book here asks, and does what is chosen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.runAsync(() async {
      await seed(from, [
        [('一。', 'File one.'), ('二。', 'File two.')],
      ]);
      await seed(to, [
        [('一。', 'My one.'), ('二。', null)],
      ]);
      await exported();
    });
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(to),
        sharedPreferencesProvider.overrideWithValue(prefs),
        bookImageStoreProvider.overrideWithValue(toImages),
      ],
    );
    late BuildContext context;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: Builder(
            builder: (c) {
              context = c;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    final done = importTranslationFile(
      Navigator.of(context),
      container,
      Snacks.of(context),
      '${tmp.path}/book.honyaku',
    );
    await settle(tester);
    expect(find.text('1 paragraph you haven\'t translated'), findsOneWidget);
    expect(
      find.text('1 paragraph translated differently, in 1 chapter'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('merge-file')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('merge-import')));
    await settle(tester);
    await tester.runAsync(() => done.timeout(const Duration(seconds: 5)));
    expect(await tester.runAsync(() => to.translationsOf('b', 0)), [
      'File one.',
      'File two.',
    ]);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets(
    'a run that began while the question was open keeps the file out',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      await tester.runAsync(() async {
        await seed(from, [
          [('一。', 'File one.'), ('二。', 'File two.')],
        ]);
        await seed(to, [
          [('一。', 'My one.'), ('二。', null)],
        ]);
        await exported();
      });
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(to),
          sharedPreferencesProvider.overrideWithValue(prefs),
          bookImageStoreProvider.overrideWithValue(toImages),
        ],
      );
      late BuildContext context;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: appNavigatorKey,
            home: Builder(
              builder: (c) {
                context = c;
                return const Scaffold();
              },
            ),
          ),
        ),
      );
      final done = importTranslationFile(
        Navigator.of(context),
        container,
        Snacks.of(context),
        '${tmp.path}/book.honyaku',
      );
      await settle(tester);
      container.read(activeRunProvider.notifier).state = ActiveRun(
        bookId: 'b',
        epubPath: '',
      );
      await tester.tap(find.byKey(const Key('merge-file')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('merge-import')));
      await settle(tester);
      await tester.runAsync(() => done.timeout(const Duration(seconds: 5)));
      expect(await tester.runAsync(() => to.translationsOf('b', 0)), [
        'My one.',
        '',
      ]);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(seconds: 10));
    },
  );

  testWidgets('export names the chapters whose original can\'t be had', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await tester.runAsync(() async {
      await seed(from, [
        [('一。', 'One.')],
        [('二。', 'Two.')],
      ]);
      await (from.update(from.books)).write(
        const BooksCompanion(
          sourceUrl: Value('https://ncode.syosetu.com/n1111aa/'),
          inputStyle: Value('syosetu_html'),
        ),
      );
      await (from.update(from.chapters)..where((c) => c.chapterIndex.equals(1)))
          .write(const ChaptersCompanion(paragraphCount: Value(5)));
    });
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(from),
        sharedPreferencesProvider.overrideWithValue(prefs),
        bookImageStoreProvider.overrideWithValue(fromImages),
        syosetuImporterFactoryProvider.overrideWithValue(
          () async => SyosetuImporter(
            fetch: (_) async => const SyosetuResponse(404, ''),
            workDir: tmp,
            sleep: (_) async {},
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: ExportDialog(bookId: 'b')),
        ),
      ),
    );
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('export-translationFile')));
    await tester.tap(find.byKey(const Key('export-translationFile')));
    await tester.pump();
    expect(find.text('Some chapters'), findsNothing);
    await tester.tap(find.byKey(const Key('export-save')));
    await settle(tester);
    expect(find.textContaining('The original of chapter 2'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byKey(const Key('export-without')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 10));
  });
}
