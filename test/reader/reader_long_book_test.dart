import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/reader/domain/reader_document.dart';
import 'package:honyakuai/features/reader/presentation/book_search.dart';
import 'package:honyakuai/features/reader/presentation/reader_providers.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// A chapter long enough for a few pages.
List<Line> _lines(int chapter) => [
  for (var i = 1; i <= 24; i++)
    ('文$i。', 'Chapter $chapter line $i, which goes on to fill the page.'),
];

void main() {
  group('in a book of thirty chapters', () {
    late AppDatabase db;
    late ProviderContainer container;

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      SharedPreferences.setMockInitialValues({});
      late SharedPreferences prefs;
      await tester.runAsync(() async {
        prefs = await SharedPreferences.getInstance();
        await db.seedBook('book');
        for (var c = 0; c < 30; c++) {
          await db.seedChapter('book', c, _lines(c + 1), title: '第${c + 1}章');
        }
      });
      container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(home: ReaderView.screen('book')),
        ),
      );
      await settle(tester);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
      container.dispose();
      await tester.pump(Duration.zero);
      await tester.runAsync(db.close);
    }

    /// The numbers of the chapters whose text is loaded.
    List<int> loaded() => [
      for (final chapter
          in container.read(readerBookProvider('book')).value!.chapters)
        // ignore: deprecated_member_use
        if (container.exists(
          readerChapterProvider((
            bookId: 'book',
            chapterId: chapterIdOfKey(chapter.key)!,
          )),
        ))
          chapter.number!,
    ];

    Key? pages(WidgetTester tester) => tester.widget(find.byType(PageView)).key;

    testWidgets('only the chapters around the reader are loaded', (
      tester,
    ) async {
      await open(tester);
      expect(find.textContaining('Chapter 1 line 1,'), findsOneWidget);
      expect(loaded(), [1, 2]);

      // From Contents to the middle: the first ones are let go.
      await tester.tapAt(const Offset(200, 320));
      await settle(tester);
      await tester.tap(find.byTooltip('Contents'));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('reader-contents-19')),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const ValueKey('reader-contents-19')));
      await settle(tester);
      expect(find.textContaining('Chapter 20 line 1,'), findsOneWidget);
      expect(loaded(), containsAll([19, 20, 21]));
      expect(loaded().length, lessThan(8));
      await close(tester);
    });

    testWidgets('a paragraph saved here shows, and one saved far away does '
        'not touch the page', (tester) async {
      await open(tester);
      final book = container.read(readerBookProvider('book')).value;
      final before = pages(tester);
      Future<void> change(int chapter, String text) async {
        await tester.runAsync(
          () => db.customUpdate(
            'UPDATE paragraphs SET translation = ? WHERE position = 0 AND '
            'chapter_id = (SELECT id FROM chapters WHERE chapter_index = ?)',
            variables: [Variable.withString(text), Variable.withInt(chapter)],
            updates: {db.paragraphs},
          ),
        );
        await settle(tester);
      }

      await change(25, 'Far away.');
      expect(pages(tester), before);
      expect(container.read(readerBookProvider('book')).value, same(book));
      await change(0, 'Right here.');
      expect(find.textContaining('Right here.'), findsOneWidget);
      expect(container.read(readerBookProvider('book')).value, same(book));
      await close(tester);
    });

    testWidgets('chapters loaded into the book leave the page alone', (
      tester,
    ) async {
      await open(tester);
      final before = pages(tester);
      for (var c = 30; c < 33; c++) {
        unawaited(db.seedChapter('book', c, [('新。', null)], title: '新$c'));
        await settle(tester);
        final last = container
            .read(readerBookProvider('book'))
            .value!
            .chapters
            .last;
        expect(last.missing, hasLength(c - 29));
        expect(pages(tester), before);
      }
      await close(tester);
    });
  });

  group('BookSearch', () {
    // "x" is in every tenth of 200 chapters, twice.
    late Map<String, String> text;
    late ReaderBook book;
    late BookPlace? place;
    late List<String> read;
    late int shown;
    late BookSearch search;

    ReaderChapter listed(int n) =>
        ReaderChapter.unread(key: 'c$n', title: '', number: n);

    setUp(() {
      text = {
        for (var n = 1; n <= 200; n++) 'c$n': n % 10 == 0 ? 'one x two x' : '-',
      };
      book = ReaderBook(
        title: '',
        chapters: [for (var n = 1; n <= 200; n++) listed(n)],
      );
      place = (chapter: 'c95', block: 0, offset: 0);
      read = [];
      shown = 0;
      search = BookSearch(
        book: () => book,
        place: () => place,
        count: (chapters, query) async => [
          for (final c in chapters) query.allMatches(text[c.key]!).length,
        ],
        load: (chapter) async {
          read.add(chapter.key);
          return ReaderChapter(
            key: chapter.key,
            title: '',
            blocks: [ReaderTextBlock(StyledText.plain(text[chapter.key]!))],
          );
        },
        show: () => shown++,
      )..open();
    });
    tearDown(() => search.dispose());

    String at() {
      final match = search.current;
      final where = match == null
          ? '-'
          : '${(match.id as (String, int)).$1}+${match.start}';
      return '$where ${search.currentIndex + 1}/${search.matches.length}';
    }

    Future<void> found() =>
        Future<void>.delayed(const Duration(milliseconds: 20));

    test('goes to the first match from the reader on, and steps through '
        'the others chapter by chapter', () async {
      search.search('x');
      expect(search.pattern, isNull, reason: 'nothing found yet');
      await found();
      expect(at(), 'c100+4 19/40');
      expect(shown, 1);
      expect(read, ['c100'], reason: 'the rest is only counted');
      search
        ..previous()
        ..previous();
      await found();
      expect(at(), 'c90+4 17/40');
      place = (chapter: 'c199', block: 0, offset: 0);
      search.search('');
      search.search('x');
      await found();
      expect(at(), 'c200+4 39/40');
      search
        ..next()
        ..next();
      await found();
      expect(at(), 'c10+4 1/40');
      search.previous();
      await found();
      expect(at(), 'c200+10 40/40');
    });

    test(
      'goes to the last match when there is none after the reader',
      () async {
        place = (chapter: 'c200', block: 0, offset: 11);
        search.search('x');
        await found();
        expect(at(), 'c200+10 40/40');
      },
    );

    test('a newer search ends the one before', () async {
      search
        ..search('x')
        ..search('two');
      await found();
      expect(at(), 'c100+6 10/20');
      search.search('nowhere');
      await found();
      expect(at(), '- 0/0');
      expect(search.pattern, isNotNull);
    });

    test('stays at its match when the book changes', () async {
      search.search('x');
      await found();
      text['c10'] = '-';
      text['c100'] = 'x and one x';
      search.setTexts();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(at(), 'c100+10 18/38');
      expect(shown, 1);
    });
  });
}
