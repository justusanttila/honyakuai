import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/data/book_image_store.dart';
import 'package:honyakuai/features/books/presentation/book_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

// A 1×1 PNG.
final _png = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

const _pic = 'https://1.mitemin.net/userpageimage/viewimagebig/icode/i1/';

void main() {
  testWidgets('a web novel\'s cover is chosen from its pictures', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
    final tmp = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('cover_widget'),
    ))!;
    final store = BookImageStore(
      db,
      directory: () async => Directory('${tmp.path}/pics'),
      oldWebCache: () async => null,
    );
    await tester.runAsync(() async {
      final series = await db.projectsDao.createProject('S');
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: 'syosetu-n1',
              title: '本',
              language: 'ja',
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
              projectId: Value(series),
              inputStyle: const Value('syosetu_html'),
              sourceUrl: const Value('https://ncode.syosetu.com/n1/'),
              detailsUpdatedAt: Value(DateTime.now()),
            ),
          );
      await store.keepWebPicture('syosetu-n1', _pic, _png);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
          bookImageStoreProvider.overrideWithValue(store),
        ],
        child: const MaterialApp(home: BookScreen(bookId: 'syosetu-n1')),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    await settle();
    expect(find.byType(Image), findsNothing);

    await tester.tap(find.byTooltip('Book options'));
    await settle();
    await tester.tap(find.byKey(const Key('book-settings')));
    await settle();
    // The title is edited over the settings, which then show the new one.
    await tester.tap(find.byKey(const Key('book-title')));
    await settle();
    await tester.enterText(find.byKey(const Key('book-title-field')), 'Named');
    await tester.tap(find.text('Save'));
    await settle();
    expect(
      find.descendant(
        of: find.byKey(const Key('book-title')),
        matching: find.text('Named'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('book-set-cover')));
    await settle();
    expect(find.text('Remove cover'), findsNothing);
    await tester.tap(find.byKey(const Key('cover-pick-stored')));
    await settle();
    expect(find.text('Choose the cover'), findsOneWidget);
    await tester.tap(
      find
          .descendant(of: find.byType(GridView), matching: find.byType(InkWell))
          .first,
    );
    await settle();

    final book = await tester.runAsync(() => db.booksDao.getBook('syosetu-n1'));
    expect(book!.coverPicture, _pic);
    await tester.pageBack();
    await settle();
    expect(find.byKey(const Key('book-cover')), findsOneWidget);
    // Tapping the cover offers to remove it.
    await tester.tap(find.byKey(const Key('book-cover')));
    await settle();
    await tester.tap(find.byKey(const Key('cover-remove')));
    await settle();
    final cleared = await tester.runAsync(
      () => db.booksDao.getBook('syosetu-n1'),
    );
    expect(cleared!.coverPicture, '');

    // Deleting is at the bottom of the settings, and still asks. Nothing
    // syncs, so there is no download to remove.
    await tester.tap(find.byTooltip('Book options'));
    await settle();
    await tester.tap(find.byKey(const Key('book-settings')));
    await settle();
    // The book is stored, so there is no file to look for.
    expect(find.byKey(const Key('book-locate')), findsNothing);
    expect(find.byKey(const Key('book-remove-download')), findsNothing);
    await tester.tap(find.byKey(const Key('book-delete')));
    await settle();
    expect(find.text('Delete "Named"?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();

    // Reading it as is is a switch there.
    await tester.tap(find.byKey(const Key('book-read-as-is')));
    await settle();
    final asIs = await tester.runAsync(() => db.booksDao.getBook('syosetu-n1'));
    expect(asIs!.readAsIs, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() async {
      await db.close();
      await tmp.delete(recursive: true);
    });
  });
}
