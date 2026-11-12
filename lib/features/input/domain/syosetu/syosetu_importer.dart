import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import 'syosetu_pages.dart';

/// A fetched page: the HTTP status and the body text.
class SyosetuResponse {
  final int status;
  final String body;
  const SyosetuResponse(this.status, this.body);
}

/// Fetches one page. Throws on network failure; returns any HTTP status.
typedef SyosetuFetch = Future<SyosetuResponse> Function(Uri uri);

/// Default fetcher over Dio with a browser-like User-Agent and the R18 age
/// cookie (harmless on ncode.syosetu.com, required on novel18).
SyosetuFetch dioSyosetuFetch({Dio? dio}) {
  final client =
      dio ??
      Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 40),
          responseType: ResponseType.plain,
          followRedirects: true,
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
    return SyosetuResponse(res.statusCode ?? 0, res.data ?? '');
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

  const SyosetuImportResult({
    required this.novel,
    required this.title,
    required this.author,
    required this.outputPath,
    required this.episodeCount,
    required this.missingEpisodes,
    required this.cachedEpisodes,
  });
}

/// Collects every episode of a Narou novel and writes them into one HTML
/// file that [SyosetuHtmlParser] reads, so the rest of the app treats the
/// novel like any other Syosetu HTML input.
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
    this.requestDelay = const Duration(milliseconds: 1500),
    this.maxAttempts = 4,
    Future<void> Function(Duration)? sleep,
  }) : sleep = sleep ?? Future.delayed;

  bool _firstRequest = true;

  /// Imports from a URL or ncode typed by the user.
  Future<SyosetuImportResult> importFromInput(
    String input, {
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) {
    final ref = SyosetuNovelRef.fromUserInput(input);
    if (ref == null) {
      throw SyosetuImportException(
        'That does not look like a Syosetu novel. Paste a link such as '
        'https://ncode.syosetu.com/n1234ab/ or just the code n1234ab.',
      );
    }
    return importNovel(ref, onProgress: onProgress, cancel: cancel);
  }

  /// Imports the novel that a saved page (index or any episode) belongs to.
  /// A saved index page is used as page 1 of the table of contents.
  Future<SyosetuImportResult> importFromSavedHtml(
    String html, {
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) {
    final ref = SyosetuNovelRef.fromHtml(html);
    if (ref == null) {
      throw SyosetuImportException(
        'Could not find which Syosetu novel this page belongs to. '
        'Save the page straight from ncode.syosetu.com, or paste its link.',
      );
    }
    final page = parseIndexPage(html, ncode: ref.ncode);
    return importNovel(
      ref,
      firstIndexPage: page.episodes.isNotEmpty ? page : null,
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  Future<SyosetuImportResult> importNovel(
    SyosetuNovelRef novel, {
    SyosetuIndexPage? firstIndexPage,
    void Function(SyosetuImportProgress)? onProgress,
    SyosetuCancelToken? cancel,
  }) async {
    void report(String phase, int done, int total, String message) =>
        onProgress?.call(SyosetuImportProgress(phase, done, total, message));
    void checkCancel() {
      if (cancel?.isCancelled ?? false) throw SyosetuImportCancelled();
    }

    // ── Table of contents ────────────────────────────────────────────────
    report('index', 0, 0, 'Reading the table of contents…');
    final pages = <SyosetuIndexPage>[];
    var page = firstIndexPage ?? await _fetchIndex(novel, 1, checkCancel);
    pages.add(page);
    final visited = {1};
    while (page.nextPage != null && visited.add(page.nextPage!)) {
      report(
        'index',
        pages.length,
        0,
        'Reading table of contents page ${page.nextPage}…',
      );
      page = await _fetchIndex(novel, page.nextPage!, checkCancel);
      pages.add(page);
    }

    final title = pages.first.title.isEmpty ? novel.ncode : pages.first.title;
    final author = pages.first.author;
    final links = <SyosetuEpisodeLink>[for (final pg in pages) ...pg.episodes];
    final cacheDir = Directory(p.join(workDir.path, novel.ncode));
    await cacheDir.create(recursive: true);

    final episodes = <(int, SyosetuEpisode)>[];
    final missing = <int>[];
    var cached = 0;

    if (links.isEmpty) {
      final story = pages.first.shortStory;
      if (story == null) {
        throw SyosetuImportException(
          'Found no episodes on ${novel.indexUri()}. The novel may have been '
          'deleted, or the page layout has changed.',
        );
      }
      episodes.add((1, story));
    } else {
      // ── Episodes ─────────────────────────────────────────────────────────
      for (var i = 0; i < links.length; i++) {
        checkCancel();
        final link = links[i];
        report(
          'episodes',
          i,
          links.length,
          'Episode ${i + 1} of ${links.length}: ${link.title}',
        );

        final cacheFile = File(p.join(cacheDir.path, '${link.number}.html'));
        SyosetuEpisode? ep;
        if (await cacheFile.exists()) {
          ep = parseEpisodePage(await cacheFile.readAsString());
          if (ep != null) cached++;
        }
        if (ep == null) {
          final res = await _get(novel.episodeUri(link.number), checkCancel);
          if (res != null) {
            ep = parseEpisodePage(res.body);
            if (ep != null) await cacheFile.writeAsString(res.body);
          }
        }
        if (ep == null) {
          missing.add(link.number);
          continue;
        }
        episodes.add((
          link.number,
          ep.title.isEmpty
              ? SyosetuEpisode(title: link.title, bodyHtml: ep.bodyHtml)
              : ep,
        ));
      }
      report('episodes', links.length, links.length, 'Downloaded episodes');
    }

    if (episodes.isEmpty) {
      throw SyosetuImportException(
        'None of the ${links.length} episodes could be downloaded. '
        'Check your connection and try again; finished downloads are kept.',
      );
    }

    // ── Combined file ──────────────────────────────────────────────────────
    report('writing', 0, 0, 'Writing the translation input…');
    final out = File(p.join(workDir.path, '${novel.ncode}.html'));
    await out.writeAsString(
      buildCombinedHtml(
        novel: novel,
        title: title,
        author: author,
        episodes: episodes,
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
    );
  }

  Future<SyosetuIndexPage> _fetchIndex(
    SyosetuNovelRef novel,
    int page,
    void Function() checkCancel,
  ) async {
    final uri = novel.indexUri(page: page);
    final res = await _get(uri, checkCancel);
    if (res == null) {
      throw SyosetuImportException(
        'Could not open $uri. Check the link and your connection.',
      );
    }
    final parsed = parseIndexPage(res.body, ncode: novel.ncode);
    if (!parsed.looksLikeIndex) {
      throw SyosetuImportException(
        '$uri did not look like a novel page. The novel may be deleted, '
        'or Syosetu may have blocked the request.',
      );
    }
    return parsed;
  }

  /// One polite GET. Returns `null` for 404/410 or after the last retry.
  Future<SyosetuResponse?> _get(Uri uri, void Function() checkCancel) async {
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
        'data-source="${novel.episodeUri(number)}">',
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
