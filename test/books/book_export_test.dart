import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/domain/book_export.dart';
import 'package:honyakuai/features/books/presentation/export_dialog.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';
import 'package:honyakuai/features/translation/domain/usecases/export_translation_usecase.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory tmp;
  late AppDatabase db;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('book_export_test');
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
            author: const Value('作者'),
            translatedAuthor: const Value('Author'),
          ),
        );
    Future<void> chapter(int index, List<(String, String, bool)> lines) async {
      final id = await db
          .into(db.chapters)
          .insert(
            ChaptersCompanion.insert(
              bookId: 'b',
              chapterIndex: index,
              title: '第${index + 1}話',
              translatedTitle: 'Chapter ${index + 1}',
              htmlPrefix: '<html><head></head><body>',
              htmlSuffix: '</body></html>',
              imageRefs: '[]',
              sourceHref: 'chapter_$index.xhtml',
            ),
          );
      for (final (i, (source, translation, gap)) in lines.indexed) {
        await db
            .into(db.paragraphs)
            .insert(
              ParagraphsCompanion.insert(
                chapterId: id,
                position: i,
                source: source,
                translation: Value(translation),
                gapBefore: Value(gap),
              ),
            );
      }
    }

    await chapter(0, [
      ('{野中|のなか}が来た。', '*Nonaka* came & went.\n"Hi," he said.', false),
      ('夜。', 'Night.', true),
      ('未訳。', '', false),
    ]);
    await chapter(1, [('朝。', 'Morning.', false)]);
    await chapter(2, [('昼。', '', false)]);
  });
  tearDown(() async {
    await db.close();
    await tmp.delete(recursive: true);
  });

  BookExport export() => BookExport(
    usecase: ExportTranslationUsecase(
      repository: TranslationRepository(db: db),
    ),
    images: BookImageStore(
      db,
      directory: () async => Directory('${tmp.path}/images'),
      oldWebCache: () async => null,
      fetch: (_) async => null,
      sleep: (_) async {},
    ),
  );

  Future<String> text(BookExportFormat format, {Set<int>? chapters}) async {
    final path = '${tmp.path}/out.${format.extension}';
    await export().write(
      bookId: 'b',
      path: path,
      format: format,
      chapters: chapters,
    );
    return File(path).readAsString();
  }

  test('Markdown keeps the marks, scene breaks and untranslated lines, and '
      'leaves out chapters with nothing translated', () async {
    expect(
      await text(BookExportFormat.markdown),
      '# The Book\n\n*Author*\n\n## Chapter 1\n\n'
      '*Nonaka* came & went.\n\n"Hi," he said.\n\n* * *\n\nNight.\n\n未訳。\n\n'
      '## Chapter 2\n\nMorning.\n',
    );
  });

  test('text has no marks, and only the chapters asked for', () async {
    expect(
      await text(BookExportFormat.text, chapters: {0}),
      'The Book\n\nby Author\n\n=== Chapter 1 ===\n\n'
      'Nonaka came & went.\n\n"Hi," he said.\n\n* * *\n\nNight.\n\n未訳。\n',
    );
  });

  Future<Map<String, String>> epub(
    BookExportFormat format, {
    Set<int>? chapters,
  }) async {
    final path = '${tmp.path}/out.epub';
    await export().write(
      bookId: 'b',
      path: path,
      format: format,
      chapters: chapters,
    );
    final zip = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
    return {
      for (final f in zip.files)
        if (f.name.endsWith('.xhtml'))
          f.name.split('/').last: utf8.decode(f.content as List<int>),
    };
  }

  test('an EPUB with the original has each paragraph followed by its '
      'original with readings', () async {
    final page = (await epub(
      BookExportFormat.epubWithOriginal,
    ))['chapter_0.xhtml']!;
    final flat = page.replaceAll('\n', '');
    expect(
      flat,
      matches(
        RegExp(
          'he said\\..*<p class="original" lang="ja" xml:lang="ja">'
          '<ruby>野中<rp>\\(</rp><rt>のなか</rt><rp>\\)</rp></ruby>が来た。</p>'
          '.*Night\\.</p>.*>夜。</p>',
        ),
      ),
    );
    // The line without a translation is there once, in gray.
    expect('未訳。'.allMatches(page), hasLength(1));
    expect(page, contains('<p class="untranslated">未訳。</p>'));
  });

  test('a plain EPUB has no original, and holds the chapters chosen', () async {
    final pages = await epub(BookExportFormat.epub, chapters: {1});
    expect(pages.keys, isNot(contains('chapter_0.xhtml')));
    expect(pages['chapter_1.xhtml'], contains('Morning.'));
    expect(pages['chapter_1.xhtml'], isNot(contains('朝。')));
  });

  testWidgets('the dialog counts the chapters between the numbers typed', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    await tester.runAsync(() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: ExportDialog(bookId: 'b')),
          ),
        ),
      );
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(find.text('All translated (2)'), findsOneWidget);
    expect(find.textContaining('only partly translated'), findsOneWidget);
    await tester.ensureVisible(find.text('Some chapters'));
    await tester.tap(find.text('Some chapters'));
    await tester.pump();
    expect(find.text('2 translated chapters'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('export-from')), '2');
    await tester.pump();
    expect(find.text('1 translated chapter'), findsOneWidget);
    expect(find.textContaining('only partly translated'), findsNothing);

    await tester.enterText(find.byKey(const Key('export-from')), '3');
    await tester.enterText(find.byKey(const Key('export-to')), '9');
    await tester.pump();
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('export-save')),
    );
    expect(button.onPressed, isNull);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(milliseconds: 10));
  });
}
