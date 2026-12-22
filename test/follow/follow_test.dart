import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:honyakuai/core/database/app_database.dart';
import 'package:honyakuai/core/providers/database_provider.dart';
import 'package:honyakuai/core/providers/settings_provider.dart';
import 'package:honyakuai/features/books/domain/web_novel_details.dart';
import 'package:honyakuai/features/books/presentation/book_providers.dart';
import 'package:honyakuai/features/follow/domain/follow_background.dart';
import 'package:honyakuai/features/follow/domain/follow_check.dart';
import 'package:honyakuai/features/follow/domain/followed_novel.dart';
import 'package:honyakuai/features/follow/presentation/follow_button.dart';
import 'package:honyakuai/features/follow/presentation/follow_provider.dart';
import 'package:honyakuai/features/input/domain/syosetu/narou_search_api.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/translation/presentation/providers/web_novel_imports.dart';
import 'package:honyakuai/services/chapter_notices.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers the Syosetu API with [totals]; a novel not in it is hidden.
class _Sites {
  final totals = <String, int>{};
  final asked = <Uri>[];
  bool down = false;

  late final dio = Dio(BaseOptions(baseUrl: 'https://api.syosetu.com/'))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          asked.add(options.uri);
          if (down) {
            return handler.reject(DioException(requestOptions: options));
          }
          final codes = '${options.queryParameters['ncode']}'.split('-');
          final known = [
            for (final code in codes)
              if (totals.containsKey(code)) code,
          ];
          handler.resolve(
            Response(
              requestOptions: options,
              data: jsonEncode([
                {'allcount': known.length},
                for (final code in known)
                  {
                    'title': code,
                    'ncode': code.toUpperCase(),
                    'writer': 'w',
                    'story': 's',
                    'keyword': '',
                    'general_all_no': totals[code],
                    'length': 1000,
                    'end': 1,
                    'novel_type': 1,
                    'general_lastup': '2026-12-20 10:00:00',
                  },
              ]),
            ),
          );
        },
      ),
    );

  FollowCheck get check => FollowCheck(
    api: NarouSearchApi(dio: dio),
    details: WebNovelDetailsFetcher(
      fetch: (uri) async {
        asked.add(uri);
        return const SyosetuResponse(404, '');
      },
    ),
    pause: Duration.zero,
  );
}

class _Background implements FollowBackground {
  final scheduled = <bool>[];
  @override
  Future<void> schedule(bool on) async => scheduled.add(on);
}

/// Notes the imports asked for instead of downloading.
class _Imports extends WebNovelImports {
  _Imports(super.ref);
  final started = <String>[];

  @override
  int start(
    String label,
    WebNovelImportStart run, {
    int? projectId,
    String? name,
    bool loadsMore = false,
    bool readAsIs = false,
    String? englishTitle,
    bool quiet = false,
  }) {
    expect(loadsMore && quiet, isTrue);
    started.add(label);
    return 1;
  }
}

