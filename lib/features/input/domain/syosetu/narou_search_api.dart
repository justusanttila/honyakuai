import 'dart:convert';

import 'package:dio/dio.dart';

/// Which Narou search API a search goes to.
enum NarouSite {
  /// Shousetsuka ni Narou (api.syosetu.com/novelapi).
  narou,

  /// Nocturne, Moonlight and Midnight (api.syosetu.com/novel18api).
  r18;

  String get apiPath => this == narou ? 'novelapi' : 'novel18api';

  String get host =>
      this == narou ? 'ncode.syosetu.com' : 'novel18.syosetu.com';

  static NarouSite? parse(Object? value) => switch (value) {
    'narou' || 'syosetu' => narou,
    'r18' || 'nocturne' => r18,
    _ => null,
  };
}

/// Narou's genre codes ("genre" parameter), with English names.
const narouGenres = <int, String>{
  101: 'Romance (other world)',
  102: 'Romance (real world)',
  201: 'High fantasy',
  202: 'Low fantasy',
  301: 'Literary',
  302: 'Human drama',
  303: 'Historical',
  304: 'Mystery',
  305: 'Horror',
  306: 'Action',
  307: 'Comedy',
  401: 'VR game',
  402: 'Space',
  403: 'Science fiction',
  404: 'Panic',
  9901: "Children's story",
  9902: 'Poetry',
  9903: 'Essay',
  9904: 'Replay',
  9999: 'Other',
  9801: 'No genre',
};

/// The R18 sites ("nocgenre" parameter), with English names.
const narouR18Sites = <int, String>{
  1: 'Nocturne (for men)',
  2: 'Moonlight (for women)',
  3: 'Moonlight (BL)',
  4: 'Midnight (adult)',
};

/// How results are sorted ("order" parameter), by the names the model uses.
const narouOrders = <String, String>{
  'best_rated': 'hyoka',
  'most_bookmarked': 'favnovelcnt',
  'most_reviewed': 'reviewcnt',
  'daily_ranking': 'dailypoint',
  'weekly_ranking': 'weeklypoint',
  'monthly_ranking': 'monthlypoint',
  'quarterly_ranking': 'quarterpoint',
  'yearly_ranking': 'yearlypoint',
  'recently_updated': 'new',
  'longest': 'lengthdesc',
  'newest': 'ncodedesc',
};

/// Finished or ongoing ("type" parameter).
const narouStatuses = <String, String>{
  'finished': 'er',
  'ongoing': 'r',
  'any': 're',
  'short_story': 't',
};

/// One search: the API's own filters plus an episode range, which the API
/// can't filter by and is applied to what comes back.
class NarouSearchQuery {
  const NarouSearchQuery({
    this.site = NarouSite.narou,
    this.words = const [],
    this.excludeWords = const [],
    this.tagsOnly = false,
    this.genres = const [],
    this.r18Sites = const [],
    this.status = 'any',
    this.order = 'best_rated',
    this.minEpisodes,
    this.maxEpisodes,
    this.reincarnation,
    this.transported,
    this.excludePaused = false,
  });

  final NarouSite site;

  /// Japanese words that must all appear.
  final List<String> words;

  /// Japanese words that must not appear.
  final List<String> excludeWords;

  /// Match [words] and [excludeWords] against the author's tags only,
  /// instead of title, synopsis and tags.
  final bool tagsOnly;
  final List<int> genres;
  final List<int> r18Sites;

  /// A key of [narouStatuses].
  final String status;

  /// A key of [narouOrders].
  final String order;
  final int? minEpisodes;
  final int? maxEpisodes;

  /// true: only 異世界転生 stories; false: none of them.
  final bool? reincarnation;

  /// true: only 異世界転移 stories; false: none of them.
  final bool? transported;

  /// Leave out stories on long hiatus.
  final bool excludePaused;

  /// How many novels to ask for: more when the episode range will drop
  /// some.
  int get fetchCount => minEpisodes != null || maxEpisodes != null ? 100 : 30;

