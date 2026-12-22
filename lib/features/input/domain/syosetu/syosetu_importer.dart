import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../../../core/utils/book_id.dart';
import '../book_input_parser.dart';
import '../syosetu_html_parser.dart';
import 'chapter_numbers.dart';
import 'kakuyomu_pages.dart';
import 'syosetu_pages.dart';

/// Reads [novel]'s table of contents page with its site's parser.
SyosetuIndexPage parseIndexPageOf(SyosetuNovelRef novel, String html) =>
    novel.isKakuyomu
    ? parseKakuyomuWorkPage(html, workId: novel.ncode)
    : parseIndexPage(html, ncode: novel.ncode);

/// Reads an episode page of [novel] with its site's parser.
SyosetuEpisode? parseEpisodePageOf(SyosetuNovelRef novel, String html) =>
    novel.isKakuyomu ? parseKakuyomuEpisodePage(html) : parseEpisodePage(html);

/// A fetched page: the HTTP status and the body text.
class SyosetuResponse {
  final int status;
  final String body;

  /// The `Location` header of a redirect.
  final String? location;

  /// The address that answered, after any redirects the importer followed.
  final Uri? uri;

  const SyosetuResponse(this.status, this.body, {this.location, this.uri});

  bool get isRedirect =>
      location != null && const {301, 302, 303, 307, 308}.contains(status);

  SyosetuResponse at(Uri finalUri) =>
      SyosetuResponse(status, body, location: location, uri: finalUri);
}

/// Fetches one page without following redirects. Throws on network
/// failure; returns any HTTP status.
typedef SyosetuFetch = Future<SyosetuResponse> Function(Uri uri);

/// Default fetcher over Dio with a browser-like User-Agent and the R18 age
/// cookie (harmless on ncode.syosetu.com, required on novel18). Redirects
/// are left to the importer, so that each hop keeps the cookie and the
/// polite delay, and the importer learns which site holds the novel.
SyosetuFetch dioSyosetuFetch({Dio? dio}) {
  final client =
      dio ??
      Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 40),
          responseType: ResponseType.plain,
          followRedirects: false,
          validateStatus: (_) => true,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (compatible; HonyakuAI/0.1; '
                'personal translation tool)',
            'Accept': 'text/html,application/xhtml+xml',
            'Accept-Language': 'ja,en;q=0.5',
            'Cookie': 'over18=yes',
          },
        ),
      );
  return (uri) async {
    final res = await client.getUri<String>(uri);
    return SyosetuResponse(
      res.statusCode ?? 0,
      res.data ?? '',
      location: res.headers.value('location'),
    );
  };
}

class SyosetuImportCancelled implements Exception {
  @override
  String toString() => 'Import cancelled';
}

class SyosetuImportException implements Exception {
  final String message;
  SyosetuImportException(this.message);
  @override
  String toString() => message;
}

/// Lets the UI stop an import between requests.
class SyosetuCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class SyosetuImportProgress {
  /// 'index' while reading the table of contents, 'episodes' while
  /// downloading episodes, 'writing' at the end.
  final String phase;
  final int done;
  final int total;
  final String message;

  const SyosetuImportProgress(this.phase, this.done, this.total, this.message);

  double? get fraction => total <= 0 ? null : done / total;
}

class SyosetuImportResult {
  final SyosetuNovelRef novel;
  final String title;
  final String? author;

  /// The chapters this import downloaded, with their numbers on the site.
  final List<(int, SyosetuEpisode)> episodes;

  /// How many chapters the book has with them.
  final int episodeCount;

  /// Episodes listed on the index that could not be downloaded.
  final List<int> missingEpisodes;

  /// Episodes served from the local cache rather than downloaded again.
  final int cachedEpisodes;

  /// Chapters the library had already.
  final int keptEpisodes;

  /// Episodes listed on the novel's table of contents.
  final int listedEpisodes;

  /// Listed episodes before the book's first one, left out on
  /// purpose by starting the import at a later chapter.
  final int skippedEpisodes;

  const SyosetuImportResult({
    required this.novel,
    required this.title,
    required this.author,
    this.episodes = const [],
    required this.episodeCount,
    required this.missingEpisodes,
    required this.cachedEpisodes,
    this.keptEpisodes = 0,
    this.skippedEpisodes = 0,
    int? listedEpisodes,
  }) : listedEpisodes = listedEpisodes ?? episodeCount;

