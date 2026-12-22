import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu/kakuyomu_pages.dart';
import 'package:honyakuai/features/input/domain/syosetu/chapter_numbers.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_pages.dart';

import 'syosetu_importer_test.dart' show heldAfter;

const workId = '1177354055027317076';
const base = 'https://kakuyomu.jp/works/$workId';

/// A work page shaped like Kakuyomu's: the table of contents in the
/// `__NEXT_DATA__` Apollo cache, and only the first episode linked in the
/// visible markup. [chapters] are (chapter title or null, episodes).
String workPage(List<(String?, List<(String, String)>)> chapters) {
  final state = <String, Object?>{
    'UserAccount:1': {
      '__typename': 'UserAccount',
      'id': '1',
      'name': 'yamada',
      'activityName': '山田太郎',
    },
  };
  final toc = <Object>[];
  var c = 0;
  for (final (title, episodes) in chapters) {
    c++;
    final unions = <Object>[];
    for (final (id, epTitle) in episodes) {
      state['Episode:$id'] = {
        '__typename': 'Episode',
        'id': id,
        'title': epTitle,
      };
      unions.add({'__ref': 'Episode:$id'});
    }
    state['TableOfContentsChapter:$c'] = {
      '__typename': 'TableOfContentsChapter',
      'id': '$c',
      'episodeUnions': unions,
      'chapter': title == null ? null : {'__ref': 'Chapter:$c'},
    };
    if (title != null) {
      state['Chapter:$c'] = {
        '__typename': 'Chapter',
        'id': '$c',
        'level': 1,
        'title': title,
      };
    }
    toc.add({'__ref': 'TableOfContentsChapter:$c'});
  }
  state['Work:$workId'] = {
    '__typename': 'Work',
    'id': workId,
    'title': 'カクヨムの小説',
    'alternateAuthorName': null,
    'author': {'__ref': 'UserAccount:1'},
    'tableOfContentsV2': toc,
  };
  final data = jsonEncode({
    'props': {
      'pageProps': {'__APOLLO_STATE__': state},
    },
  });
  final first = chapters.first.$2.first;
  return '''
<html><head><title>カクヨムの小説（山田太郎） - カクヨム</title>
<link rel="canonical" href="$base"/></head>
<body><h1><a href="/works/$workId">カクヨムの小説</a></h1>
<a href="/works/$workId/episodes/${first.$1}">${first.$2}</a>
<script id="__NEXT_DATA__" type="application/json">$data</script>
</body></html>''';
}

String episodePage(String id, String title, String body) =>
    '''
<html><head><title>$title - カクヨムの小説 - カクヨム</title>
<link rel="canonical" href="$base/episodes/$id" /></head>
<body><header>
<p class="chapterTitle level1 js-vertical-composition-item"><span>序章</span></p>
<p class="widget-episodeTitle js-vertical-composition-item">$title</p>
</header>
<div class="widget-episode js-episode-body-container"><div class="widget-episode-inner">
<div class="widget-episodeBody js-episode-body"><p id="p1">　$body</p>
<p id="p2" class="blank"><br /></p>
<p id="p3">「<ruby><rb>台詞</rb><rp>（</rp><rt>せりふ</rt><rp>）</rp></ruby>」</p>
</div></div></div></body></html>''';