  Map<String, String> toParameters({int? limit}) {
    String join(Iterable<String> ws) =>
        ws.map((w) => w.trim()).where((w) => w.isNotEmpty).join(' ');
    final word = join(words);
    final notWord = join(excludeWords);
    return {
      'out': 'json',
      'lim': '${limit ?? fetchCount}',
      'of': [
        't',
        'n',
        'w',
        's',
        'bg',
        'g',
        'k',
        'gf',
        'gl',
        'nt',
        'e',
        'ga',
        'l',
        'gp',
        'f',
        'r',
        'i',
        'its',
        'iti',
        'ir',
        'ibl',
        'igl',
        if (site == NarouSite.r18) 'ng',
      ].join('-'),
      'order': narouOrders[order] ?? 'hyoka',
      'type': narouStatuses[status] ?? 're',
      if (word.isNotEmpty) 'word': word,
      if (notWord.isNotEmpty) 'notword': notWord,
      if (tagsOnly && (word.isNotEmpty || notWord.isNotEmpty)) 'keyword': '1',
      if (site == NarouSite.narou && genres.isNotEmpty)
        'genre': genres.join('-'),
      if (site == NarouSite.r18 && r18Sites.isNotEmpty)
        'nocgenre': r18Sites.join('-'),
      if (reincarnation == true) 'istensei': '1',
      if (reincarnation == false) 'nottensei': '1',
      if (transported == true) 'istenni': '1',
      if (transported == false) 'nottenni': '1',
      if (excludePaused) 'stop': '1',
    };
  }

  bool fits(NarouNovel novel) =>
      (minEpisodes == null || novel.episodes >= minEpisodes!) &&
      (maxEpisodes == null || novel.episodes <= maxEpisodes!);
}

/// A novel as the search API describes it.
class NarouNovel {
  const NarouNovel({
    required this.site,
    required this.ncode,
    required this.title,
    required this.writer,
    required this.story,
    required this.keywords,
    required this.episodes,
    required this.characters,
    required this.finished,
    this.shortStory = false,
    this.genre,
    this.r18Site,
    this.points = 0,
    this.bookmarks = 0,
    this.reviews = 0,
    this.lastUpdate,
    this.firstPublished,
    this.paused = false,
  });

  final NarouSite site;

  /// Lower case, as the novel's link has it.
  final String ncode;
  final String title;
  final String writer;
  final String story;
  final List<String> keywords;
  final int episodes;
  final int characters;
  final bool finished;
  final bool shortStory;
  final int? genre;
  final int? r18Site;
  final int points;
  final int bookmarks;
  final int reviews;
  /// When the latest chapter was posted.
  final DateTime? lastUpdate;

  /// When the first chapter was posted, so when the story started.
  final DateTime? firstPublished;
  final bool paused;

  /// The novel's table of contents, which the importer takes.
  String get link => 'https://${site.host}/$ncode/';

  String? get genreName =>
      site == NarouSite.r18 ? narouR18Sites[r18Site] : narouGenres[genre];

  /// "finished", "ongoing", "on hiatus" or "short story".
  String get statusLabel => shortStory
      ? 'short story'
      : finished
      ? 'finished'
      : paused
      ? 'on hiatus'
      : 'ongoing';

  static NarouNovel? fromJson(Map<String, dynamic> json, NarouSite site) {
    final ncode = json['ncode'];
    if (ncode is! String || ncode.isEmpty) return null;
    int number(Object? v) =>
        v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    final noveltype = number(json['noveltype']);
    final keywords = '${json['keyword'] ?? ''}'
        .split(RegExp(r'\s+'))
        .where((k) => k.isNotEmpty)
        .toList();
    return NarouNovel(
      site: site,
      ncode: ncode.toLowerCase(),
      title: '${json['title'] ?? ''}',
      writer: '${json['writer'] ?? ''}',
      story: '${json['story'] ?? ''}'.trim(),
      keywords: keywords,
      episodes: noveltype == 2 ? 1 : number(json['general_all_no']),
      characters: number(json['length']),
      // end: 0 is a short story or a finished serial, 1 still running.
      finished: number(json['end']) == 0,
      shortStory: noveltype == 2,
      genre: json.containsKey('genre') ? number(json['genre']) : null,
      r18Site: json.containsKey('nocgenre') ? number(json['nocgenre']) : null,
      points: number(json['global_point']),
      bookmarks: number(json['fav_novel_cnt']),
      reviews: number(json['review_cnt']),
      lastUpdate: DateTime.tryParse('${json['general_lastup'] ?? ''}'),
      firstPublished: DateTime.tryParse('${json['general_firstup'] ?? ''}'),
      paused: number(json['isstop']) == 1,
    );
  }

  /// For saving a search; read back with [fromStored].
  Map<String, dynamic> toJson() => {
    'site': site.name,
    'ncode': ncode,
    'title': title,
    'writer': writer,
    'story': story,
    'keywords': keywords,
    'episodes': episodes,
    'characters': characters,
    'finished': finished,
    'shortStory': shortStory,
    'genre': genre,
    'r18Site': r18Site,
    'points': points,
    'bookmarks': bookmarks,
    'reviews': reviews,
    'lastUpdate': lastUpdate?.toIso8601String(),
    'firstPublished': firstPublished?.toIso8601String(),
    'paused': paused,
  };

