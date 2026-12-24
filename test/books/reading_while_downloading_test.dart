import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/domain/book_download.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:honyakuai/features/reader/data/reading_places.dart';
import 'package:honyakuai/features/reader/presentation/reader_providers.dart';
import 'package:honyakuai/features/reader/presentation/reader_view.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/texts.dart';

/// A book whose chapters are still coming from the cloud: it opens once the
/// chapter it is read at is here.
void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  late List<int> chapters;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// The chapters are listed; the text comes with [arrive].
  Future<void> open(WidgetTester tester, {int? readAt}) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    await tester.runAsync(() async {
      await db.seedBook('book');
      chapters = [
        for (var i = 0; i < 5; i++)
          await db.seedChapter('book', i, [('文。', 'Text ${i + 1}.')]),
      ];
      await db.customStatement('DELETE FROM paragraphs');
      await db.customStatement('UPDATE books SET download_state = ?', [
        BookDownload.downloading,
      ]);
      if (readAt != null) {
        await db.customStatement('UPDATE books SET reading_place = ?', [
          jsonEncode({
            'chapter': 'c99',
            'block': 0,
            'offset': 0,
            'chapterIndex': readAt,
            'at': 1000,
          }),
        ]);
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(home: BookScreen(bookId: 'book')),
      ),
    );
    await settle(tester);
  }

  Future<void> arrive(WidgetTester tester, int index) async {
    await tester.runAsync(
      () => db
          .into(db.paragraphs)
          .insert(
            ParagraphsCompanion.insert(
              chapterId: chapters[index],
              position: 0,
              source: '文。',
              translation: Value('Text ${index + 1}.'),
            ),
          ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  final read = find.byKey(const Key('book-read'));
  String arrived(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('book-arrived'))).data!;

  testWidgets('the book page offers reading once a chapter came', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const Key('book-cloud')), findsOneWidget);
    expect(read, findsNothing);

    await arrive(tester, 0);
    expect(arrived(tester), startsWith('1 of 5 chapters are here.'));
    expect(read, findsOneWidget);
    await close(tester);
  });

  testWidgets('a book read on another device waits for the chapter it was '
      'left at, so its place is not lost', (tester) async {
    await open(tester, readAt: 3);
    await arrive(tester, 0);
    expect(arrived(tester), '1 of 5 chapters are here.');
    expect(read, findsNothing);

    await arrive(tester, 3);
    expect(read, findsOneWidget);
    await close(tester);
  });

  testWidgets('a chapter on its way has a page that says so, and shows in '
      'its place when it comes', (tester) async {
    await open(tester);
    await arrive(tester, 0);
    await tester.tap(read);
    await settle(tester);
    expect(find.byType(ReaderView), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);
    expect(find.byKey(const Key('reader-downloading')), findsOneWidget);
    expect(find.text('Chapter 2 is still downloading.'), findsOneWidget);

    await arrive(tester, 1);
    expect(find.byKey(const Key('reader-downloading')), findsNothing);
    final position = ProviderScope.containerOf(
      tester.element(find.byType(ReaderView)),
    ).read(readerPositionProvider('book'));
    expect(position?.chapterKey, 'c${chapters[1]}');
    await close(tester);
    await tester.runAsync(() => ReadingPlaces(db, prefs).flush('book'));
  });
}