void main() {
  group('Kakuyomu links', () {
    test('work and episode links and bare work ids', () {
      const ref = SyosetuNovelRef(host: 'kakuyomu.jp', ncode: workId);
      for (final input in [
        base,
        '$base/episodes/1177354055027341288',
        'kakuyomu.jp/works/$workId?ref=x',
        'https://kakuyomu.jp/my/works/$workId/episodes/1/edit',
        ' $workId ',
      ]) {
        expect(SyosetuNovelRef.fromUserInput(input), ref, reason: input);
      }
      expect(ref.isKakuyomu, isTrue);
      expect(ref.fileKey, 'kakuyomu-$workId');
      expect(ref.indexUri().toString(), base);
      expect(
        ref.episodeUriOf(
          const SyosetuEpisodeLink(number: 3, title: '', id: '9'),
        ),
        Uri.parse('$base/episodes/9'),
      );
      expect(
        SyosetuNovelRef.fromUserInput('https://kakuyomu.jp/users/someone'),
        isNull,
      );
    });

    test('saved work and episode pages name their work', () {
      const ref = SyosetuNovelRef(host: 'kakuyomu.jp', ncode: workId);
      expect(
        SyosetuNovelRef.fromHtml(
          workPage([
            (null, [('11', '一話')]),
          ]),
        ),
        ref,
      );
      expect(SyosetuNovelRef.fromHtml(episodePage('11', 't', 'b')), ref);
      // Saved without the canonical link: relative links still name it.
      const bare =
          '<html><body><div class="widget-episodeBody"><p>x</p></div>'
          '<a href="/works/$workId">目次</a></body></html>';
      expect(SyosetuNovelRef.fromHtml(bare), ref);
    });
  });

  group('Kakuyomu pages', () {
    test('the whole table of contents comes from the page data', () {
      final page = parseKakuyomuWorkPage(
        workPage([
          ('序章', [('11', '第1話 プロローグ'), ('12', '第2話')]),
          ('第一章', [('13', '第3話')]),
        ]),
        workId: workId,
      );
      expect(page.title, 'カクヨムの小説');
      expect(page.author, '山田太郎');
      expect(page.episodes.map((e) => e.number), [1, 2, 3]);
      expect(page.episodes.map((e) => e.id), ['11', '12', '13']);
      expect(page.episodes.map((e) => e.part), ['序章', '序章', '第一章']);
      expect(page.episodes.first.title, '第1話 プロローグ');
      expect(page.nextPage, isNull);
    });

    test('without page data the visible links are used', () {
      final html =
          workPage([
            (null, [('11', '一話'), ('12', '二話')]),
          ]).replaceFirst(
            RegExp(r'<script id="__NEXT_DATA__".*?</script>', dotAll: true),
            '',
          );
      final page = parseKakuyomuWorkPage(html, workId: workId);
      expect(page.title, 'カクヨムの小説');
      expect(page.episodes.map((e) => e.id), ['11']);
    });

    test('an episode becomes one main-text div', () {
      final ep = parseKakuyomuEpisodePage(episodePage('11', '第1話', '本文'))!;
      expect(ep.title, '第1話');
      expect(
        ep.bodyHtml,
        startsWith('<div class="js-novel-text p-novel__text">'),
      );
      expect(ep.bodyHtml, contains('<p id="p1">　本文</p>'));
      expect(parseKakuyomuEpisodePage('<html><body>404</body></html>'), isNull);
      // An episode page is not read as a table of contents.
      expect(
        parseKakuyomuWorkPage(
          '${episodePage('11', '第1話', '本文')}<a href="/works/$workId/episodes/12">第2話</a>',
          workId: workId,
        ).episodes,
        isEmpty,
      );
    });
  });

  group('Kakuyomu import', () {
    late Directory tmp;
    late List<Uri> requests;
    HeldChapters? library;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('kakuyomu_test');
      requests = [];
      library = null;
    });
    tearDown(() => tmp.delete(recursive: true));

    SyosetuImporter importer(Map<String, String> pages) => SyosetuImporter(
      workDir: tmp,
      held: (_) async => library,
      sleep: (_) async {},
      fetch: (uri) async {
        requests.add(uri);
        final body = pages[uri.toString()];
        return body == null
            ? const SyosetuResponse(404, 'not found')
            : SyosetuResponse(200, body);
      },
    );

    Map<String, String> site(List<(String, String)> episodes) => {
      base: workPage([('序章', episodes)]),
      for (final (id, title) in episodes)
        '$base/episodes/$id': episodePage(id, title, '本文$id'),
    };

    test('imports the first episodes, then the next ones', () async {
      final first = await importer(
        site([('11', '一話'), ('12', '二話')]),
      ).importFromInput(base, maxNewEpisodes: 1);
      expect(first.novel.isKakuyomu, isTrue);
      expect(first.title, 'カクヨムの小説');
      expect(first.author, '山田太郎');
      expect(first.episodeCount, 1);
      expect(first.remainingEpisodes, 1);
      expect(first.novel.fileKey, 'kakuyomu-$workId');
      library = heldAfter(first, null);

      // A third episode appears; loading more adds 二話 and 三話 after 一話.
      requests.clear();
      final more = await importer(
        site([('11', '一話'), ('12', '二話'), ('13', '三話')]),
      ).importFromInput('$base/episodes/11');
      expect(more.keptEpisodes, 1);
      expect(more.addedEpisodes, 2);
      expect(requests.map((u) => u.toString()), [
        base,
        '$base/episodes/12',
        '$base/episodes/13',
      ]);

      final parsed = await more.parsed(from: 1);
      expect(parsed.title, 'カクヨムの小説');
      expect(parsed.author, '山田太郎');
      expect(parsed.sourceUrl, base);
      expect(parsed.chapters.map((c) => c.title), ['二話', '三話']);
      expect(parsed.chapters.map((c) => c.sourceUrl), [
        '$base/episodes/12',
        '$base/episodes/13',
      ]);
      expect(parsed.chapters.first.htmlContent, contains('本文12'));
      expect(parsed.chapters.first.htmlContent, contains('台詞'));
    });

    test('goes on after the last chapter stored when the author put one in '
        'before it', () async {
      library = heldAfter(
        await importer(
          site([('11', '一話'), ('12', '二話')]),
        ).importFromInput(base),
        null,
      );
      requests.clear();
      final more = await importer(
        site([('11', '一話'), ('99', '幕間'), ('12', '二話'), ('13', '三話')]),
      ).importFromInput(base);
      expect(more.episodes.map((e) => e.$2.title), ['三話']);
      expect(requests.map((u) => '$u'), [base, '$base/episodes/13']);
    });

    test('a saved work page is used as the table of contents', () async {
      final pages = site([('11', '一話')]);
      final result = await importer(pages).importFromSavedHtml(pages[base]!);
      expect(result.episodeCount, 1);
      expect(requests.map((u) => u.toString()), ['$base/episodes/11']);
    });
  });
}
