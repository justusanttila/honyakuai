import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';
import 'package:honyakuai/features/input/domain/syosetu_html_parser.dart';

String indexPage({
  required List<(int, String)> episodes,
  int? next,
  int? last,
  String? part,
}) {
  final links = episodes
      .map(
        (e) =>
            '''
  <div class="p-eplist__sublist">
    <a href="/n1234ab/${e.$1}/" class="p-eplist__subtitle">
      ${e.$2}
    </a>
    <div class="p-eplist__update">2024/01/01 12:00</div>
  </div>''',
      )
      .join('\n');
  final pager = next == null
      ? ''
      : '<div class="c-pager"><a href="/n1234ab/?p=$next" '
            'class="c-pager__item c-pager__item--next">次へ</a>'
            '${last == null ? '' : '<a href="/n1234ab/?p=$last" '
                      'class="c-pager__item c-pager__item--last">最後へ</a>'}'
            '</div>';
  return '''
<html><head><title>テスト小説</title>
<link rel="canonical" href="https://ncode.syosetu.com/n1234ab/"></head>
<body>
<div class="p-novel__series">シリーズ</div>
<h1 class="p-novel__title">テスト小説</h1>
<div class="p-novel__author">作者：<a href="https://mypage.syosetu.com/1/">山田太郎</a></div>
<div class="p-eplist">
${part == null ? '' : '<div class="p-eplist__chapter-title">$part</div>'}
$links
</div>
$pager
</body></html>''';
}

String episodePage(int n, String title, String body) =>
    '''
<html><head><title>$title</title>
<link rel="canonical" href="https://ncode.syosetu.com/n1234ab/$n/"></head>
<body>
<article class="p-novel">
  <div class="c-pager"><a href="/n1234ab/${n + 1}/" class="c-pager__item--next">次へ</a></div>
  <div class="p-novel__number">$n/3</div>
  <h1 class="p-novel__title p-novel__title--rensai">$title</h1>
  <div class="p-novel__body">
    <div class="js-novel-text p-novel__text p-novel__text--preface"><p id="Lp1">前書き</p></div>
    <div class="js-novel-text p-novel__text"><p id="L1">$body</p></div>
  </div>
</article>
</body></html>''';

