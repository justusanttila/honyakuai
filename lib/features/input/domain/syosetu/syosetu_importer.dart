import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;

import '../../../../services/app_logger.dart';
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

  /// The combined HTML file in the app's Syosetu HTML format, ready to be
  /// opened as a translation job.
  final String outputPath;
  final int episodeCount;

  /// Episodes listed on the index that could not be downloaded.
  final List<int> missingEpisodes;

  /// Episodes served from the local cache rather than downloaded again.
  final int cachedEpisodes;

  /// Episodes taken over unchanged from an earlier import of the novel.
  final int keptEpisodes;

  /// Episodes listed on the novel's table of contents.
  final int listedEpisodes;

  /// Listed episodes before the first one in the file, left out on
  /// purpose by starting the import at a later chapter.
  final int skippedEpisodes;

  const SyosetuImportResult({
    required this.novel,
    required this.title,
    required this.author,
    required this.outputPath,
    required this.episodeCount,
    required this.missingEpisodes,
    required this.cachedEpisodes,
    this.keptEpisodes = 0,
    this.skippedEpisodes = 0,
    int? listedEpisodes,
  }) : listedEpisodes = listedEpisodes ?? episodeCount;

  /// Episodes this import added to the file.
  int get addedEpisodes => episodeCount - keptEpisodes;

  /// Listed episodes after the last one in the file, still to be loaded.
  /// Episodes that failed to download are not counted.
  int get remainingEpisodes =>
      (listedEpisodes - episodeCount - missingEpisodes.length - skippedEpisodes)
          .clamp(0, listedEpisodes);
}

/// What an earlier import wrote: the episodes in the combined file, in
/// order, and how many the table of contents listed then.
class SyosetuCombinedFile {
  final List<(int, SyosetuEpisode)> episodes;
  final int? listedEpisodes;

  const SyosetuCombinedFile({required this.episodes, this.listedEpisodes});

  int get lastEpisode => episodes.isEmpty
      ? 0
      : episodes.map((e) => e.$1).reduce((a, b) => a > b ? a : b);

  /// Reads a file written by [buildCombinedHtml].
  static SyosetuCombinedFile parse(String html) {
    final doc = html_parser.parse(html);
    final episodes = <(int, SyosetuEpisode)>[];
    for (final article in doc.querySelectorAll('article.p-novel')) {
      final number = int.tryParse(article.attributes['data-episode'] ?? '');
      final body = article.querySelector('div.p-novel__body');
      if (number == null || body == null) continue;
      episodes.add((
        number,
        SyosetuEpisode(
          title: article.querySelector('h1.p-novel__title')?.text.trim() ?? '',
          bodyHtml: body.innerHtml,
          source: article.attributes['data-source'],
        ),
      ));
    }
    final listed = int.tryParse(
      doc
              .querySelector('meta[name="$listedEpisodesMeta"]')
              ?.attributes['content'] ??
          '',
    );
    return SyosetuCombinedFile(episodes: episodes, listedEpisodes: listed);
  }

