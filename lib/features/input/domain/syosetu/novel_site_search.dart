import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'narou_search_api.dart';

/// Kakuyomu's genres by the names its search takes, with English names.
const kakuyomuGenres = <String, String>{
  'fantasy': 'Other-world fantasy',
  'action': 'Modern fantasy',
  'sf': 'Science fiction',
  'love_story': 'Love story',
  'romance': 'Romantic comedy',
  'drama': 'Modern drama',
  'horror': 'Horror',
  'mystery': 'Mystery',
  'nonfiction': 'Essay, nonfiction',
  'history': 'Historical',
  'criticism': 'Creation, criticism',
  'others': 'Poetry, fairy tales, other',
  'maho': 'Magic academy',
  'fan_fiction': 'Fan fiction',
};

/// How a search's order is called on Kakuyomu. It has no order by length
/// or by reviews; those come by popularity.
const _kakuyomuOrders = <String, String>{
  'weekly_ranking': 'weekly_ranking',
  'daily_ranking': 'weekly_ranking',
  'monthly_ranking': 'weekly_ranking',
  'recently_updated': 'last_episode_published_at',
  'newest': 'published_at',
};

/// Searches each site its own way: Narou through its API, Kakuyomu and
/// AlphaPolis, which have none, by reading their search pages one at a
/// time and slowly. A change to those pages can break their part until
/// the app is updated; the others go on.
class NovelSiteSearch {
  NovelSiteSearch({
    required this.narou,
    Dio? dio,
    this.pause = const Duration(milliseconds: 1500),
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 20),
               receiveTimeout: const Duration(seconds: 40),
               responseType: ResponseType.plain,
               headers: {
                 'User-Agent':
                     'Mozilla/5.0 (compatible; HonyakuAI/0.1; '
                     'personal translation tool)',
               },
             ),
           );

  final NarouSearchApi narou;
  final Dio _dio;

  /// Wait between two pages of the same site.
  final Duration pause;
  final Map<NovelSite, DateTime> _last = {};

  Future<NarouSearchResult> search(
    NarouSearchQuery query, {
    CancelToken? cancelToken,
  }) async {
    switch (query.site) {
      case NovelSite.narou || NovelSite.r18:
        return narou.search(query, cancelToken: cancelToken);
      case NovelSite.kakuyomu:
        return parseKakuyomuSearch(
          await _page(query.site, kakuyomuSearchUri(query), cancelToken),
          query,
        );
      case NovelSite.alphapolis:
        return parseAlphaPolisSearch(
          await _page(query.site, alphaPolisSearchUri(query), cancelToken),
          query,
        );
    }
  }

  Future<String> _page(NovelSite site, Uri uri, CancelToken? cancel) async {
    final last = _last[site];
    if (last != null) {
      final wait = pause - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    try {
      final res = await _dio.getUri<String>(uri, cancelToken: cancel);
      return res.data ?? '';
    } finally {
      _last[site] = DateTime.now();
    }
  }
}

String _join(Iterable<String> words) =>
    words.map((w) => w.trim()).where((w) => w.isNotEmpty).join(' ');

Uri kakuyomuSearchUri(NarouSearchQuery query) {
  final exclude = _join(query.excludeWords);
  return Uri.https('kakuyomu.jp', '/search', {
    'q': _join(query.words),
    if (exclude.isNotEmpty) 'ex_q': exclude,
    'order': _kakuyomuOrders[query.order] ?? 'popular',
    if (query.kakuyomuGenres.isNotEmpty)
      'genre_name': query.kakuyomuGenres.join(','),
    if (query.status == 'finished') 'serial_status': 'completed',
    if (query.status == 'ongoing') 'serial_status': 'running',
    if (query.page > 1) 'page': '${query.page}',
  });
}

/// AlphaPolis's search page takes only words; the rest of [query] is
/// applied to what comes back.
Uri alphaPolisSearchUri(NarouSearchQuery query) =>
    Uri.https('www.alphapolis.co.jp', '/search', {
      'category': 'novel',
      'query': _join(query.words),
      if (query.page > 1) 'page': '${query.page}',
    });