  static NarouNovel? fromStored(Map<String, dynamic> json) {
    final site = NarouSite.parse(json['site']);
    final ncode = json['ncode'];
    if (site == null || ncode is! String) return null;
    int number(Object? v) => v is num ? v.toInt() : 0;
    return NarouNovel(
      site: site,
      ncode: ncode,
      title: '${json['title'] ?? ''}',
      writer: '${json['writer'] ?? ''}',
      story: '${json['story'] ?? ''}',
      keywords: [for (final k in json['keywords'] as List? ?? const []) '$k'],
      episodes: number(json['episodes']),
      characters: number(json['characters']),
      finished: json['finished'] == true,
      shortStory: json['shortStory'] == true,
      genre: (json['genre'] as num?)?.toInt(),
      r18Site: (json['r18Site'] as num?)?.toInt(),
      points: number(json['points']),
      bookmarks: number(json['bookmarks']),
      reviews: number(json['reviews']),
      lastUpdate: DateTime.tryParse('${json['lastUpdate'] ?? ''}'),
      firstPublished: DateTime.tryParse('${json['firstPublished'] ?? ''}'),
      paused: json['paused'] == true,
    );
  }

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  /// A compact description for the model.
  String describe({int storyChars = 260}) {
    final s = story.replaceAll(RegExp(r'\s+'), ' ');
    final shortened = s.length > storyChars
        ? '${s.substring(0, storyChars)}…'
        : s;
    return [
      '[${site.name}:$ncode] $title / $writer',
      '${genreName ?? '?'}; $statusLabel; $episodes chapters; '
          '${characters ~/ 1000}k chars; $points points; $bookmarks bookmarks'
          '${firstPublished == null ? '' : '; started ${_day(firstPublished!)}'}'
          '${lastUpdate == null ? '' : '; latest chapter ${_day(lastUpdate!)}'}',
      'Tags: ${keywords.join(' ')}',
      'Synopsis: $shortened',
    ].join('\n');
  }
}

/// What one search found.
class NarouSearchResult {
  const NarouSearchResult({required this.total, required this.novels});

  /// Every novel matching the API filters, before the episode range.
  final int total;
  final List<NarouNovel> novels;
}

/// Calls the Narou search APIs.
class NarouSearchApi {
  NarouSearchApi({Dio? dio, this.pause = const Duration(milliseconds: 500)})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.syosetu.com/',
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

  final Dio _dio;

  /// Wait between two calls, to go easy on the API.
  final Duration pause;
  DateTime? _last;

  Future<NarouSearchResult> search(
    NarouSearchQuery query, {
    CancelToken? cancelToken,
  }) async {
    final last = _last;
    if (last != null) {
      final wait = pause - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    _last = DateTime.now();
    final res = await _dio.get<String>(
      '${query.site.apiPath}/api/',
      queryParameters: query.toParameters(),
      cancelToken: cancelToken,
    );
    return parse(res.data ?? '', query);
  }

  /// Looks one novel up by its ncode; null when the API does not know it.
  Future<NarouNovel?> lookup(
    NarouSite site,
    String ncode, {
    CancelToken? cancelToken,
  }) async {
    const query = NarouSearchQuery();
    final params = query.toParameters(limit: 1)
      ..remove('order')
      ..remove('type')
      ..['ncode'] = ncode.toLowerCase();
    final res = await _dio.get<String>(
      '${site.apiPath}/api/',
      queryParameters: params,
      cancelToken: cancelToken,
    );
    final result = parse(res.data ?? '', NarouSearchQuery(site: site));
    return result.novels.firstOrNull;
  }

  /// Reads the API's answer: a count, then the novels.
  static NarouSearchResult parse(String body, NarouSearchQuery query) {
    final decoded = jsonDecode(body);
    if (decoded is! List || decoded.isEmpty) {
      throw const FormatException('The search API sent no results list.');
    }
    final head = decoded.first;
    final total = head is Map ? (head['allcount'] as num?)?.toInt() ?? 0 : 0;
    final novels = <NarouNovel>[];
    for (final item in decoded.skip(1)) {
      if (item is! Map) continue;
      final novel = NarouNovel.fromJson(
        Map<String, dynamic>.from(item),
        query.site,
      );
      if (novel != null && query.fits(novel)) novels.add(novel);
    }
    return NarouSearchResult(total: total, novels: novels);
  }
}