  /// The same without the chapters' text, to keep once they are stored.
  SyosetuImportResult withoutText() => SyosetuImportResult(
    novel: novel,
    title: title,
    author: author,
    episodeCount: episodeCount,
    missingEpisodes: missingEpisodes,
    cachedEpisodes: cachedEpisodes,
    keptEpisodes: keptEpisodes,
    skippedEpisodes: skippedEpisodes,
    listedEpisodes: listedEpisodes,
  );

  /// The chapters as the app stores them, placed in the book from [from] on.
  /// Read on a worker isolate: parsing a whole novel here would stall the
  /// screen.
  Future<BookParseResult> parsed({int from = 0}) {
    final (novel, title, author, episodes) = (
      this.novel,
      this.title,
      this.author,
      this.episodes,
    );
    return Isolate.run(
      () => SyosetuHtmlParser().parseContent(
        buildCombinedHtml(
          novel: novel,
          title: title,
          author: author,
          episodes: episodes,
        ),
        from: from,
      ),
    );
  }

  /// Episodes this import added to the book.
  int get addedEpisodes => episodeCount - keptEpisodes;

  /// Listed episodes after the book's last one, still to be loaded.
  /// Episodes that failed to download are not counted.
  int get remainingEpisodes =>
      (listedEpisodes - episodeCount - missingEpisodes.length - skippedEpisodes)
          .clamp(0, listedEpisodes);
}

/// Downloads the episodes of a novel for the library to store.
///
/// An import can stop after the first few episodes. When the library has the
/// novel already ([held]), only the episodes after its last one are
/// downloaded, so its chapters keep their places and translations.
///
/// It fetches politely: one request at a time with [requestDelay] between
/// requests and a few retries with backoff on 429/5xx/network errors. The
/// pages it downloaded wait in [workDir] until the chapters are stored
/// ([clearPages]), so an import that was stopped goes on where it was.
class SyosetuImporter {
  final SyosetuFetch fetch;
  final Directory workDir;
  final Duration requestDelay;
  final int maxAttempts;
  final Future<void> Function(Duration) sleep;

  /// What the library has of a book, by its id.
  Future<HeldChapters?> Function(String bookId)? held;

  SyosetuImporter({
    required this.fetch,
    required this.workDir,
    this.requestDelay = const Duration(milliseconds: 500),
    this.maxAttempts = 4,
    this.held,
    Future<void> Function(Duration)? sleep,
  }) : sleep = sleep ?? Future.delayed;

  bool _firstRequest = true;