  /// Reads [file] on a worker isolate: a novel's file holds every
  /// chapter, and parsing it here would stall the screen.
  static Future<SyosetuCombinedFile?> read(File file) async {
    if (!await file.exists()) return null;
    final path = file.path;
    try {
      return await Isolate.run(() => _readSync(path));
    } catch (e, stack) {
      AppLogger().w(
        'Could not read the imported novel file $path; '
        'treating it as not imported',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  }

  static SyosetuCombinedFile? _readSync(String path) {
    final parsed = parse(File(path).readAsStringSync());
    return parsed.episodes.isEmpty ? null : parsed;
  }
}

/// Meta tag in the combined file holding the table of contents' episode
/// count at the last import.
const listedEpisodesMeta = 'honyakuai-listed-episodes';

/// Collects the episodes of a Narou novel and writes them into one HTML
/// file that [SyosetuHtmlParser] reads, so the rest of the app treats the
/// novel like any other Syosetu HTML input.
///
/// An import can stop after the first few episodes. When the novel was
/// imported before, the episodes already in its file are kept as they are
/// and only later episodes are added after them, so the chapters of a book
/// made from the file keep their numbers and translations.
///
/// It fetches politely: one request at a time with [requestDelay] between
/// requests, a few retries with backoff on 429/5xx/network errors, and a
/// per-novel cache of downloaded episodes so a rerun only fetches what is
/// new or failed last time.
class SyosetuImporter {
  final SyosetuFetch fetch;
  final Directory workDir;
  final Duration requestDelay;
  final int maxAttempts;
  final Future<void> Function(Duration) sleep;

  SyosetuImporter({
    required this.fetch,
    required this.workDir,
    this.requestDelay = const Duration(milliseconds: 500),
    this.maxAttempts = 4,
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

  /// The combined file of the novel named by [fileKey]
  /// ([SyosetuNovelRef.fileKey]), where every import writes it.
  File combinedFile(String fileKey) =>
      File(p.join(workDir.path, '$fileKey.html'));

  /// What an earlier import of [fileKey] holds, or `null` when there is
  /// none.
  Future<SyosetuCombinedFile?> previousImport(String fileKey) =>
      SyosetuCombinedFile.read(combinedFile(fileKey));

  /// Imports [novel]. [maxNewEpisodes] stops after that many episodes not
  /// yet in the novel's file (the first ones of a new import); `null`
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
    final previous = await previousImport(novel.fileKey);
    var kept = previous?.episodes ?? const <(int, SyosetuEpisode)>[];
    final after = previous?.lastEpisode ?? 0;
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

    final episodes = <(int, SyosetuEpisode)>[...kept];
    final missing = <int>[];
    var cached = 0;

    if (allLinks.isEmpty) {
      kept = const [];
      episodes.clear();
      final story = pages.first.shortStory;
      if (story == null) {
        throw SyosetuImportException(
          'Found no chapters on ${novel.indexUri()}. The novel may have been '
          'deleted, or the page layout has changed.',
        );
      }
      episodes.add((1, story));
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

    if (episodes.length == kept.length && links.isNotEmpty) {
      throw SyosetuImportException(
        'None of the ${links.length} chapters could be downloaded. '
        'Check your connection and try again; finished downloads are kept.',
      );
    }

    // ── Combined file ──────────────────────────────────────────────────────
    report('writing', 0, 0, 'Writing the translation input…');
    final out = combinedFile(novel.fileKey);
    await out.writeAsString(
      buildCombinedHtml(
        novel: novel,
        title: title,
        author: author,
        episodes: episodes,
        listedEpisodes: allLinks.isEmpty ? null : listed,
      ),
    );

    return SyosetuImportResult(
      novel: novel,
      title: title,
      author: author,
      outputPath: out.path,
      episodeCount: episodes.length,
      missingEpisodes: missing,
      cachedEpisodes: cached,
      keptEpisodes: kept.length,
      skippedEpisodes: episodes.isEmpty
          ? 0
          : episodes.map((e) => e.$1).reduce(math.min) - 1,
      listedEpisodes: allLinks.isEmpty ? episodes.length : listed,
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
    return null;
  }
}

String _escapeText(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _escapeAttr(String s) => _escapeText(s).replaceAll('"', '&quot;');

/// Builds the single-file Syosetu HTML that [SyosetuHtmlParser] reads: one
/// `article.p-novel` per episode with the episode's original body divs.
String buildCombinedHtml({
  required SyosetuNovelRef novel,
  required String title,
  required String? author,
  required List<(int, SyosetuEpisode)> episodes,
  int? listedEpisodes,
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
  if (listedEpisodes != null) {
    b.writeln('<meta name="$listedEpisodesMeta" content="$listedEpisodes">');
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

/// The novel a book made by a Syosetu import comes from, read from its
/// file; `null` for any other book.
Future<SyosetuNovelRef?> syosetuNovelOfFile(String? path) {
  if (path == null || !path.toLowerCase().endsWith('.html')) {
    return Future.value();
  }
  return _fileFact('novel', path, _novelOfFileSync);
}

SyosetuNovelRef? _novelOfFileSync(String path) {
  final html = File(path).readAsStringSync();
  if (!html.contains(listedEpisodesMeta) && !html.contains('data-episode=')) {
    return null;
  }
  // A file the app wrote names the novel in its head; the rest is chapters.
  final head = _headOf(html);
  if (head != null) {
    final canonical = RegExp(
      r'<link rel="canonical" href="([^"]+)"',
    ).firstMatch(head);
    final ref = canonical == null
        ? null
        : SyosetuNovelRef.fromUserInput(canonical.group(1)!);
    // Files written before R18 novels moved hosts may name the general
    // one; the full read below finds the right host for them.
    if (ref != null &&
        (ref.isR18 ||
            ref.isKakuyomu ||
            !html.contains(SyosetuNovelRef.r18Host))) {
      return ref;
    }
  }
  return SyosetuNovelRef.fromHtml(html);
}

/// The `<head>` of a file [buildCombinedHtml] wrote, or `null`.
String? _headOf(String html) {
  final end = html.indexOf('</head>');
  if (end < 0 || end > 64 * 1024) return null;
  return html.substring(0, end);
}

/// The first and last chapter numbers in a web novel's combined file, or
/// `null` when [path] is not one. A novel imported from a later chapter
/// starts above 1.
Future<({int first, int last})?> webNovelChapterRange(String? path) {
  if (path == null || !path.toLowerCase().endsWith('.html')) {
    return Future.value();
  }
  return _fileFact('range', path, _chapterRangeSync);
}

({int first, int last})? _chapterRangeSync(String path) {
  final html = File(path).readAsStringSync();
  int? first;
  var last = 0;
  for (final m in RegExp(r'data-episode="(\d+)"').allMatches(html)) {
    final n = int.parse(m.group(1)!);
    if (first == null || n < first) first = n;
    if (n > last) last = n;
  }
  return first == null ? null : (first: first, last: last);
}

/// How many chapters the site listed when a web novel's combined file was
/// last written, or `null` when [path] does not say.
Future<int?> listedEpisodesOfFile(String? path) {
  if (path == null || !path.toLowerCase().endsWith('.html')) {
    return Future.value();
  }
  return _fileFact('listed', path, _listedEpisodesSync);
}

int? _listedEpisodesSync(String path) {
  final html = File(path).readAsStringSync();
  final head = _headOf(html);
  if (head != null) {
    final meta = RegExp(
      '<meta name="$listedEpisodesMeta" content="(\\d+)"',
    ).firstMatch(head);
    if (meta != null) return int.parse(meta.group(1)!);
  }
  return SyosetuCombinedFile.parse(html).listedEpisodes;
}

/// What was read from web novel files, by kind and path, with the file's
/// size and time when read. A novel's file holds every chapter, so reading
/// it again each time a book opens made big books slow to open.
final _fileFacts =
    <String, ({DateTime modified, int size, Future<Object?> value})>{};

/// [read] of the file at [path], worked out on a worker isolate so the
/// screen never waits for it, and kept until the file changes. `null` when
/// the file is missing or cannot be read.
Future<T?> _fileFact<T extends Object>(
  String kind,
  String path,
  T? Function(String path) read,
) async {
  try {
    final stat = await FileStat.stat(path);
    if (stat.type == FileSystemEntityType.notFound) return null;
    final key = '$kind\n$path';
    final known = _fileFacts[key];
    if (known != null &&
        known.modified == stat.modified &&
        known.size == stat.size) {
      return await known.value as T?;
    }
    final value = Isolate.run(() => read(path));
    _fileFacts[key] = (modified: stat.modified, size: stat.size, value: value);
    try {
      return await value;
    } catch (e, stack) {
      if (identical(_fileFacts[key]?.value, value)) _fileFacts.remove(key);
      AppLogger().w(
        'Could not read the $kind of $path',
        error: e,
        stackTrace: stack,
      );
      return null;
    }
  } catch (e, stack) {
    AppLogger().w('Could not look at $path', error: e, stackTrace: stack);
    return null;
  }
}