void main() {
  late Directory tmp;
  late FollowFiles files;
  late _Sites sites;
  final told = <String>[];
  Future<void> notify(FollowedNovel novel, int count) async =>
      told.add('${novel.title}: $count');

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tmp = await Directory.systemTemp.createTemp('follow');
    files = FollowFiles(tmp);
    sites = _Sites();
    told.clear();
  });
  tearDown(() => tmp.delete(recursive: true));

  FollowedNovel novel(String code, {int? seen, String host = 'ncode'}) =>
      FollowedNovel(
        bookId: 'syosetu-$code',
        title: code,
        link: 'https://$host.syosetu.com/$code/',
        seen: seen,
      );

  test('many Syosetu novels are one request, and each batch of new chapters '
      'is told once', () async {
    sites.totals.addAll({'n1111aa': 10, 'n2222bb': 5, 'n3333cc': 8});
    await files.writeNovels([
      novel('n1111aa', seen: 7),
      novel('n2222bb', seen: 5),
      // Never counted before: nothing of it is new.
      novel('n3333cc'),
      novel('n4444dd', seen: 2),
    ]);
    final found = await runFollowCheck(files, sites.check, notify: notify);
    expect(sites.asked, hasLength(1));
    expect(
      sites.asked.single.queryParameters['ncode'],
      'n1111aa-n2222bb-n3333cc-n4444dd',
    );
    expect(told, ['n1111aa: 3']);
    expect(found['syosetu-n4444dd']!.hidden, isTrue);

    // The same again tells nothing; more chapters do.
    await runFollowCheck(files, sites.check, notify: notify);
    expect(told, hasLength(1));
    sites.totals['n1111aa'] = 11;
    sites.totals['n3333cc'] = 9;
    await runFollowCheck(files, sites.check, notify: notify);
    expect(told.skip(1), ['n1111aa: 4', 'n3333cc: 1']);

    // Without an answer, what was found stays and nothing is called hidden.
    sites.down = true;
    final kept = await runFollowCheck(files, sites.check, notify: notify);
    expect(kept['syosetu-n1111aa']!.total, 11);
    expect(told, hasLength(3));

    await files.writeNovels(const []);
    await runFollowCheck(files, sites.check, notify: notify);
    expect(await files.found(), isEmpty);
  });

  test('18+ novels are asked for on their own site', () async {
    sites.totals.addAll({'n1111aa': 1, 'n2222bb': 1});
    await sites.check.ask([
      novel('n1111aa'),
      novel('n2222bb', host: 'novel18'),
    ]);
    expect(sites.asked.map((u) => u.path), [
      '/novelapi/api/',
      '/novel18api/api/',
    ]);
  });

  test('a notification names its book', () {
    expect(
      ChapterNotices.bookOfPayload('book:syosetu-n1111aa'),
      'syosetu-n1111aa',
    );
    expect(ChapterNotices.bookOfPayload('other'), isNull);
    expect(ChapterNotices.message(1), '1 new chapter');
    expect(
      ChapterNotices.idOf('syosetu-n1111aa'),
      isNot(ChapterNotices.idOf('syosetu-n1111ab')),
    );
  });

  group('with a library', () {
    late AppDatabase db;
    late ProviderContainer container;
    late _Background background;
    late _Imports imports;

    /// A book with [chapters] loaded, [translated] of them translated.
    Future<void> addBook(
      String code, {
      required int chapters,
      int translated = 0,
      int? total,
      bool cloud = false,
    }) async {
      final id = 'syosetu-$code';
      final file = File('${tmp.path}/$code.html');
      await file.writeAsString(
        '<html><head><link rel="canonical" '
        'href="https://ncode.syosetu.com/$code/"></head><body>'
        '${[for (var i = 1; i <= chapters; i++) '<section data-episode="$i">'
              '</section>'].join()}</body></html>',
      );
      await db
          .into(db.books)
          .insert(
            BooksCompanion.insert(
              id: id,
              title: code,
              language: 'ja',
              inputStyle: const Value('syosetu_html'),
              epubPath: Value(file.path),
              sourceUrl: Value('https://ncode.syosetu.com/$code/'),
              totalChapters: Value(total ?? chapters),
              downloadState: Value(cloud ? 'cloud' : null),
              createdAt: DateTime(2026),
              lastAccessedAt: DateTime(2026),
            ),
          );
      for (var i = 0; i < chapters; i++) {
        final chapter = await db
            .into(db.chapters)
            .insert(
              ChaptersCompanion.insert(
                bookId: id,
                chapterIndex: i,
                title: '$i',
                translatedTitle: '',
                htmlPrefix: '',
                htmlSuffix: '',
                imageRefs: '[]',
                sourceHref: '$i',
              ),
            );
        await db
            .into(db.paragraphs)
            .insert(
              ParagraphsCompanion.insert(
                chapterId: chapter,
                position: 0,
                source: '朝。',
                translation: Value(i < translated ? 'Morning.' : ''),
              ),
            );
      }
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      db = AppDatabase.connect(DatabaseConnection(NativeDatabase.memory()));
      background = _Background();
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          followFilesProvider.overrideWithValue(() async => files),
          followCheckProvider.overrideWithValue(sites.check),
          followBackgroundProvider.overrideWithValue(background),
          webNovelImportsProvider.overrideWith(
            (ref) => imports = _Imports(ref),
          ),
        ],
      );
      container.read(webNovelImportsProvider);
    });
    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<Book> bookOf(String code) async =>
        (await db.booksDao.getBook('syosetu-$code'))!;

    testWidgets('new chapters load by themselves where it makes sense', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await addBook('n1111aa', chapters: 3);
        await addBook('n2222bb', chapters: 12);
        await addBook('n3333cc', chapters: 3, total: 50);
        await addBook('n4444dd', chapters: 3, cloud: true);
        await addBook('n5555ee', chapters: 3);
        sites.totals.addAll({
          'n1111aa': 3,
          'n2222bb': 12,
          'n3333cc': 50,
          'n4444dd': 3,
          'n5555ee': 3,
        });
        final follower = container.read(followProvider.notifier);
        for (final code in ['n1111aa', 'n2222bb', 'n3333cc', 'n4444dd']) {
          expect(
            await follower.setFollowed('syosetu-$code', true),
            FollowOutcome.following,
          );
        }
        expect(newChaptersOf(await bookOf('n1111aa')), 0);
        await follower.check();
        expect(imports.started, isEmpty);

        sites.totals.updateAll((_, total) => total + 2);
        await follower.check();
        // n2222bb has 12 waiting, n3333cc was never loaded whole, n4444dd is only
        // in the cloud, n5555ee isn't followed.
        expect(imports.started, ['https://ncode.syosetu.com/n1111aa/']);
        for (final code in ['n1111aa', 'n2222bb', 'n3333cc', 'n4444dd']) {
          expect(newChaptersOf(await bookOf(code)), 2, reason: code);
        }
        expect(newChaptersOf(await bookOf('n5555ee')), 0);

        await db.booksDao.markChaptersSeen('syosetu-n1111aa');
        expect(newChaptersOf(await bookOf('n1111aa')), 0);
        // Chapters taken down don't hide the next new one.
        sites.totals['n1111aa'] = 4;
        await follower.check();
        sites.totals['n1111aa'] = 5;
        await follower.check();
        expect(newChaptersOf(await bookOf('n1111aa')), 1);
      });
    });

    testWidgets('a novel hidden from search is refused, or says so later', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await addBook('n1111aa', chapters: 1);
        final follower = container.read(followProvider.notifier);
        expect(
          await follower.setFollowed('syosetu-n1111aa', true),
          FollowOutcome.hidden,
        );
        expect((await bookOf('n1111aa')).followedAt, isNull);

        sites.totals['n1111aa'] = 1;
        await follower.setFollowed('syosetu-n1111aa', true);
        await follower.check();
        expect(background.scheduled.last, isTrue);
        sites.totals.clear();
        await follower.check();
        expect(container.read(followProvider).hidden, {'syosetu-n1111aa'});

        await follower.setFollowed('syosetu-n1111aa', false);
        for (var i = 0; i < 50 && background.scheduled.last; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(background.scheduled.last, isFalse);
        expect(await files.novels(), isEmpty);
      });
    });

    testWidgets('the button follows, and the badge counts', (tester) async {
      sites.totals['n1111aa'] = 3;
      await tester.runAsync(() => addBook('n1111aa', chapters: 3));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (_, ref, _) {
                  final book = ref.watch(bookProvider('syosetu-n1111aa')).value;
                  return book == null
                      ? const SizedBox()
                      : Column(
                          children: [
                            FollowButton(book: book),
                            NewChaptersBadge(book: book),
                          ],
                        );
                },
              ),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await settle();
      await tester.tap(find.byKey(const Key('book-follow')));
      await settle();
      expect(find.text('Following'), findsOneWidget);
      expect(find.textContaining(' new'), findsNothing);
      await tester.runAsync(
        () => db.booksDao.saveDetails('syosetu-n1111aa', totalChapters: 6),
      );
      await settle();
      expect(find.text('3 new'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      container.dispose();
      await tester.pump(const Duration(milliseconds: 10));
    });
  });

  test('a link in the list is read back as its novel', () {
    final kakuyomu = FollowedNovel.fromJson({
      'id': 'kakuyomu-12',
      'link': 'https://kakuyomu.jp/works/1177354054891139802',
    })!;
    expect(kakuyomu.novel, isA<SyosetuNovelRef>());
    expect(kakuyomu.novel!.isKakuyomu, isTrue);
  });
}
