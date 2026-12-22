import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:honyakuai/features/input/domain/syosetu/narou_search_api.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_episode_reader.dart';
import 'package:honyakuai/features/input/domain/syosetu/novel_site_search.dart';
import 'package:honyakuai/features/input/domain/syosetu/syosetu_importer.dart';

void main() {
  String page(String name) => File('test/fixtures/$name').readAsStringSync();

  test('a Kakuyomu search asks for what its page can filter', () {
    final uri = kakuyomuSearchUri(
      const NarouSearchQuery(
        site: NovelSite.kakuyomu,
        words: ['スローライフ', '農業'],
        excludeWords: ['ハーレム'],
        kakuyomuGenres: ['fantasy', 'action'],
        status: 'finished',
        order: 'recently_updated',
        page: 2,
      ),
    );
    expect(uri.host, 'kakuyomu.jp');
    expect(uri.queryParameters, {
      'q': 'スローライフ 農業',
      'ex_q': 'ハーレム',
      'order': 'last_episode_published_at',
      'genre_name': 'fantasy,action',
      'serial_status': 'completed',
      'page': '2',
    });
  });

  test('reads the works on a Kakuyomu search page', () {
    final result = parseKakuyomuSearch(
      page('kakuyomu_search.html'),
      const NarouSearchQuery(site: NovelSite.kakuyomu),
    );
    expect(result.total, greaterThan(1000));
    expect(result.novels, hasLength(2));
    final novel = result.novels.first;
    expect(novel.title, '転移したら山の中だった。反動で強さよりも快適さを選びました。');
    expect(novel.link, 'https://kakuyomu.jp/works/1177354054891139802');
    expect(novel.writer, isNotEmpty);
    expect(novel.story, '【書籍化】勇者には極力近づきません！\n紹介文。');
    expect(novel.episodes, 775);
    expect(novel.finished, isFalse);
    expect(novel.genreName, 'Other-world fantasy');
    expect(novel.keywords, contains('スローライフ'));
    expect(novel.site.imports, isTrue);
    expect(FoundNovel.fromStored(novel.toJson())!.genreName, novel.genreName);
    expect(
      parseKakuyomuSearch(
        page('kakuyomu_search.html'),
        const NarouSearchQuery(site: NovelSite.kakuyomu, maxEpisodes: 10),
      ).novels,
      isEmpty,
    );
  });

  test('reads the novels on an AlphaPolis page, without those rated R18', () {
    final result = parseAlphaPolisSearch(
      page('alphapolis_search.html'),
      const NarouSearchQuery(site: NovelSite.alphapolis),
    );
    expect(result.total, 2713);
    // The first one on the page is rated R18.
    final novel = result.novels.single;
    expect(
      novel.link,
      'https://www.alphapolis.co.jp/novel/362839638/332111692',
    );
    expect(novel.title, startsWith('離縁する私の馬車に'));
    expect(novel.finished, isTrue);
    expect(novel.genreName, '恋愛');
    expect(novel.characters, greaterThan(1000));
    expect(novel.story, 'あらすじ。');
    expect(novel.lastUpdate, isNotNull);
    expect(novel.site.imports, isFalse);
    expect(novel.describe(), isNot(contains('0 chapters')));
    expect(
      parseAlphaPolisSearch(
        page('alphapolis_search.html'),
        const NarouSearchQuery(site: NovelSite.alphapolis, status: 'ongoing'),
      ).novels,
      isEmpty,
    );
  });

  test('a changed page says so instead of finding nothing', () {
    const query = NarouSearchQuery();
    expect(
      () => parseKakuyomuSearch('<html></html>', query),
      throwsFormatException,
    );
    expect(
      () => parseAlphaPolisSearch('<html></html>', query),
      throwsFormatException,
    );
  });

  test('reads a Kakuyomu chapter by its number', () async {
    final asked = <String>[];
    final reader = NovelEpisodeReader(
      fetch: (uri) async {
        asked.add('$uri');
        return SyosetuResponse(
          200,
          uri.path.contains('/episodes/')
              ? '<p class="widget-episodeTitle">第二話</p>'
                    '<div class="widget-episodeBody"><p>朝が来た。</p></div>'
              : '<h1>題</h1><a href="/works/12/episodes/100">第一話</a>'
                    '<a href="/works/12/episodes/200">第二話</a>',
        );
      },
    );
    final read = await reader.read(
      const FoundNovel(
        site: NovelSite.kakuyomu,
        ncode: '12',
        title: '題',
        writer: '',
        story: '',
        keywords: [],
        episodes: 2,
        characters: 10,
        finished: false,
      ),
      2,
    );
    expect(read!.title, '第二話');
    expect(read.text, '朝が来た。');
    expect(asked.last, 'https://kakuyomu.jp/works/12/episodes/200');
  });
}