void main() {
  group('SyosetuNovelRef', () {
    test('reads index and episode URLs and bare ncodes', () {
      expect(
        SyosetuNovelRef.fromUserInput('https://ncode.syosetu.com/n1234ab/'),
        const SyosetuNovelRef(host: 'ncode.syosetu.com', ncode: 'n1234ab'),
      );
      expect(
        SyosetuNovelRef.fromUserInput('ncode.syosetu.com/N1234AB/12/')?.ncode,
        'n1234ab',
      );
      expect(
        SyosetuNovelRef.fromUserInput(' n1234ab ')?.host,
        'ncode.syosetu.com',
      );
      expect(
        SyosetuNovelRef.fromUserInput(
          'https://novel18.syosetu.com/n9999z/',
        )?.isR18,
        isTrue,
      );
      expect(
        SyosetuNovelRef.fromUserInput('https://example.com/n1234ab/'),
        isNull,
      );
      expect(SyosetuNovelRef.fromUserInput('hello'), isNull);
    });

    test('reads Nocturne, Moonlight and Midnight links', () {
      const r18 = SyosetuNovelRef(
        host: 'novel18.syosetu.com',
        ncode: 'n1294if',
      );
      for (final link in [
        'https://novel18.syosetu.com/n1294if/',
        'https://novel18.syosetu.com/n1294if/12/',
        'https://novel18.syosetu.com/novelview/infotop/ncode/n1294if/?ref=x',
        'https://noc.syosetu.com/novelview/infotop/ncode/N1294IF/',
        'https://mnlt.syosetu.com/n1294if/',
        'mid.syosetu.com/novelview/infotop/ncode/n1294if/',
        'https://nl.syosetu.com/redirect/ageauth/?url=https%3A%2F%2F'
            'novel18.syosetu.com%2Fn1294if%2F&hash=abc',
      ]) {
        expect(SyosetuNovelRef.fromUserInput(link), r18, reason: link);
      }
      expect(
        SyosetuNovelRef.fromUserInput(
          'https://ncode.syosetu.com/novelview/infotop/ncode/n9669bk/',
        ),
        const SyosetuNovelRef(host: 'ncode.syosetu.com', ncode: 'n9669bk'),
      );
      expect(
        SyosetuNovelRef.fromUserInput('https://noc.syosetu.com/rank/top/'),
        isNull,
      );
    });

    test('a saved R18 page whose og:url names Narou is put on novel18', () {
      // As served by novel18: og:url points at ncode.syosetu.com.
      const page = '''
<html><head>
<meta property="og:url" content="https://ncode.syosetu.com/n1294if/">
</head><body>
<a href="https://novel18.syosetu.com/novelview/infotop/ncode/n1294if/">情報</a>
<a href="https://novel18.syosetu.com/n8307hb/">おすすめ</a>
</body></html>''';
      expect(
        SyosetuNovelRef.fromHtml(page),
        const SyosetuNovelRef(host: 'novel18.syosetu.com', ncode: 'n1294if'),
      );
      // A Narou page stays on Narou.
      expect(
        SyosetuNovelRef.fromHtml(episodePage(1, 't', 'b'))?.isR18,
        isFalse,
      );
    });

    test('finds the novel in a saved episode page', () {
      expect(
        SyosetuNovelRef.fromHtml(episodePage(2, 't', 'b'))?.ncode,
        'n1234ab',
      );
      // No canonical link: falls back to relative links.
      const bare = '<html><body><a href="/n5555cd/3/">next</a></body></html>';
      expect(SyosetuNovelRef.fromHtml(bare)?.ncode, 'n5555cd');
    });

    test('index page URLs carry the page number', () {
      const ref = SyosetuNovelRef(host: 'ncode.syosetu.com', ncode: 'n1234ab');
      expect(ref.indexUri().toString(), 'https://ncode.syosetu.com/n1234ab/');
      expect(
        ref.indexUri(page: 3).toString(),
        'https://ncode.syosetu.com/n1234ab/?p=3',
      );
      expect(
        ref.episodeUri(7).toString(),
        'https://ncode.syosetu.com/n1234ab/7/',
      );
    });
  });

  group('page parsing', () {
    test('index page: title, author, episodes, parts and next page', () {
      final page = parseIndexPage(
        indexPage(episodes: [(1, 'プロローグ'), (2, '第一話')], next: 2, part: '第一章'),
        ncode: 'n1234ab',
      );
      expect(page.title, 'テスト小説');
      expect(page.author, '山田太郎');
      expect(page.episodes.map((e) => e.number), [1, 2]);
      expect(page.episodes.first.title, 'プロローグ');
      expect(page.episodes.first.part, '第一章');
      expect(page.nextPage, 2);
      expect(page.shortStory, isNull);
    });

    test('pre-2024 index markup', () {
      const old = '''
<html><body><p class="novel_title">古い小説</p>
<div class="novel_writername">作者：<a>鈴木</a></div>
<div class="index_box">
<div class="chapter_title">第一章</div>
<dl class="novel_sublist2"><dd class="subtitle"><a href="/n1234ab/1/">一話</a></dd></dl>
<dl class="novel_sublist2"><dd class="subtitle"><a href="/n1234ab/2/">二話</a></dd></dl>
</div></body></html>''';
      final page = parseIndexPage(old, ncode: 'n1234ab');
      expect(page.title, '古い小説');
      expect(page.author, '鈴木');
      expect(page.episodes.map((e) => e.title), ['一話', '二話']);
      expect(page.episodes.first.part, '第一章');
    });

    test('short story index has the story itself', () {
      const tanpen = '''
<html><body><article class="p-novel">
<h1 class="p-novel__title">短編</h1>
<div class="p-novel__body"><div class="js-novel-text p-novel__text"><p id="L1">本文</p></div></div>
</article></body></html>''';
      final page = parseIndexPage(tanpen, ncode: 'n1234ab');
      expect(page.episodes, isEmpty);
      expect(page.shortStory?.bodyHtml, contains('本文'));
    });

    test('episode page keeps body divs and title', () {
      final ep = parseEpisodePage(episodePage(1, 'プロローグ', '本文です'))!;
      expect(ep.title, 'プロローグ');
      expect(ep.bodyHtml, contains('p-novel__text--preface'));
      expect(ep.bodyHtml, contains('本文です'));
    });

    test('pre-2024 episode markup', () {
      const old = '''
<html><body><p class="novel_subtitle">古い話</p>
<div id="novel_p" class="novel_view"><p>前書き</p></div>
<div id="novel_honbun" class="novel_view"><p id="L1">古い本文</p></div>
</body></html>''';
      final ep = parseEpisodePage(old)!;
      expect(ep.title, '古い話');
      expect(
        ep.bodyHtml,
        contains('<div class="js-novel-text p-novel__text"><p id="L1">古い本文'),
      );
    });

    test('error page is not an episode', () {
      expect(parseEpisodePage('<html><body>エラー</body></html>'), isNull);
    });
  });

  group('SyosetuImporter', () {
    late Directory tmp;
    late List<Uri> requests;
    late List<Duration> sleeps;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('syosetu_test');
      requests = [];
      sleeps = [];
    });
    tearDown(() => tmp.delete(recursive: true));

    SyosetuImporter importer(Map<String, List<SyosetuResponse>> routes) {
      return SyosetuImporter(
        workDir: tmp,
        sleep: (d) async => sleeps.add(d),
        fetch: (uri) async {
          requests.add(uri);
          final queue = routes[uri.toString()];
          if (queue == null || queue.isEmpty) {
            return const SyosetuResponse(404, 'not found');
          }
          return queue.length == 1 ? queue.first : queue.removeAt(0);
        },
      );
    }

    const base = 'https://ncode.syosetu.com/n1234ab';

    Map<String, List<SyosetuResponse>> novelRoutes() => {
      '$base/': [
        SyosetuResponse(
          200,
          indexPage(episodes: [(1, '一話'), (2, '二話')], next: 2),
        ),
      ],
      '$base/?p=2': [
        SyosetuResponse(200, indexPage(episodes: [(3, '三話')])),
      ],
      '$base/1/': [SyosetuResponse(200, episodePage(1, '一話', '本文一'))],
      // Episode 2 fails once with 503, then works.
      '$base/2/': [
        const SyosetuResponse(503, 'busy'),
        SyosetuResponse(200, episodePage(2, '二話', '本文二')),
      ],
      // Episode 3 is gone (404).
    };

    test(
      'follows pagination, retries, skips missing and writes a parsable file',
      () async {
        final progress = <SyosetuImportProgress>[];
        final result = await importer(novelRoutes()).importFromInput(
          'https://ncode.syosetu.com/n1234ab/2/',
          onProgress: progress.add,
        );

        expect(result.title, 'テスト小説');
        expect(result.author, '山田太郎');
        expect(result.episodeCount, 2);
        expect(result.missingEpisodes, [3]);
        expect(requests.map((u) => u.toString()), [
          '$base/',
          '$base/?p=2',
          '$base/1/',
          '$base/2/',
          '$base/2/',
          '$base/3/',
        ]);
        // A delay before every request after the first, plus one backoff.
        expect(
          sleeps.where((d) => d == const Duration(milliseconds: 500)),
          hasLength(5),
        );
        expect(sleeps, contains(const Duration(seconds: 3)));
        expect(progress.last.phase, 'writing');

        final parsed = await SyosetuHtmlParser().parse(result.outputPath);
        expect(parsed.title, 'テスト小説');
        expect(parsed.author, '山田太郎');
        expect(parsed.chapters.map((c) => c.title), ['一話', '二話']);
        expect(parsed.chapters.first.htmlContent, contains('本文一'));
        expect(parsed.chapters.first.htmlContent, isNot(contains('前書き')));
      },
    );

    test(
      'a rerun uses cached episodes and only fetches what is missing',
      () async {
        await importer(novelRoutes()).importFromInput('n1234ab');
        requests.clear();

        final routes = novelRoutes()
          ..['$base/3/'] = [SyosetuResponse(200, episodePage(3, '三話', '本文三'))];
        final result = await importer(routes).importFromInput('n1234ab');

        // The two episodes in the file are kept as they are; only the
        // episode after them is downloaded.
        expect(result.keptEpisodes, 2);
        expect(result.addedEpisodes, 1);
        expect(result.episodeCount, 3);
        expect(result.missingEpisodes, isEmpty);
        expect(requests.map((u) => u.toString()), [
          '$base/',
          '$base/?p=2',
          '$base/3/',
        ]);
      },
    );

    test('a new import can start at a later chapter', () async {
      Map<String, List<SyosetuResponse>> routes() => {
        '$base/': [
          SyosetuResponse(
            200,
            indexPage(episodes: [for (var i = 1; i <= 6; i++) (i, '$i話')]),
          ),
        ],
        for (var i = 1; i <= 6; i++)
          '$base/$i/': [SyosetuResponse(200, episodePage(i, '$i話', '本文$i'))],
      };

      final first = await importer(
        routes(),
      ).importFromInput('n1234ab', maxNewEpisodes: 2, firstEpisode: 3);
      expect(first.episodeCount, 2);
      expect(first.skippedEpisodes, 2);
      expect(first.remainingEpisodes, 2);
      expect(requests.map((u) => u.toString()), [
        '$base/',
        '$base/3/',
        '$base/4/',
      ]);
      final book = await SyosetuHtmlParser().parse(first.outputPath);
      expect(book.chapters.map((c) => c.title), ['3話', '4話']);
      expect(await webNovelChapterRange(first.outputPath), (first: 3, last: 4));

      // Loading more goes on after the last chapter, not back to 1.
      requests.clear();
      final more = await importer(
        routes(),
      ).importFromInput('n1234ab', maxNewEpisodes: 2, firstEpisode: 1);
      expect(more.addedEpisodes, 2);
      expect(more.remainingEpisodes, 0);
      expect(requests.map((u) => u.toString()), [
        '$base/',
        '$base/5/',
        '$base/6/',
      ]);
    });

    group('a novel of 3300 chapters', () {
      // 33 pages of contents, as Narou splits them.
      Map<String, List<SyosetuResponse>> routes() => {
        for (var page = 1; page <= 33; page++)
          page == 1 ? '$base/' : '$base/?p=$page': [
            SyosetuResponse(
              200,
              indexPage(
                episodes: [
                  for (var i = page * 100 - 99; i <= page * 100; i++)
                    (i, '$i話'),
                ],
                next: page == 33 ? null : page + 1,
                last: page == 33 ? null : 33,
              ),
            ),
          ],
        for (var i = 1; i <= 3300; i++)
          '$base/$i/': [SyosetuResponse(200, episodePage(i, '$i話', '本文$i'))],
      };
      List<String> contents() => [
        for (final uri in requests)
          if (uri.path == '/n1234ab/') '$uri',
      ];

      test('importing a few reads only the pages they are on, and still '
          'knows how many there are', () async {
        final first = await importer(
          routes(),
        ).importFromInput('n1234ab', maxNewEpisodes: 10);
        expect(first.episodeCount, 10);
        expect(first.listedEpisodes, 3300);
        expect(first.remainingEpisodes, 3290);
        expect(contents(), ['$base/', '$base/?p=33']);
      });

      test('the next ten are read from their own page on', () async {
        await importer(
          routes(),
        ).importFromInput('n1234ab', maxNewEpisodes: 5, firstEpisode: 1191);
        expect(contents(), ['$base/?p=12', '$base/?p=33']);

        requests.clear();
        // Chapters 1196 to 1205 are on two pages.
        final more = await importer(
          routes(),
        ).importFromInput('n1234ab', maxNewEpisodes: 10);
        expect(contents(), ['$base/?p=12', '$base/?p=13', '$base/?p=33']);
        expect(more.addedEpisodes, 10);
        expect(more.title, 'テスト小説');
        expect(more.author, '山田太郎');
        expect(more.skippedEpisodes, 1190);
        expect(more.remainingEpisodes, 3300 - 1205);
        expect(await webNovelChapterRange(more.outputPath), (
          first: 1191,
          last: 1205,
        ));
      });

      test('after the last chapter there is nothing more to load', () async {
        await importer(
          routes(),
        ).importFromInput('n1234ab', maxNewEpisodes: 5, firstEpisode: 3296);
        requests.clear();
        final more = await importer(
          routes(),
        ).importFromInput('n1234ab', maxNewEpisodes: 10);
        expect(more.addedEpisodes, 0);
        expect(more.remainingEpisodes, 0);
        expect(requests.map((u) => '$u'), ['$base/?p=33']);
      });

      test('starting past the end says how many there are without reading '
          'every page', () async {
        await expectLater(
          importer(
            routes(),
          ).importFromInput('n1234ab', maxNewEpisodes: 10, firstEpisode: 5000),
          throwsA(
            isA<SyosetuImportException>().having(
              (e) => e.message,
              'message',
              contains('has 3300 chapters'),
            ),
          ),
        );
        expect(contents(), ['$base/?p=50', '$base/', '$base/?p=33']);
      });
    });

    test('starting past the last chapter is a readable error', () async {
      final routes = {
        '$base/': [
          SyosetuResponse(200, indexPage(episodes: [(1, '1話'), (2, '2話')])),
        ],
      };
      await expectLater(
        importer(routes).importFromInput('n1234ab', firstEpisode: 9),
        throwsA(
          isA<SyosetuImportException>().having(
            (e) => e.toString(),
            'message',
            contains('no chapter 9'),
          ),
        ),
      );
    });

    test('imports the first episodes, then the next ones after them', () async {
      Map<String, List<SyosetuResponse>> routes() => {
        '$base/': [
          SyosetuResponse(
            200,
            indexPage(episodes: [for (var i = 1; i <= 5; i++) (i, '$i話')]),
          ),
        ],
        for (var i = 1; i <= 5; i++)
          '$base/$i/': [SyosetuResponse(200, episodePage(i, '$i話', '本文$i'))],
      };

      final first = await importer(
        routes(),
      ).importFromInput('n1234ab', maxNewEpisodes: 2);
      expect(first.episodeCount, 2);
      expect(first.listedEpisodes, 5);
      expect(first.remainingEpisodes, 3);
      expect(requests.map((u) => u.toString()), [
        '$base/',
        '$base/1/',
        '$base/2/',
      ]);
      final sample = await SyosetuHtmlParser().parse(first.outputPath);
      expect(sample.chapters.map((c) => c.title), ['1話', '2話']);

      // Episode 1 is gone from the cache: it must still come from the
      // file, not from the site, so the book's first chapters stay as
      // they were.
      File('${tmp.path}/n1234ab/1.html').deleteSync();
      requests.clear();
      final more = await importer(
        routes(),
      ).importFromInput('n1234ab', maxNewEpisodes: 2);
      expect(more.keptEpisodes, 2);
      expect(more.addedEpisodes, 2);
      expect(more.remainingEpisodes, 1);
      expect(requests.map((u) => u.toString()), [
        '$base/',
        '$base/3/',
        '$base/4/',
      ]);
      final parsed = await SyosetuHtmlParser().parse(more.outputPath);
      expect(parsed.chapters.map((c) => c.title), ['1話', '2話', '3話', '4話']);
      expect(parsed.chapters.first.htmlContent, contains('本文1'));
      for (var i = 0; i < 2; i++) {
        expect(parsed.chapters[i].htmlContent, sample.chapters[i].htmlContent);
      }

      final rest = await importer(routes()).importFromInput('n1234ab');
      expect(rest.addedEpisodes, 1);
      expect(rest.remainingEpisodes, 0);

      final previous = await importer(routes()).previousImport('n1234ab');
      expect(previous!.episodes.map((e) => e.$1), [1, 2, 3, 4, 5]);
      expect(previous.listedEpisodes, 5);
    });

    test('a saved index page is used as the first page', () async {
      final saved = indexPage(episodes: [(1, '一話')]);
      final result = await importer({
        '$base/1/': [SyosetuResponse(200, episodePage(1, '一話', '本文一'))],
      }).importFromSavedHtml(saved);
      expect(result.episodeCount, 1);
      expect(requests.map((u) => u.toString()), ['$base/1/']);
    });

    test('a saved episode page leads to the whole novel', () async {
      final result = await importer(
        novelRoutes(),
      ).importFromSavedHtml(episodePage(2, '二話', '本文二'));
      expect(result.novel.ncode, 'n1234ab');
      expect(result.episodeCount, 2);
    });

    test('short story becomes one chapter', () async {
      const tanpen = '''
<html><head><title>短編</title></head><body><article class="p-novel">
<h1 class="p-novel__title">短編</h1>
<div class="p-novel__body"><div class="js-novel-text p-novel__text"><p id="L1">本文</p></div></div>
</article></body></html>''';
      final result = await importer({
        '$base/': [const SyosetuResponse(200, tanpen)],
      }).importFromInput('n1234ab');
      final parsed = await SyosetuHtmlParser().parse(result.outputPath);
      expect(parsed.chapters, hasLength(1));
      expect(parsed.chapters.single.title, '短編');
    });

    test('an R18 novel given by its code is followed to novel18', () async {
      const r18 = 'https://novel18.syosetu.com/n1234ab';
      final routes = <String, List<SyosetuResponse>>{
        '$base/': [const SyosetuResponse(301, '', location: '$r18/')],
        '$r18/': [
          SyosetuResponse(200, indexPage(episodes: [(1, '一話'), (2, '二話')])),
        ],
        '$r18/1/': [SyosetuResponse(200, episodePage(1, '一話', '本文一'))],
        '$r18/2/': [SyosetuResponse(200, episodePage(2, '二話', '本文二'))],
      };
      final result = await importer(routes).importFromInput('n1234ab');

      expect(result.novel.isR18, isTrue);
      expect(result.episodeCount, 2);
      expect(requests.map((u) => u.toString()), [
        '$base/',
        '$r18/',
        '$r18/1/',
        '$r18/2/',
      ]);
      // Every hop waits like any other request.
      expect(
        sleeps.where((d) => d == const Duration(milliseconds: 500)),
        hasLength(3),
      );
      final file = await File(result.outputPath).readAsString();
      expect(file, contains('<link rel="canonical" href="$r18/">'));
      expect(file, contains('data-source="$r18/2/"'));
      expect(
        SyosetuNovelRef.fromHtml(file),
        const SyosetuNovelRef(host: 'novel18.syosetu.com', ncode: 'n1234ab'),
      );
    });

    test('an age check redirect gives a readable error', () async {
      final routes = <String, List<SyosetuResponse>>{
        'https://novel18.syosetu.com/n1234ab/': [
          const SyosetuResponse(
            302,
            '',
            location:
                'https://nl.syosetu.com/redirect/ageauth/?url=https%3A%2F%2F'
                'novel18.syosetu.com%2Fn1234ab%2F',
          ),
        ],
      };
      await expectLater(
        importer(
          routes,
        ).importFromInput('https://novel18.syosetu.com/n1234ab/'),
        throwsA(
          isA<SyosetuImportException>().having(
            (e) => e.message,
            'message',
            contains('age check'),
          ),
        ),
      );
    });

    test('bad input and missing novels give readable errors', () async {
      expect(
        () => importer({}).importFromInput('not a novel'),
        throwsA(isA<SyosetuImportException>()),
      );
      expect(
        () => importer({}).importFromInput('n1234ab'),
        throwsA(isA<SyosetuImportException>()),
      );
    });

    test('cancel stops before the next request', () async {
      final token = SyosetuCancelToken();
      final future = importer(novelRoutes()).importFromInput(
        'n1234ab',
        cancel: token,
        onProgress: (p) {
          if (p.phase == 'episodes') token.cancel();
        },
      );
      await expectLater(future, throwsA(isA<SyosetuImportCancelled>()));
      expect(requests.where((u) => u.path.endsWith('/1/')), isEmpty);
    });
  });

  group('facts read from a combined file', () {
    late Directory tmp;
    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('syosetu_facts');
    });
    tearDown(() => tmp.delete(recursive: true));

    String combined(SyosetuNovelRef novel, int last, {int? listed}) =>
        buildCombinedHtml(
          novel: novel,
          title: '本',
          author: null,
          episodes: [
            for (var i = 1; i <= last; i++)
              (i, SyosetuEpisode(title: '$i話', bodyHtml: '<p>本文$i</p>')),
          ],
          listedEpisodes: listed,
        );

    test('are read from the file and follow its changes', () async {
      const novel = SyosetuNovelRef(
        host: 'ncode.syosetu.com',
        ncode: 'n1234ab',
      );
      final file = File('${tmp.path}/n1234ab.html')
        ..writeAsStringSync(combined(novel, 2, listed: 5));
      expect(await syosetuNovelOfFile(file.path), novel);
      expect(await webNovelChapterRange(file.path), (first: 1, last: 2));
      expect(await listedEpisodesOfFile(file.path), 5);

      // Loading more chapters rewrites the file; the facts follow it.
      file.writeAsStringSync(combined(novel, 4, listed: 9));
      expect(await webNovelChapterRange(file.path), (first: 1, last: 4));
      expect(await listedEpisodesOfFile(file.path), 9);

      await file.delete();
      expect(await syosetuNovelOfFile(file.path), isNull);
      expect(await webNovelChapterRange(file.path), isNull);
    });

    test('keep the host of an R18 or Kakuyomu novel', () async {
      for (final novel in const [
        SyosetuNovelRef(host: SyosetuNovelRef.r18Host, ncode: 'n9999zz'),
        SyosetuNovelRef(
          host: SyosetuNovelRef.kakuyomuHost,
          ncode: '16816927860000000000',
        ),
      ]) {
        final file = File('${tmp.path}/${novel.fileKey}.html')
          ..writeAsStringSync(combined(novel, 1));
        expect(await syosetuNovelOfFile(file.path), novel);
      }
    });

    test('are not looked for in other files', () async {
      final file = File('${tmp.path}/notes.html')
        ..writeAsStringSync('<html><body><p>No novel</p></body></html>');
      expect(await syosetuNovelOfFile(file.path), isNull);
      expect(await webNovelChapterRange(file.path), isNull);
      expect(await syosetuNovelOfFile('${tmp.path}/book.epub'), isNull);
    });
  });
}
