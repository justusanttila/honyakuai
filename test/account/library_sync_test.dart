import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:anttila_updater/anttila_updater.dart' show Distribution;
import 'package:encrypted_sync/billing/store_checkout.dart';
import 'package:encrypted_sync/testing/fake_store.dart';
import 'package:encrypted_sync/cloud/cloud_types.dart';
import 'package:encrypted_sync/testing/fake_cloud.dart';
import 'package:encrypted_sync/testing/fake_keys.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/core/utils/book_id.dart';
import 'package:honyakuai/features/account/domain/library_names.dart';
import 'package:honyakuai/features/account/domain/library_sync.dart';
import 'package:honyakuai/features/account/domain/old_book_log.dart';
import 'package:honyakuai/features/paragraphs/data/batch_upgrade.dart';
import 'package:honyakuai/features/paragraphs/data/chapter_texts.dart';
import 'package:honyakuai/features/paragraphs/domain/source_lines.dart';
import 'package:drift_row_sync/drift_row_sync.dart';
import 'package:encrypted_sync/crypto/encrypted_cloud.dart';
import 'package:honyakuai/features/account/presentation/account_card.dart';
import 'package:honyakuai/features/books/domain/book_download.dart';
import 'package:honyakuai/features/books/domain/book_structure.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/web_novel_source_refill.dart';
import 'package:honyakuai/features/projects/domain/project_library.dart';
import 'package:honyakuai/features/translation/data/repositories/translation_repository.dart';