String _clean(String? s) => (s ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// Reads the works on a Kakuyomu search page from its `__NEXT_DATA__`.
NarouSearchResult parseKakuyomuSearch(String html, NarouSearchQuery query) {
  final Map<String, dynamic> state;
  final Map<dynamic, dynamic> found;
  try {
    final script = html_parser
        .parse(html)
        .querySelector('script#__NEXT_DATA__')!;
    final data = jsonDecode(script.text) as Map;
    state =
        ((data['props'] as Map)['pageProps'] as Map)['__APOLLO_STATE__']
            as Map<String, dynamic>;
    final root = state['ROOT_QUERY'] as Map;
    found =
        root.entries
                .firstWhere((e) => '${e.key}'.startsWith('searchWorks'))
                .value
            as Map;
  } catch (_) {
    throw const FormatException('Kakuyomu\'s search page has changed.');
  }
  Map<String, dynamic>? deref(Object? ref) {
    final value = ref is Map ? state[ref['__ref']] : null;
    return value is Map<String, dynamic> ? value : null;
  }

  int number(Object? v) => v is num ? v.toInt() : 0;
  DateTime? day(Object? v) => DateTime.tryParse('${v ?? ''}')?.toLocal();
  final novels = <FoundNovel>[];
  for (final node in found['nodes'] as List? ?? const []) {
    final work = deref(node);
    final id = '${work?['id'] ?? ''}';
    if (work == null || id.isEmpty) continue;
    final author = deref(work['author']);
    final catchphrase = _clean(work['catchphrase'] as String?);
    final genre = '${work['genre'] ?? ''}'.toLowerCase();
    final novel = FoundNovel(
      site: NovelSite.kakuyomu,
      ncode: id,
      title: _clean(work['title'] as String?),
      writer: _clean(
        work['alternateAuthorName'] as String? ??
            author?['activityName'] as String? ??
            author?['name'] as String?,
      ),
      story: [
        if (catchphrase.isNotEmpty) catchphrase,
        '${work['introduction'] ?? ''}'.trim(),
      ].join('\n'),
      keywords: [for (final t in work['tagLabels'] as List? ?? const []) '$t'],
      episodes: number(work['publicEpisodeCount']),
      characters: number(work['totalCharacterCount']),
      finished: work['serialStatus'] == 'COMPLETED',
      genreLabel: kakuyomuGenres[genre] ?? (genre.isEmpty ? null : genre),
      points: number(work['totalReviewPoint']),
      firstPublished: day(work['publishedAt']),
      lastUpdate: day(work['lastEpisodePublishedAt']),
    );
    if (query.fits(novel)) novels.add(novel);
  }
  return NarouSearchResult(total: number(found['totalCount']), novels: novels);
}

/// Reads the novels on an AlphaPolis search page. Novels rated R18 are
/// left out: the 18+ switch is about sites made for them.
NarouSearchResult parseAlphaPolisSearch(String html, NarouSearchQuery query) {
  final doc = html_parser.parse(html);
  final sections = doc.querySelectorAll('.section.novels');
  if (sections.isEmpty && doc.querySelector('.contents') == null) {
    throw const FormatException('AlphaPolis\'s search page has changed.');
  }
  final link = RegExp(r'/novel/(\d+/\d+)');
  final digits = RegExp(r'\d[\d,]*');
  final date = RegExp(r'(\d{4})\.(\d{2})\.(\d{2})');
  int number(dom.Element? e) =>
      int.parse((digits.stringMatch(e?.text ?? '') ?? '0').replaceAll(',', ''));
  DateTime? day(dom.Element? e) {
    final m = date.firstMatch(e?.text ?? '');
    return m == null
        ? null
        : DateTime(
            int.parse(m.group(1)!),
            int.parse(m.group(2)!),
            int.parse(m.group(3)!),
          );
  }

  final novels = <FoundNovel>[];
  for (final section in sections) {
    final title = section.querySelector('.content-title .title a');
    final id = link.firstMatch(title?.attributes['href'] ?? '')?.group(1);
    if (title == null || id == null) continue;
    if (section.querySelector('.rating.r18') != null) continue;
    final novel = FoundNovel(
      site: NovelSite.alphapolis,
      ncode: id,
      title: _clean(title.text),
      writer: _clean(section.querySelector('.author a')?.text),
      story: (section.querySelector('.summary')?.text ?? '').trim(),
      keywords: [
        for (final tag in section.querySelectorAll('.tags .tag'))
          _clean(tag.text),
      ],
      episodes: 0,
      characters: number(section.querySelector('.wordcount')),
      finished:
          _clean(section.querySelector('.content-status.complete')?.text) ==
          '完結',
      genreLabel: _clean(
        section.querySelector('.content-statuses a.novels')?.text,
      ),
      firstPublished: day(section.querySelector('.created')),
      lastUpdate: day(section.querySelector('.updated')),
    );
    final text = '${novel.title} ${novel.story} ${novel.keywords.join(' ')}';
    if (query.excludeWords.any((w) => w.isNotEmpty && text.contains(w))) {
      continue;
    }
    if (query.status == 'finished' && !novel.finished) continue;
    if (query.status == 'ongoing' && novel.finished) continue;
    novels.add(novel);
  }
  return NarouSearchResult(
    total: number(doc.querySelector('.paginator .count')),
    novels: novels,
  );
}