  /// Imports from a URL or ncode typed by the user.
  Future<SyosetuImportResult> importFromInput(
    String input, {
    int? maxNewEpisodes,
    int firstEpisode = 1,
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) {
    final ref = SyosetuNovelRef.fromUserInput(input);
    if (ref == null) {
      throw SyosetuImportException(
        'That does not look like a novel on Syosetu or Kakuyomu. Paste a '
        'link from Narou (ncode.syosetu.com), Nocturne, Moonlight or '
        'Midnight (novel18.syosetu.com) or Kakuyomu (kakuyomu.jp/works/…), '
        'or just the code, such as n1234ab.',
      );
    }
    return importNovel(
      ref,
      maxNewEpisodes: maxNewEpisodes,
      firstEpisode: firstEpisode,
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  /// Imports the novel that a saved page (index or any episode) belongs to.
  /// A saved index page is used as page 1 of the table of contents.
  Future<SyosetuImportResult> importFromSavedHtml(
    String html, {
    int? maxNewEpisodes,
    int firstEpisode = 1,
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) {
    final ref = SyosetuNovelRef.fromHtml(html);
    if (ref == null) {
      throw SyosetuImportException(
        'Could not find which novel this page belongs to. Save the page '
        'straight from ncode.syosetu.com, novel18.syosetu.com or '
        'kakuyomu.jp, or paste its link.',
      );
    }
    final page = parseIndexPageOf(ref, html);
    return importNovel(
      ref,
      firstIndexPage: page.episodes.isNotEmpty ? page : null,
      maxNewEpisodes: maxNewEpisodes,
      firstEpisode: firstEpisode,
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  /// Deletes the pages downloaded for [novel], once its chapters are
  /// stored.
  Future<void> clearPages(SyosetuNovelRef novel) async {
    final dir = Directory(p.join(workDir.path, novel.fileKey));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// The chapter of [novel] at [page], or null when the site no longer has
  /// it. Throws [SyosetuImportException] when the site can't be reached.
  Future<SyosetuEpisode?> chapterAt(SyosetuNovelRef novel, Uri page) async {
    _unreachable = false;
    final res = await _get(page, () {});
    if (res == null) {
      if (_unreachable) {
        throw SyosetuImportException(
          'Could not open $page. Check your connection and try again.',
        );
      }
      return null;
    }
    final episode = parseEpisodePageOf(novel, res.body);
    return episode == null
        ? null
        : SyosetuEpisode(
            title: episode.title,
            bodyHtml: episode.bodyHtml,
            source: '$page',
          );
  }

  /// Whether the last request got no answer after every retry.
  bool _unreachable = false;

  /// Imports [novel]. [maxNewEpisodes] stops after that many episodes not
  /// yet in the library (the first ones of a new import); `null`
  /// takes them all. A new import with [firstEpisode] above 1 skips the
  /// chapters before it (ones the reader has read elsewhere); the chapters
  /// keep their numbers, and loading more later goes on after the last.
  Future<SyosetuImportResult> importNovel(
    SyosetuNovelRef requested, {
    SyosetuIndexPage? firstIndexPage,
    int? maxNewEpisodes,
    int firstEpisode = 1,
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) async {
    void report(String phase, int done, int total, String message) =>
        onProgress?.call(SyosetuImportProgress(phase, done, total, message));
    void checkCancel() {
      if (cancel?.isCancelled ?? false) throw SyosetuImportCancelled();
    }

    // A bare ncode is tried on Narou, and a saved R18 page may name its
    // Narou address; the site redirects, and later requests go straight to
    // the host that answered.
    var novel = requested;
    void follow(SyosetuResponse res) {
      final host = res.uri?.host.toLowerCase();
      if (host == null || host == novel.host) return;
      if (host == SyosetuNovelRef.generalHost ||
          host == SyosetuNovelRef.r18Host) {
        novel = novel.onHost(host);
      }
    }

    // ── Table of contents ────────────────────────────────────────────────
    report('index', 0, 0, 'Reading the table of contents…');
    final previous = await held?.call(webNovelBookId(novel.fileKey));
    var after = previous?.last ?? 0;
    final from = previous == null ? firstEpisode : 1;
    bool isNew(SyosetuEpisodeLink l) => l.number > after && l.number >= from;

    // Only the pages with the chapters wanted are read: a novel of
    // thousands has dozens of them, each a request with its delay.
    final pages = <SyosetuIndexPage>[];
    final startPage = novel.isKakuyomu
        ? 1
        : (math.max(after, from) - 1) ~/ SyosetuIndexPage.episodesPerPage + 1;
    if (startPage > 1) {
      Future<SyosetuIndexPage?> read() => _startPage(
        novel,
        startPage,
        math.max(after, from),
        checkCancel,
        follow,
      );
      final host = novel.host;
      var start = await read();
      // The site sent it on to another host, which may lose the page.
      if (start == null && novel.host != host) start = await read();
      if (start != null) pages.add(start);
    }
    final visited = {pages.isEmpty ? 1 : startPage};
    if (pages.isEmpty) {
      pages.add(
        firstIndexPage ?? await _fetchIndex(novel, 1, checkCancel, follow),
      );
    }
    bool enough() =>
        maxNewEpisodes != null &&
        pages.fold(0, (n, page) => n + page.episodes.where(isNew).length) >=
            maxNewEpisodes;
    // The page asked for is past the last one: nothing there is new.
    final past = startPage > (pages.first.lastPage ?? startPage);
    // Without a link to the last page, only reading on tells how many
    // chapters there are.
    while (!((enough() || past) && pages.last.lastPage != null) &&
        pages.last.nextPage != null &&
        visited.add(pages.last.nextPage!)) {
      final next = pages.last.nextPage!;
      report('index', pages.length, 0, 'Reading table of contents page $next…');
      pages.add(await _fetchIndex(novel, next, checkCancel, follow));
    }

    final title = pages.first.title.isEmpty ? novel.ncode : pages.first.title;
    final author = pages.first.author;
    final allLinks = <SyosetuEpisodeLink>[
      for (final pg in pages) ...pg.episodes,
    ];
    // Kakuyomu's numbers move when a chapter is put in between or taken
    // out; the last chapter's page says where to go on.
    final lastUrl = previous?.lastUrl;
    if (novel.isKakuyomu && lastUrl != null) {
      after =
          allLinks
              .where((link) => '${novel.episodeUriOf(link)}' == lastUrl)
              .firstOrNull
              ?.number ??
          after;
    }
    // How many chapters the novel has. Narou numbers them without gaps, so
    // where the reading stopped early, the last page's last number says it.
    var listed = allLinks.fold(0, (n, link) => math.max(n, link.number));
    final lastPage = pages.last.nextPage == null ? null : pages.last.lastPage;
    if (lastPage != null) {
      report('index', pages.length, 0, 'Counting the chapters…');
      final last = await _fetchIndex(novel, lastPage, checkCancel, follow);
      listed = last.episodes.fold(listed, (n, l) => math.max(n, l.number));
    }
    var newLinks = allLinks.where(isNew).toList();
    if (newLinks.isEmpty && allLinks.isNotEmpty && previous == null) {
      throw SyosetuImportException(
        'This novel has $listed chapters, so there is no chapter '
        '$firstEpisode to start at.',
      );
    }
    if (maxNewEpisodes != null && newLinks.length > maxNewEpisodes) {
      newLinks = newLinks.sublist(0, maxNewEpisodes < 0 ? 0 : maxNewEpisodes);
    }
    final links = newLinks;
    final cacheDir = Directory(p.join(workDir.path, novel.fileKey));
    await cacheDir.create(recursive: true);

    final episodes = <(int, SyosetuEpisode)>[];
    final missing = <int>[];
    var cached = 0;

    if (allLinks.isEmpty) {
      final story = pages.first.shortStory;
      if (story == null) {
        throw SyosetuImportException(
          'Found no chapters on ${novel.indexUri()}. The novel may have been '
          'deleted, or the page layout has changed.',
        );
      }
      if (previous == null) episodes.add((1, story));
    } else if (links.isNotEmpty) {
      // ── Episodes ─────────────────────────────────────────────────────────
      for (var i = 0; i < links.length; i++) {
        checkCancel();
        final link = links[i];
        report(
          'episodes',
          i,
          links.length,
          'Chapter ${link.number} of $listed: '
              '${link.title}',
        );

        final cacheFile = File(
          p.join(cacheDir.path, '${link.id ?? link.number}.html'),
        );
        SyosetuEpisode? ep;
        if (await cacheFile.exists()) {
          ep = parseEpisodePageOf(novel, await cacheFile.readAsString());
          if (ep != null) cached++;
        }
        if (ep == null) {
          final res = await _get(novel.episodeUriOf(link), checkCancel);
          if (res != null) {
            follow(res);
            ep = parseEpisodePageOf(novel, res.body);
            if (ep != null) await cacheFile.writeAsString(res.body);
          }
        }
        if (ep == null) {
          missing.add(link.number);
          continue;
        }
        episodes.add((
          link.number,
          SyosetuEpisode(
            title: ep.title.isEmpty ? link.title : ep.title,
            bodyHtml: ep.bodyHtml,
            source: novel.isKakuyomu ? '${novel.episodeUriOf(link)}' : null,
          ),
        ));
      }
      report('episodes', links.length, links.length, 'Downloaded chapters');
    }

    if (episodes.isEmpty && links.isNotEmpty) {
      throw SyosetuImportException(
        'None of the ${links.length} chapters could be downloaded. '
        'Check your connection and try again; finished downloads are kept.',
      );
    }

    final kept = previous?.count ?? 0;
    final total = kept + episodes.length;
    report('writing', 0, 0, 'Adding the chapters to the library…');
    return SyosetuImportResult(
      novel: novel,
      title: title,
      author: author,
      episodes: episodes,
      episodeCount: total,
      missingEpisodes: missing,
      cachedEpisodes: cached,
      keptEpisodes: kept,
      skippedEpisodes:
          (previous?.first ?? episodes.map((e) => e.$1).firstOrNull ?? 1) - 1,
      listedEpisodes: allLinks.isEmpty ? total : listed,
    );
  }

  /// Table of contents page [page], where episode [number] should be. Null
  /// when it isn't there (chapters were deleted on the site, or it has fewer
  /// than asked for), and the contents are then read from the start.
  Future<SyosetuIndexPage?> _startPage(
    SyosetuNovelRef novel,
    int page,
    int number,
    void Function() checkCancel,
    void Function(SyosetuResponse) follow,
  ) async {
    final res = await _get(novel.indexUri(page: page), checkCancel);
    if (res == null) return null;
    follow(res);
    final parsed = parseIndexPageOf(novel, res.body);
    return parsed.episodes.any((link) => link.number == number) ? parsed : null;
  }

  Future<SyosetuIndexPage> _fetchIndex(
    SyosetuNovelRef novel,
    int page,
    void Function() checkCancel,
    void Function(SyosetuResponse) follow,
  ) async {
    final uri = novel.indexUri(page: page);
    final res = await _get(uri, checkCancel);
    if (res == null) {
      throw SyosetuImportException(
        'Could not open $uri. Check the link and your connection.',
      );
    }
    follow(res);
    final parsed = parseIndexPageOf(novel, res.body);
    if (!parsed.looksLikeIndex) {
      throw SyosetuImportException(
        '$uri did not look like a novel page. The novel may be deleted, '
        'or Syosetu may have blocked the request.',
      );
    }
    return parsed;
  }

  /// One polite GET, following redirects between Syosetu sites (each hop
  /// is a request of its own, with the usual delay). Returns `null` for
  /// 404/410 or after the last retry; the response's `uri` is where it
  /// ended up.
  Future<SyosetuResponse?> _get(Uri uri, void Function() checkCancel) async {
    var current = uri;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      final res = await _getOnce(current, checkCancel);
      if (res == null) return null;
      if (!res.isRedirect) return res.at(current);
      final next = current.resolve(res.location!.trim());
      if (next.path.contains('/redirect/ageauth')) {
        throw SyosetuImportException(
          'Syosetu asked for an age check before opening $uri. The app '
          'answers it with the over18 cookie; if this keeps happening, '
          'the site may have changed how the check works.',
        );
      }
      if (SyosetuNovelRef.readingHostFor(next.host) == null) return null;
      current = next;
    }
    return null;
  }

  static const maxRedirects = 5;

  Future<SyosetuResponse?> _getOnce(
    Uri uri,
    void Function() checkCancel,
  ) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      checkCancel();
      if (!_firstRequest) await sleep(requestDelay);
      _firstRequest = false;
      checkCancel();

      SyosetuResponse? res;
      try {
        res = await fetch(uri);
      } on SocketException {
        res = null;
      } on DioException {
        res = null;
      } on TimeoutException {
        res = null;
      }

      if (res != null) {
        if (res.status >= 200 && res.status < 300) return res;
        if (res.isRedirect) return res;
        if (res.status == 404 || res.status == 410) return null;
        final retryable = res.status == 429 || res.status >= 500;
        if (!retryable) return null;
      }
      if (attempt < maxAttempts) {
        // 3s, 6s, 12s… on top of the normal delay.
        await sleep(Duration(seconds: 3 * (1 << (attempt - 1))));
      }
    }
    _unreachable = true;
    return null;
  }
}

String _escapeText(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _escapeAttr(String s) => _escapeText(s).replaceAll('"', '&quot;');

/// Puts [episodes] together as [SyosetuHtmlParser] reads them: one
/// `article.p-novel` per episode with the episode's original body divs.
String buildCombinedHtml({
  required SyosetuNovelRef novel,
  required String title,
  required String? author,
  required List<(int, SyosetuEpisode)> episodes,
}) {
  final b = StringBuffer()
    ..writeln('<!DOCTYPE html>')
    ..writeln('<html lang="ja">')
    ..writeln('<head>')
    ..writeln('<meta charset="utf-8">')
    ..writeln('<title>${_escapeText(title)}</title>');
  if (author != null) {
    b.writeln('<meta name="author" content="${_escapeAttr(author)}">');
  }
  b
    ..writeln('<link rel="canonical" href="${novel.indexUri()}">')
    ..writeln('</head>')
    ..writeln('<body>');
  for (final (number, ep) in episodes) {
    b
      ..writeln(
        '<article class="p-novel" data-episode="$number" '
        'data-source="${_escapeAttr(ep.source ?? '${novel.episodeUri(number)}')}">',
      )
      ..writeln(
        '<h1 class="p-novel__title p-novel__title--rensai">'
        '${_escapeText(ep.title)}</h1>',
      )
      ..writeln('<div class="p-novel__body">')
      ..writeln(ep.bodyHtml.trim())
      ..writeln('</div>')
      ..writeln('</article>');
  }
  b
    ..writeln('</body>')
    ..writeln('</html>');
  return b.toString();
}