import '../helpers/texts.dart';
import '../helpers/tiny_epub.dart';
import 'library_device.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  late FakeServer server;
  late FakeKeyServer keyServer;
  late Directory tmp;
  late File epub;

  setUp(() async {
    BookPaths.clear();
    server = FakeServer();
    keyServer = FakeKeyServer();
    tmp = await Directory.systemTemp.createTemp('library_sync_test');
    epub = await writeTinyEpub('${tmp.path}/tiny.epub');
  });
  tearDown(() => tmp.delete(recursive: true));

  Future<LibraryDevice> device(String name) async {
    final device = LibraryDevice(name, server, keyServer, tmp);
    addTearDown(device.dispose);
    return device;
  }

  test('signed out, nothing is recorded or sent', () async {
    final laptop = await device('laptop');
    await laptop.importBook(epub);
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.signedOut);
    expect(await laptop.recording(), isFalse);
    expect(server.scripts, isEmpty);
  });

  test('once stopped, as its library closes, no round runs; a deleted '
      'account gives its books to the signed-out ones', () async {
    final laptop = await device('laptop');
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.synced);
    final id = laptop.sync.account!.id;

    await laptop.sync.stop();
    await laptop.importBook(epub);
    await laptop.sync.syncNow();
    expect(server.scripts, hasLength(1), reason: 'the book stays here');

    await laptop.sync.deleteAccount();
    expect(laptop.deletedHere, [id]);
  });

  test('a book, its pictures and series reach a second device once the '
      'recovery code unlocks it; the server sees no names', () async {
    final laptop = await device('laptop');
    final book = await laptop.importBook(epub);
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(
      laptop.sync.status,
      LibrarySyncStatus.synced,
      reason: '${laptop.sync.error}',
    );
    final code = laptop.keys.keptRecoveryCode!;

    // The library and the book are scripts; nothing on the server names
    // the book or the picture.
    expect(server.scripts, hasLength(2));
    for (final script in server.scripts.values) {
      expect(script.id, isNot(contains(book.id)));
      expect(script.title, isNot(contains(book.id)));
    }
    final files = server.files.values.expand((f) => f.entries).toList();
    expect(files, hasLength(1), reason: 'the one picture, sent once');
    final picture = await laptop.db
        .customSelect('SELECT sha256 FROM book_images')
        .getSingle();
    final hash = picture.read<String>('sha256');
    expect(files.single.key, isNot(hash));

    final phone = await device('phone');
    await phone.signIn();
    await phone.sync.syncNow();
    expect(phone.sync.status, LibrarySyncStatus.locked);
    expect(await phone.keys.recover(code), isTrue);

    final pulled = <Set<String>>[];
    phone.sync.pulled.listen(pulled.add);
    await phone.sync.syncNow();
    expect(
      phone.sync.status,
      LibrarySyncStatus.synced,
      reason: '${phone.sync.error}',
    );
    // The library lists the book; its content stays in the cloud until
    // the book is opened.
    expect(await phone.titles(), await laptop.titles());
    expect(await phone.count('SELECT count(*) FROM paragraphs'), 0);
    expect(await phone.sync.isDownloaded(book.id), isFalse);
    expect(await phone.downloadState(book.id), BookDownload.cloud);

    await phone.sync.download(book.id);
    expect(await phone.sync.isDownloaded(book.id), isTrue);
    expect(
      await phone.count('SELECT count(*) FROM paragraphs'),
      await laptop.count('SELECT count(*) FROM paragraphs'),
    );
    expect(await phone.pictures.bytesOfHash(hash), isNotNull);
    expect(
      await phone.pictures.bytesOfHash(hash),
      await laptop.pictures.bytesOfHash(hash),
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      pulled.expand((s) => s),
      containsAll([book.id, LibrarySync.picturesArrived]),
    );

    // Another round sends nothing again.
    final before = server.commitCalls;
    await phone.sync.syncNow();
    await laptop.sync.syncNow();
    expect(server.commitCalls, before);
    expect(server.files.values.expand((f) => f.entries), hasLength(1));
  });

  test(
    'the same book on two devices before either synced comes together',
    () async {
      final laptop = await device('laptop');
      final phone = await device('phone');
      final book = await laptop.importBook(epub);
      await phone.importBook(epub);
      await laptop.signIn();
      await laptop.sync.syncNow();
      final code = laptop.keys.keptRecoveryCode!;
      await phone.signIn();
      await phone.sync.syncNow();
      await phone.keys.recover(code);
      await phone.sync.syncNow();
      expect(
        phone.sync.status,
        LibrarySyncStatus.synced,
        reason: '${phone.sync.error}',
      );
      await laptop.sync.syncNow();
      expect(
        laptop.sync.status,
        LibrarySyncStatus.synced,
        reason: '${laptop.sync.error}',
      );
      for (final d in [laptop, phone]) {
        expect(
          await d.count("SELECT count(*) FROM books WHERE id = '${book.id}'"),
          1,
        );
        expect(
          await d.count('SELECT count(*) FROM chapters'),
          await laptop.count('SELECT count(*) FROM chapters'),
        );
      }
    },
  );

  group('a long book', () {
    late LibraryDevice laptop;

    /// A book of [chapters] chapters of ten lines, in the cloud.
    Future<void> send(int chapters) async {
      laptop = await device('laptop');
      await laptop.db.seedBook(
        'file-long',
        projectId: await laptop.db.projectsDao.createProject('Saga'),
      );
      for (var i = 0; i < chapters; i++) {
        await laptop.db.seedChapter('file-long', i, [
          for (var line = 0; line < 10; line++) ('文$line。', 'Line $i/$line.'),
        ]);
      }
      await laptop.signIn();
      await laptop.sync.syncNow();
    }

    /// The chapters of the book with text, and whether each is whole.
    Future<Map<int, bool>> here(LibraryDevice device) async => {
      for (final row
          in await device.db
              .customSelect(
                'SELECT c.chapter_index AS i, count(*) AS n FROM paragraphs p '
                'JOIN chapters c ON c.id = p.chapter_id GROUP BY c.id',
              )
              .get())
        row.read<int>('i'): row.read<int>('n') == 10,
    };

    test('downloads from the chapter it is read at, can be read meanwhile, '
        'and a chapter waited for comes next', () async {
      await send(100);
      var asked = 0;
      late final LibraryDevice phone;
      final states = <Map<int, bool>>[];
      phone = LibraryDevice(
        'phone',
        server,
        keyServer,
        tmp,
        readingAt: (db, bookId) async {
          expect(bookId, 'file-long');
          states.add(await here(phone));
          if (++asked == 2) phone.sync.waitFor(bookId, 5);
          return 60;
        },
      );
      addTearDown(phone.dispose);
      await phone.join(laptop.keys.keptRecoveryCode!);
      await phone.sync.download('file-long');

      expect(states.length, greaterThan(1));
      expect(states[0], isEmpty);
      expect(states[1].keys, containsAll([60, 61, 62]));
      expect(states[1].keys, isNot(contains(5)));
      for (final state in states) {
        expect(state.values, everyElement(isTrue), reason: 'whole chapters');
      }
      expect(await phone.count('SELECT count(*) FROM paragraphs'), 1000);
      expect(await phone.downloadState('file-long'), isNull);
    });

    test('one asked for while a round runs is not taken for downloaded '
        'before it came', () async {
      await send(3);
      final phone = await device('phone');
      await phone.join(laptop.keys.keptRecoveryCode!);
      phone.sync.requestSync();
      // While the round is on its way, whatever it is doing.
      final seen = <String?>{};
      final asking = phone.sync.download('file-long');
      phone.sync.pulled.listen((_) async {
        if (await phone.downloadState('file-long') == null) {
          seen.add('${await phone.count('SELECT count(*) FROM paragraphs')}');
        }
      });
      await asking;
      await Future<void>.delayed(Duration.zero);
      expect(seen.difference({'30'}), isEmpty);
      expect(await phone.count('SELECT count(*) FROM paragraphs'), 30);
    });

    test('a round that only deletes tells which book it was in', () async {
      await send(3);
      final phone = await device('phone');
      await phone.join(laptop.keys.keptRecoveryCode!);
      await phone.sync.download('file-long');
      await laptop.db.customStatement(
        'DELETE FROM paragraphs WHERE position = 9',
      );
      await laptop.sync.syncNow();

      final pulled = <String>{};
      final listening = phone.sync.pulled.listen(pulled.addAll);
      await phone.sync.syncNow();
      await Future<void>.delayed(Duration.zero);
      await listening.cancel();
      expect(pulled, contains('file-long'));
    });
  });

  test('Remove download frees the device and leaves the book in the cloud; '
      'deleting the book deletes it in the cloud', () async {
    final laptop = await device('laptop');
    final book = await laptop.importBook(epub);
    await laptop.signIn();
    await laptop.sync.syncNow();
    final phone = await device('phone');
    await phone.join(laptop.keys.keptRecoveryCode!);
    await phone.sync.download(book.id);
    expect(
      await phone.count('SELECT count(*) FROM paragraphs'),
      greaterThan(0),
    );

    await phone.sync.removeDownload(book.id);
    expect(await phone.count('SELECT count(*) FROM paragraphs'), 0);
    expect(await phone.count('SELECT count(*) FROM chapters'), 0);
    expect(await phone.downloadState(book.id), BookDownload.cloud);
    expect(await phone.titles(), await laptop.titles());
    final bookScript = await LibraryNames(
      phone.keys,
      phone.auth.account!.id,
    ).scriptOf(book.id);
    expect(server.scripts[bookScript]!.archiveRequestedAt, isNotNull);
    expect(server.scripts[bookScript]!.deleted, isFalse);

    // Nothing of the removal reaches the laptop.
    await phone.sync.syncNow();
    await laptop.sync.syncNow();
    expect(
      await laptop.count('SELECT count(*) FROM paragraphs'),
      greaterThan(0),
    );

    // Opening it again brings it back.
    await phone.sync.download(book.id);
    expect(
      await phone.count('SELECT count(*) FROM paragraphs'),
      await laptop.count('SELECT count(*) FROM paragraphs'),
    );

    // Deleting the book on the laptop deletes its log in the cloud and the
    // book on the phone.
    await ProjectLibrary(laptop.db).deleteBook(book.id);
    await laptop.sync.syncNow();
    expect(server.scripts[bookScript]!.deleted, isTrue);
    await phone.sync.syncNow();
    expect(await phone.titles(), isEmpty);
  });

  test('a web novel\'s Japanese stays on the device and another device '
      'downloads it from the site again', () async {
    final laptop = await device('laptop');
    final novelDir = Directory('${tmp.path}/laptop/syosetu')
      ..createSync(recursive: true);
    final file = File('${novelDir.path}/n0001aa.html')
      ..writeAsStringSync(_novelHtml);
    final project = await laptop.db.projectsDao.createProject('Novel');
    final book = await ProjectLibrary(
      laptop.db,
    ).addOrOpen(projectId: project, path: file.path);
    expect(book.id, 'syosetu-n0001aa');
    await BookStructure(
      repository: TranslationRepository(db: laptop.db),
      images: laptop.pictures,
    ).storeFromFile(bookId: book.id, path: file.path);
    // A translated line goes with its original, whatever the site does.
    final chapter = (await laptop.db.chapterTexts(book.id)).first;
    await laptop.db.paragraphsDao.saveTranslations({
      chapter.paragraphs[1].id: 'The second line.',
    });
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.synced);

    final phone = await device('phone');
    await phone.join(laptop.keys.keptRecoveryCode!);
    await phone.sync.download(book.id);
    Future<List<String>> texts(LibraryDevice d) async => [
      for (final chapter in await d.db.chapterTexts(book.id))
        for (final p in chapter.paragraphs)
          '${p.alias} ${p.source}=${p.translation ?? ''}',
    ];
    final laptopTexts = await texts(laptop);
    expect(laptopTexts, [
      'c1.1 第一話の本文。=',
      'c1.2 二行目。=The second line.',
      'c2.1 第二話の本文。=',
    ]);
    expect(await texts(phone), ['c1.2 二行目。=The second line.']);

    // Only the pages of the chapters that lack some of it are asked for.
    final pages = _novelHtml.split('<article').skip(1).toList();
    final asked = <String>[];
    final refill = WebNovelSourceRefill(
      db: phone.db,
      importer: () async => SyosetuImporter(
        fetch: (uri) async {
          asked.add('$uri');
          final number = int.parse(uri.pathSegments[1]);
          return SyosetuResponse(
            200,
            '<html><body><article${pages[number - 1]}',
          );
        },
        sleep: (_) async {},
        workDir: Directory('${tmp.path}/phone/syosetu'),
      ),
    );
    expect(await refill.needsSource(book.id), isTrue);
    final result = await refill.run(book.id);
    expect(result.filled, 2);
    expect(result.missing, 0);
    expect(asked, [
      'https://ncode.syosetu.com/n0001aa/1/',
      'https://ncode.syosetu.com/n0001aa/2/',
    ]);
    expect(await texts(phone), laptopTexts);
    expect(await refill.needsSource(book.id), isFalse);

    // Filling it sends nothing.
    final before = server.commitCalls;
    await phone.sync.syncNow();
    expect(server.commitCalls, before);

    // Translated on the phone, a line finds its place on the laptop.
    final second = (await phone.db.chapterTexts(book.id)).last;
    await phone.db.paragraphsDao.saveTranslations({
      second.paragraphs.single.id: 'Chapter two.',
    });
    await phone.sync.syncNow();
    await laptop.sync.syncNow();
    expect((await texts(laptop)).last, 'c2.1 第二話の本文。=Chapter two.');
    expect(await texts(laptop), await texts(phone));

    // Taking the book off the phone takes the lines that never synced too.
    await phone.sync.removeDownload(book.id);
    expect(await phone.count('SELECT count(*) FROM paragraphs'), 0);
    await laptop.sync.syncNow();
    expect(await texts(laptop), hasLength(3));
  });

  test('a line the author added, taken from the site by two devices, stays '
      'one line when one of them translates it', () async {
    final laptop = await device('laptop');
    await laptop.db.seedBook('syosetu-n1', title: '小説');
    await laptop.db.seedChapter('syosetu-n1', 0, [
      ('一。', 'One.'),
      ('三。', 'T.'),
    ]);
    await laptop.signIn();
    await laptop.sync.syncNow();
    final phone = await device('phone');
    await phone.join(laptop.keys.keptRecoveryCode!);
    await phone.sync.download('syosetu-n1');
    const site = [SourceLine('一。'), SourceLine('二。'), SourceLine('三。')];
    for (final d in [laptop, phone]) {
      final id = (await d.db.chapterTexts('syosetu-n1')).single.chapterId;
      expect(await WebNovelSourceRefill.fillChapter(d.db, id, site), isTrue);
    }
    final added = (await laptop.db.chapterTexts('syosetu-n1')).single;
    await laptop.db.paragraphsDao.saveTranslations({
      added.paragraphs[1].id: 'Two.',
    });
    await laptop.sync.syncNow();
    await phone.sync.syncNow();
    await laptop.sync.syncNow();
    for (final d in [laptop, phone]) {
      expect(await d.db.translationsOf('syosetu-n1', 0), [
        'One.',
        'Two.',
        'T.',
      ]);
    }
  });

  group('books that synced in batches', () {
    /// Puts [bookId]'s log from before in the cloud, as an older build of
    /// [device] left it: one translated chapter and one that is not.
    Future<String> oldLog(LibraryDevice device, String bookId) async {
      final names = LibraryNames(device.keys, device.auth.account!.id);
      final script = await names.oldScriptOf(bookId);
      final directory = EncryptedDirectory(device.cloud, device.keys);
      final store = EncryptedDocumentStore(device.cloud, device.keys);
      await directory.addScript(script, names.libraryId, bookId);
      await store.registerPeer(script, peerId: 'old', deviceId: 'old');
      final db = OldBookDatabase();
      for (final statement in oldBookTables) {
        await db.customStatement(statement);
      }
      final sync = RowSync(
        db,
        oldBookSyncTables,
        device: 'old',
        log: _ScriptLog(bookId, script, store),
      );
      await sync.install();
      await db.customStatement('INSERT INTO books (id) VALUES (?)', [bookId]);
      for (final (i, translated) in ['Morning.', ''].indexed) {
        await db.customStatement(
          'INSERT INTO chapters (book_id, chapter_index, title, '
          'translated_title, html_prefix, html_suffix, source_href, '
          "image_refs) VALUES (?, ?, '話', '', '', '', '', '[]')",
          [bookId, i],
        );
        await db.customStatement(
          'INSERT INTO batches (book_id, batch_index, batch_type, '
          'original_text, translated_text, is_translated, source_markdown, '
          'translated_markdown, issues) '
          "VALUES (?, ?, 'content', '<p>朝。</p>', ?, ?, ?, ?, '[]')",
          [
            bookId,
            i,
            translated,
            translated.isEmpty ? 0 : 1,
            translated.isEmpty ? '[]' : '["朝。"]',
            translated.isEmpty ? '[]' : '["$translated"]',
          ],
        );
        await db.customStatement(
          'INSERT INTO chapter_batch_junction (chapter_id, batch_id, '
          'sequence_order) VALUES (?, ?, 0)',
          [i + 1, i + 1],
        );
      }
      await sync.push();
      await db.close();
      return script;
    }

    /// Marks [bookId] as the upgrade does with a synced book it converted.
    Future<void> converted(LibraryDevice device, String bookId) async {
      await device.db.customStatement(
        'CREATE TABLE IF NOT EXISTS sync_meta '
        '(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      );
      await device.db.customStatement(
        'INSERT INTO sync_meta (key, value) VALUES (?, ?)',
        [movedKey(bookId), movedHere],
      );
    }

    test('one only the cloud has becomes paragraphs when it is downloaded, '
        'and its old log goes', () async {
      final laptop = await device('laptop');
      await laptop.signIn();
      await laptop.sync.syncNow();
      final old = await oldLog(laptop, 'file-1');
      await laptop.db.seedBook('file-1');
      await laptop.db.customStatement(
        "UPDATE books SET download_state = 'cloud'",
      );
      await laptop.sync.syncNow();
      expect(server.scripts, hasLength(2), reason: 'nothing moves unasked');

      await laptop.sync.download('file-1');
      expect(
        laptop.sync.status,
        LibrarySyncStatus.synced,
        reason: '${laptop.sync.error}',
      );
      expect(await laptop.sync.isDownloaded('file-1'), isTrue);
      expect(await laptop.db.translationsOf('file-1', 0), ['Morning.']);
      expect(await laptop.db.translationsOf('file-1', 1), ['']);
      expect(server.scripts[old]!.deleted, isTrue);
      expect(await booksToRecheck(laptop.db), ['file-1']);

      final phone = await device('phone');
      await phone.join(laptop.keys.keptRecoveryCode!);
      await phone.sync.download('file-1');
      expect(await phone.db.translationsOf('file-1', 0), ['Morning.']);
    });

    test('converted on two devices, the first one\'s later edit stays and '
        'what only the second had arrives', () async {
      final laptop = await device('laptop');
      await laptop.signIn();
      await laptop.sync.syncNow();
      final old = await oldLog(laptop, 'file-1');
      final phone = await device('phone');
      for (final d in [laptop, phone]) {
        await d.db.seedBook('file-1');
        await d.db.seedChapter('file-1', 0, [('朝。', 'Morning.')]);
        await converted(d, 'file-1');
      }
      // Synced from the phone to the old log after the laptop last looked.
      await laptop.db.seedChapter('file-1', 1, [('夜。', null)]);
      await phone.db.seedChapter('file-1', 1, [('夜。', 'Night.')]);

      await laptop.sync.syncNow();
      expect(server.scripts[old]!.deleted, isTrue);
      final line = (await laptop.db.chapterTexts('file-1')).first.paragraphs;
      await laptop.db.paragraphsDao.saveTranslations({line.single.id: 'Dawn.'});
      await laptop.sync.syncNow();

      await phone.join(laptop.keys.keptRecoveryCode!);
      expect(
        phone.sync.status,
        LibrarySyncStatus.synced,
        reason: '${phone.sync.error}',
      );
      await laptop.sync.syncNow();
      for (final d in [laptop, phone]) {
        expect(await d.db.translationsOf('file-1', 0), ['Dawn.']);
        expect(await d.db.translationsOf('file-1', 1), ['Night.']);
        expect(
          await d.count(
            "SELECT count(*) FROM sync_meta WHERE key LIKE 'moved:%'",
          ),
          0,
        );
      }
    });
  });

  test('an account without a sync subscription keeps its library on the '
      'device, and syncs it once it has one', () async {
    final billing = FakeBilling()
      ..subscriptions['honyakuai'] = const SyncSubscription(
        required: true,
        allowed: false,
      );
    final laptop = LibraryDevice(
      'laptop',
      server,
      keyServer,
      tmp,
      billing: billing,
    );
    addTearDown(laptop.dispose);
    await laptop.importBook(epub);
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.unpaid);
    expect(laptop.sync.subscription?.allowed, isFalse);
    expect(server.scripts, isEmpty, reason: 'nothing sent');

    await billing.checkoutPlan(SyncPlan.sync);
    await laptop.sync.refreshSubscription();
    expect(billing.refreshes, 1);
    expect(
      laptop.sync.status,
      LibrarySyncStatus.synced,
      reason: '${laptop.sync.error}',
    );
    expect(laptop.sync.subscription?.status, SubscriptionStatus.active);
    expect(server.scripts, isNotEmpty);
  });

  testWidgets('the card offers a subscription while sync needs one, opens '
      'the checkout, and syncs once paid; then offers to manage it', (
    tester,
  ) async {
    final billing = FakeBilling()
      ..subscriptions['honyakuai'] = const SyncSubscription(
        required: true,
        allowed: false,
      );
    final laptop = LibraryDevice(
      'laptop',
      server,
      keyServer,
      tmp,
      billing: billing,
    );
    final opened = <Uri>[];
    await tester.runAsync(laptop.signIn);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([laptop.sync, laptop.keys]),
              builder: (context, _) => AccountPanel(
                sync: laptop.sync,
                openUrl: (url) async {
                  opened.add(url);
                  return true;
                },
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> round() async {
      await tester.runAsync(laptop.sync.syncNow);
      await tester.pumpAndSettle();
    }

    // Taps outside the test's fake clock, as the rounds it starts do real
    // work, and waits for them.
    Future<void> tapAndWait(Key key) async {
      await tester.runAsync(() async {
        await tester.tap(find.byKey(key));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await laptop.sync.syncNow();
      });
      await tester.pumpAndSettle();
    }

    String status() =>
        tester.widget<Text>(find.byKey(const Key('account-status'))).data!;

    await round();
    expect(status(), 'Not syncing: sync needs a subscription');
    expect(find.textContaining('9 € a year'), findsOneWidget);
    expect(find.byKey(const Key('account-manage-subscription')), findsNothing);

    await tapAndWait(const Key('account-subscribe'));
    expect(opened, [Uri.parse('https://polar.test/checkout/sync')]);
    await tapAndWait(const Key('account-checkout-done'));
    await round();
    expect(status(), startsWith('Synced'), reason: '${laptop.sync.error}');
    expect(
      tester.widget<Text>(find.byKey(const Key('account-subscription'))).data,
      startsWith('Anttila Sync paid until'),
    );

    await tapAndWait(const Key('account-manage-subscription'));
    expect(opened.last, Uri.parse('https://polar.test/portal'));

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(laptop.dispose);
  });

  testWidgets('past 90% the card says pictures stopped, and Add 5 GB opens '
      'the checkout for extra space', (tester) async {
    final billing = FakeBilling()
      ..subscriptions['honyakuai'] = SyncSubscription(
        required: true,
        allowed: true,
        status: SubscriptionStatus.active,
        activeUntil: DateTime.utc(2027, 12),
      );
    server.storageUse = const CloudStorageUse(
      activeBytes: 0,
      activeQuota: 100,
      usedBytes: 920,
      quota: 1000,
      fileBytes: 800,
    );
    final laptop = LibraryDevice(
      'laptop',
      server,
      keyServer,
      tmp,
      billing: billing,
    );
    final opened = <Uri>[];
    await tester.runAsync(laptop.signIn);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([laptop.sync, laptop.keys]),
              builder: (context, _) => AccountPanel(
                sync: laptop.sync,
                openUrl: (url) async {
                  opened.add(url);
                  return true;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(laptop.sync.syncNow);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Pictures have stopped syncing'),
      findsOneWidget,
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('account-add-space')));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://polar.test/checkout/space')]);
    expect(billing.spaceUnits, 1);
    await tester.tap(find.byKey(const Key('account-space-done')));
    await tester.pumpAndSettle();

    server.storageUse = const CloudStorageUse(
      activeBytes: 0,
      activeQuota: 100,
      usedBytes: 920,
      quota: 1000,
      fileBytes: 800,
      extraUnits: 2,
    );
    await tester.runAsync(() => laptop.sync.readStorage(force: true));
    await tester.pumpAndSettle();
    expect(find.text('Includes 10 GB of extra space'), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-remove-space')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-remove-space-confirm')));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(billing.spaceUnits, 1, reason: 'one unit fewer, at renewal');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(laptop.dispose);
  });

  testWidgets('from Google Play, the card sells the plan in the store at '
      'its price, and says a store plan outlives the account', (tester) async {
    final store = FakeStorePurchases();
    final billing = FakeBilling()
      ..subscriptions['honyakuai'] = const SyncSubscription(
        required: true,
        allowed: false,
      );
    final phone = LibraryDevice(
      'phone',
      server,
      keyServer,
      tmp,
      billing: billing,
      storeCheckout: (billing, auth) => StoreCheckout(
        billing: billing,
        store: PlanStore.googlePlay,
        appId: 'dev.anttila.honyakuai',
        products: {SyncPlan.sync: 'dev.anttila.honyakuai.sync'},
        accountId: () => auth.account?.id,
        purchases: store,
      ),
    );
    phone.sync.storeCheckout!.start();
    final opened = <Uri>[];
    await tester.runAsync(phone.signIn);
    await tester.runAsync(phone.sync.storePrices);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                phone.sync,
                phone.keys,
                phone.sync.storeCheckout,
              ]),
              builder: (context, _) => Column(
                children: [
                  AccountPanel(
                    sync: phone.sync,
                    distribution: Distribution.googlePlay,
                    openUrl: (url) async {
                      opened.add(url);
                      return true;
                    },
                  ),
                  // Deleting the account is in Settings' Delete & Reset card.
                  DeleteAccountButton(sync: phone.sync),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> round() async {
      await tester.runAsync(() async {
        await phone.sync.syncNow();
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
    }

    await round();
    // The price arrives outside the test's clock once the offer shows.
    await round();
    expect(find.textContaining('€24 a year'), findsOneWidget);
    expect(find.textContaining('9 €'), findsNothing);
    expect(find.byKey(const Key('account-paid')), findsNothing);

    // The stores want both beside the offer.
    await tester.tap(find.byKey(const Key('account-terms')));
    await tester.tap(find.byKey(const Key('account-privacy')));
    expect(opened.map((u) => '$u'), [
      'https://anttila.dev/terms',
      'https://anttila.dev/privacy',
    ]);
    opened.clear();

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('account-subscribe')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(store.bought.single.applicationUserName, phone.auth.account!.id);
    expect(opened, isEmpty);
    expect(find.text('Waiting for the store…'), findsOneWidget);

    billing
      ..subscriptions['honyakuai'] = SyncSubscription(
        required: true,
        allowed: true,
        status: SubscriptionStatus.active,
        activeUntil: DateTime.utc(2099),
        plan: SyncPlan.sync,
        store: PlanStore.googlePlay,
      )
      ..storePlanList = [
        StorePlan(
          plan: SyncPlan.sync,
          store: PlanStore.googlePlay,
          appId: 'dev.anttila.honyakuai',
          productId: 'dev.anttila.honyakuai.sync',
          activeUntil: DateTime.utc(2099),
        ),
      ];
    await tester.runAsync(
      () => store.report(storePurchase('GPA.2', 'dev.anttila.honyakuai.sync')),
    );
    await round();
    expect(billing.storePurchases.single.id, 'jws-GPA.2');
    expect(
      tester.widget<Text>(find.byKey(const Key('account-status'))).data,
      startsWith('Synced'),
    );
    expect(find.text('Manage in Google Play'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('account-delete')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(
            find.byKey(const Key('account-delete-store-google_play')),
          )
          .data,
      'Your Anttila Sync plan from Google Play doesn\'t end with the '
      'account. Cancel it in Google Play first, or it is charged again.',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(phone.dispose);
  });

  testWidgets('before 80% extra space waits behind More space; from Google '
      'Play it is a choice of the store\'s tiers', (tester) async {
    final store = FakeStorePurchases();
    final billing = FakeBilling()
      ..subscriptions['honyakuai'] = SyncSubscription(
        required: true,
        allowed: true,
        status: SubscriptionStatus.active,
        activeUntil: DateTime.utc(2027, 12),
      );
    server.storageUse = const CloudStorageUse(
      activeBytes: 0,
      activeQuota: 100,
      usedBytes: 500,
      quota: 1000,
      extraUnits: 1,
    );
    final phone = LibraryDevice(
      'phone',
      server,
      keyServer,
      tmp,
      billing: billing,
      storeCheckout: (billing, auth) => StoreCheckout(
        billing: billing,
        store: PlanStore.googlePlay,
        appId: 'dev.anttila.honyakuai',
        products: {SyncPlan.sync: 'dev.anttila.honyakuai.sync'},
        spaceProducts: storeSpaceProducts('dev.anttila.honyakuai'),
        accountId: () => auth.account?.id,
        purchases: store,
      ),
    );
    phone.sync.storeCheckout!.start();
    await tester.runAsync(phone.signIn);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([phone.sync, phone.keys]),
              builder: (context, _) => AccountPanel(
                sync: phone.sync,
                distribution: Distribution.googlePlay,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(phone.sync.syncNow);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-add-space')), findsNothing);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('account-more-space')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('5 GB more, €24 a year (current)'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('account-space-tier-10')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(
      store.bought.single.productDetails.id,
      'dev.anttila.honyakuai.space10',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(phone.dispose);
  });

  testWidgets('deleting the account says it goes from every app and which '
      'plan ends, and only once the address is typed', (tester) async {
    final billing = FakeBilling()..plan = SyncPlan.sync;
    final laptop = LibraryDevice(
      'laptop',
      server,
      keyServer,
      tmp,
      billing: billing,
    );
    await tester.runAsync(() => laptop.importBook(epub));
    await tester.runAsync(laptop.signIn);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([laptop.sync, laptop.keys]),
              builder: (context, _) => Column(
                children: [
                  AccountPanel(sync: laptop.sync),
                  DeleteAccountButton(sync: laptop.sync),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tapAndWait(Key key) async {
      await tester.runAsync(() async {
        await tester.tap(find.byKey(key));
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await laptop.sync.syncNow();
      });
      await tester.pumpAndSettle();
    }

    await tester.runAsync(laptop.sync.syncNow);
    await tester.pumpAndSettle();
    final email = laptop.sync.account!.email!;

    await tapAndWait(const Key('account-delete'));
    expect(find.textContaining('every anttila.dev app'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('account-delete-plans'))).data,
      'Your Anttila Sync plan ends now and isn\'t charged again.',
    );
    final go = find.byKey(const Key('account-delete-go'));
    expect(tester.widget<TextButton>(go).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('account-delete-confirm')),
      email.toUpperCase(),
    );
    await tester.pump();
    await tapAndWait(const Key('account-delete-go'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(laptop.sync.account, isNull);
    expect(laptop.sync.status, LibrarySyncStatus.signedOut);
    expect(
      await tester.runAsync(laptop.titles),
      hasLength(1),
      reason: 'the books stay on the device',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(laptop.dispose);
  });

  testWidgets('signing out waits, behind a progress dialog, while running '
      'work stops and syncs, and only then signs out', (tester) async {
    final laptop = LibraryDevice('laptop', server, keyServer, tmp);
    await tester.runAsync(laptop.signIn);
    final saving = Completer<void>();
    var signedInWhileSaving = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: Listenable.merge([laptop.sync, laptop.keys]),
              builder: (context, _) => AccountPanel(
                sync: laptop.sync,
                signOut: () async {
                  signedInWhileSaving = laptop.sync.account != null;
                  await saving.future;
                  await laptop.sync.syncNow();
                  await laptop.sync.auth.signOut();
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(laptop.sync.syncNow);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out').last);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('account-signing-out')), findsOneWidget);
    expect(signedInWhileSaving, isTrue);
    expect(laptop.sync.account, isNotNull);

    await tester.runAsync(() async {
      saving.complete();
      for (var i = 0; i < 100 && laptop.sync.account != null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-signing-out')), findsNothing);
    expect(laptop.sync.account, isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(laptop.dispose);
  });

  test('a library synced with one account stays out of another', () async {
    final laptop = await device('laptop');
    await laptop.importBook(epub);
    laptop.bound = 'someone-else';
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.otherAccount);
    expect(server.scripts, isEmpty);
  });

  test('a build older than the cloud allows stops syncing and keeps its '
      'library on the device until it may sync again', () async {
    server.minimumBuild = 11;
    var now = DateTime(2026, 12, 10);
    final laptop = LibraryDevice(
      'laptop',
      server,
      keyServer,
      tmp,
      build: 10,
      clock: () => now,
    );
    addTearDown(laptop.dispose);
    await laptop.importBook(epub);
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.outdated);
    expect(server.scripts, isEmpty, reason: 'nothing sent');

    // Lowered, it is asked again only a while later; offline then, the
    // last answer stands until the cloud can say.
    server.minimumBuild = 10;
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.outdated);
    now = now.add(LibrarySync.buildCheckEvery);
    server.offline = true;
    await laptop.sync.syncNow();
    expect(laptop.sync.status, LibrarySyncStatus.outdated);
    server.offline = false;
    await laptop.sync.syncNow();
    expect(
      laptop.sync.status,
      LibrarySyncStatus.synced,
      reason: '${laptop.sync.error}',
    );
    expect(server.scripts, isNotEmpty);
  });

  test('a build with no build number is never stopped', () async {
    server.minimumBuild = 11;
    final laptop = LibraryDevice('laptop', server, keyServer, tmp, build: null);
    addTearDown(laptop.dispose);
    await laptop.signIn();
    await laptop.sync.syncNow();
    expect(
      laptop.sync.status,
      LibrarySyncStatus.synced,
      reason: '${laptop.sync.error}',
    );
  });

  test('book script ids are uuids made from the book id', () {
    final id = LibraryNames.uuidFrom(List.generate(32, (i) => i));
    expect(
      id,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
          r'[0-9a-f]{12}$',
        ),
      ),
    );
  });
}

/// Commits one book's rows to a script chosen by the test.
class _ScriptLog implements RowLog {
  _ScriptLog(this.scope, this.script, this.store);

  final String scope;
  final String script;
  final EncryptedDocumentStore store;

  @override
  Future<int> commit(String scope, String id, Uint8List bytes) async =>
      scope != this.scope
      ? 0
      : store.commitBatch(
          script,
          batchId: id,
          peerId: 'old',
          framingVersion: rowBatchFormat,
          changeVersion: rowBatchFormat,
          changeCount: 1,
          payload: bytes,
        );

  @override
  Future<List<LoggedBatch>> after(String scope, int position) async => const [];
}

const _novelHtml = '''<!DOCTYPE html>
<html lang="ja">
<head>
<meta charset="utf-8">
<title>テスト小説</title>
<meta name="author" content="作者">
<link rel="canonical" href="https://ncode.syosetu.com/n0001aa/">
</head>
<body>
<article class="p-novel" data-episode="1" data-source="https://ncode.syosetu.com/n0001aa/1/">
<h1 class="p-novel__title p-novel__title--rensai">第一話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text"><p id="L1">第一話の本文。</p><p id="L2">二行目。</p></div>
</div>
</article>
<article class="p-novel" data-episode="2" data-source="https://ncode.syosetu.com/n0001aa/2/">
<h1 class="p-novel__title p-novel__title--rensai">第二話</h1>
<div class="p-novel__body">
<div class="js-novel-text p-novel__text"><p id="L1">第二話の本文。</p></div>
</div>
</article>
</body>
</html>
''';
