import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Where a web novel lives: on Shousetsuka ni Narou or on Kakuyomu.
///
/// `ncode.syosetu.com` hosts general novels (Narou); `novel18.syosetu.com`
/// hosts the R18 sites (Nocturne, Moonlight, Midnight) and needs an age
/// cookie. Each site redirects a novel of the other one to the right host.
/// On `kakuyomu.jp` the [ncode] is the work id (a long number).
class SyosetuNovelRef {
  final String host;

  /// The novel's code on its site: a Narou ncode like `n9669bk`, or a
  /// Kakuyomu work id.
  final String ncode;

  const SyosetuNovelRef({required this.host, required this.ncode});

  static const generalHost = 'ncode.syosetu.com';
  static const r18Host = 'novel18.syosetu.com';
  static const kakuyomuHost = 'kakuyomu.jp';

  bool get isR18 => host == r18Host;

  bool get isKakuyomu => host == kakuyomuHost;

  /// The site's name as people know it.
  String get siteName => isKakuyomu
      ? 'Kakuyomu'
      : isR18
      ? 'Nocturne'
      : 'Syosetu';

  /// Names the novel's combined file and download cache. Narou keeps the
  /// bare ncode, as earlier imports did.
  String get fileKey => isKakuyomu ? 'kakuyomu-$ncode' : ncode;

  /// The same novel on [newHost].
  SyosetuNovelRef onHost(String newHost) =>
      SyosetuNovelRef(host: newHost, ncode: ncode);

  /// The novel's table of contents (or the story itself for a short story).
  /// Kakuyomu shows the whole table of contents on one page.
  Uri indexUri({int page = 1}) => isKakuyomu
      ? Uri.https(host, '/works/$ncode')
      : Uri.https(host, '/$ncode/', page > 1 ? {'p': '$page'} : null);

  /// A Narou episode by its number.
  Uri episodeUri(int number) => Uri.https(host, '/$ncode/$number/');

  /// The page of an episode listed on the table of contents.
  Uri episodeUriOf(SyosetuEpisodeLink link) => isKakuyomu
      ? Uri.https(host, '/works/$ncode/episodes/${link.id}')
      : episodeUri(link.number);

  @override
  bool operator ==(Object other) =>
      other is SyosetuNovelRef && other.host == host && other.ncode == ncode;

  @override
  int get hashCode => Object.hash(host, ncode);

  @override
  String toString() => indexUri().toString();

  /// Subdomains whose links to a novel mean an R18 novel: the reading host,
  /// the Nocturne / Moonlight / Midnight portals and the R18 comment pages.
  static const _r18Hosts = {
    'novel18.syosetu.com',
    'noc.syosetu.com',
    'mnlt.syosetu.com',
    'mid.syosetu.com',
    'novelcom18.syosetu.com',
  };

  /// Which reading host serves a novel linked from [linkHost], or `null`
  /// when the link is not on Syosetu at all.
  static String? readingHostFor(String linkHost) {
    final h = linkHost.toLowerCase();
    if (_r18Hosts.contains(h)) return r18Host;
    if (h == 'syosetu.com' || h.endsWith('.syosetu.com')) return generalHost;
    return null;
  }

  /// Narou ncodes look like `n9669bk`: an `n`, four digits, then letters.
  static final RegExp _ncode = RegExp(r'^n\d{4}[a-z]{1,3}$');

  /// Kakuyomu work ids are long numbers, like `1177354055027317076`.
  static final RegExp _workId = RegExp(r'^\d{10,25}$');
  static final RegExp _kakuyomuWork = RegExp(
    r'kakuyomu\.jp/works/(\d{10,25})',
    caseSensitive: false,
  );
  static final RegExp _absoluteUrl = RegExp(
    r'https?://(ncode|novel18)\.syosetu\.com/(n\d{4}[a-z]{1,3})(?=[/?#"\x27\s]|$)',
    caseSensitive: false,
  );

  /// Reads a URL or a bare ncode typed by the user. Takes the novel's
  /// pages on ncode.syosetu.com and novel18.syosetu.com (table of
  /// contents, episodes, the info page `/novelview/infotop/ncode/<ncode>/`)
  /// and links from the Nocturne, Moonlight and Midnight sites. A bare
  /// ncode is looked up on Narou first; Narou redirects R18 novels.
  static SyosetuNovelRef? fromUserInput(String input) {
    final text = input.trim();
    if (text.isEmpty) return null;
    final lower = text.toLowerCase();
    if (_ncode.hasMatch(lower)) {
      return SyosetuNovelRef(host: generalHost, ncode: lower);
    }
    if (_workId.hasMatch(lower)) {
      return SyosetuNovelRef(host: kakuyomuHost, ncode: lower);
    }
    final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
    if (uri == null) return null;
    final uriHost = uri.host.toLowerCase();
    if (uriHost == kakuyomuHost || uriHost.endsWith('.$kakuyomuHost')) {
      final segments = uri.pathSegments;
      final at = segments.indexOf('works');
      if (at < 0 || at + 1 >= segments.length) return null;
      final id = segments[at + 1];
      return _workId.hasMatch(id)
          ? SyosetuNovelRef(host: kakuyomuHost, ncode: id)
          : null;
    }
    final host = readingHostFor(uri.host);
    if (host == null) return null;
    // The age check page carries the page it guards in `url`.
    String? target;
    try {
      target = uri.queryParameters['url'];
    } on FormatException {
      target = null;
    }
    if (target != null && target != text) {
      final inner = fromUserInput(target);
      if (inner != null) return inner;
    }
    for (final segment in uri.pathSegments) {
      final s = segment.toLowerCase();
      if (_ncode.hasMatch(s)) return SyosetuNovelRef(host: host, ncode: s);
    }
    return null;
  }

  /// Finds which novel a saved page belongs to: the canonical link and
  /// `og:url` first, then any absolute link to the novel, then a relative
  /// link like `/n9669bk/` (assumed to be on ncode.syosetu.com unless the
  /// page says it is an R18 page).
  ///
  /// R18 pages give their Narou address in `og:url`, so a novel found on
  /// ncode.syosetu.com is moved to novel18 when the page links to it there.
  static SyosetuNovelRef? fromHtml(String html) {
    final ref = _fromHtml(html);
    if (ref == null || ref.isR18) return ref;
    final onR18 = RegExp(
      'novel18\\.syosetu\\.com/(?:[^"\x27\\s<>]*/)?${ref.ncode}(?=[/?#"\x27\\s]|\$)',
      caseSensitive: false,
    );
    return onR18.hasMatch(html) ? ref.onHost(r18Host) : ref;
  }

  static SyosetuNovelRef? _fromHtml(String html) {
    final doc = html_parser.parse(html);
    final candidates = <String?>[
      doc.querySelector('link[rel="canonical"]')?.attributes['href'],
      doc.querySelector('meta[property="og:url"]')?.attributes['content'],
    ];
    for (final c in candidates) {
      if (c == null) continue;
      final ref = fromUserInput(c);
      if (ref != null) return ref;
    }

    // A Kakuyomu page links to its work as /works/<id> (relative).
    if (html.contains('kakuyomu.jp') ||
        doc.querySelector('.widget-episodeBody') != null) {
      final work =
          _kakuyomuWork.firstMatch(html) ??
          RegExp(r'href="/works/(\d{10,25})').firstMatch(html);
      if (work != null) {
        return SyosetuNovelRef(host: kakuyomuHost, ncode: work.group(1)!);
      }
    }

    final abs = _absoluteUrl.firstMatch(html);
    if (abs != null) {
      return SyosetuNovelRef(
        host: '${abs.group(1)!.toLowerCase()}.syosetu.com',
        ncode: abs.group(2)!.toLowerCase(),
      );
    }

    final isR18 = html.contains(r18Host);
    for (final a in doc.querySelectorAll('a[href]')) {
      final ep = parseEpisodeHref(a.attributes['href']!);
      final ncode = ep?.ncode ?? _relativeIndexNcode(a.attributes['href']!);
      if (ncode != null) {
        return SyosetuNovelRef(
          host: isR18 ? r18Host : generalHost,
          ncode: ncode,
        );
      }
    }
    return null;
  }

  static String? _relativeIndexNcode(String href) {
    final m = RegExp(r'^/(n\d{4}[a-z]{1,3})/?(\?.*)?$').firstMatch(href);
    return m?.group(1);
  }
}

/// `/n9669bk/12/` or `https://ncode.syosetu.com/n9669bk/12/` -> (n9669bk, 12).
({String ncode, int number})? parseEpisodeHref(String href) {
  final uri = Uri.tryParse(href.trim());
  if (uri == null) return null;
  if (uri.hasAuthority && !uri.host.toLowerCase().endsWith('.syosetu.com')) {
    return null;
  }
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length != 2) return null;
  final ncode = segments[0].toLowerCase();
  if (!RegExp(r'^n\d{4}[a-z]{1,3}$').hasMatch(ncode)) return null;
  final number = int.tryParse(segments[1]);
  if (number == null || number <= 0) return null;
  return (ncode: ncode, number: number);
}

class SyosetuEpisodeLink {
  /// Narou's episode number; on Kakuyomu, the place in the table of
  /// contents (1, 2, 3…).
  final int number;
  final String title;

  /// Kakuyomu's episode id, which its page address needs.
  final String? id;

  /// The 章 (part) heading the episode sits under on the index, if any.
  final String? part;

  const SyosetuEpisodeLink({
    required this.number,
    required this.title,
    this.id,
    this.part,
  });
}

/// One page of a novel's table of contents.
class SyosetuIndexPage {
  /// How many episodes Narou lists on one page.
  static const episodesPerPage = 100;

  final String title;
  final String? author;
  final List<SyosetuEpisodeLink> episodes;

  /// Page number of the next table-of-contents page, when the index is split
  /// (Narou shows 100 episodes per page).
  final int? nextPage;

  /// Page number of the last table-of-contents page, when the pager links
  /// to it (it doesn't on that page itself).
  final int? lastPage;

  /// A short story (短編) has no episode list: the index page is the story.
  final SyosetuEpisode? shortStory;

  const SyosetuIndexPage({
    required this.title,
    required this.author,
    required this.episodes,
    required this.nextPage,
    this.lastPage,
    required this.shortStory,
  });

  bool get looksLikeIndex => episodes.isNotEmpty || shortStory != null;
}

/// One episode page, reduced to what the translation job needs.
class SyosetuEpisode {
  final String title;

  /// Inner HTML of `div.p-novel__body`: the preface, main text and
  /// afterword divs exactly as Narou serves them.
  final String bodyHtml;

  /// The page the episode came from, when it is not the novel's usual
  /// address for its number (Kakuyomu).
  final String? source;

  const SyosetuEpisode({
    required this.title,
    required this.bodyHtml,
    this.source,
  });
}

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Parses a table-of-contents page. Handles the current markup
/// (`p-eplist`, `c-pager`) and the pre-2024 markup (`novel_sublist2`).
SyosetuIndexPage parseIndexPage(String html, {required String ncode}) {
  final doc = html_parser.parse(html);

  final title = _clean(
    (doc.querySelector('h1.p-novel__title') ??
                doc.querySelector('.novel_title') ??
                doc.querySelector('title'))
            ?.text ??
        '',
  );

  String? author;
  final authorEl =
      doc.querySelector('.p-novel__author') ??
      doc.querySelector('.novel_writername');
  if (authorEl != null) {
    author = _clean(
      authorEl.text,
    ).replaceFirst(RegExp(r'^作者[：:]\s*'), '').trim();
    if (author.isEmpty) author = null;
  }

  final episodes = <SyosetuEpisodeLink>[];
  final seen = <int>{};
  String? currentPart;

  void addLink(dom.Element a) {
    final ep = parseEpisodeHref(a.attributes['href'] ?? '');
    if (ep == null || ep.ncode != ncode || !seen.add(ep.number)) return;
    episodes.add(
      SyosetuEpisodeLink(
        number: ep.number,
        title: _clean(a.text),
        part: currentPart,
      ),
    );
  }

  final list =
      doc.querySelector('.p-eplist') ?? doc.querySelector('.index_box');
  if (list != null) {
    // Walk in document order so each link picks up the 章 heading above it.
    for (final el in list.querySelectorAll('*')) {
      if (el.classes.contains('p-eplist__chapter-title') ||
          el.classes.contains('chapter_title')) {
        currentPart = _clean(el.text);
      } else if (el.localName == 'a') {
        addLink(el);
      }
    }
  } else {
    for (final a in doc.querySelectorAll('.novel_sublist2 a, dd.subtitle a')) {
      addLink(a);
    }
  }

  int? pageOf(String name) {
    final link =
        doc.querySelector('a.c-pager__item--$name') ??
        doc.querySelector('a.novelview_pager-$name');
    final p = Uri.tryParse(
      link?.attributes['href'] ?? '',
    )?.queryParameters['p'];
    return p == null ? null : int.tryParse(p);
  }

  final nextPage = pageOf('next');

  SyosetuEpisode? shortStory;
  if (episodes.isEmpty) {
    final body =
        doc.querySelector('div.p-novel__body') ??
        doc.querySelector('#novel_honbun')?.parent;
    if (body != null) {
      shortStory = SyosetuEpisode(title: title, bodyHtml: body.innerHtml);
    }
  }

  return SyosetuIndexPage(
    title: title,
    author: author,
    episodes: episodes,
    nextPage: nextPage,
    lastPage: pageOf('last'),
    shortStory: shortStory,
  );
}

/// Parses an episode page. Returns `null` when the page has no novel text
/// (for example a deleted episode or an error page).
SyosetuEpisode? parseEpisodePage(String html) {
  final doc = html_parser.parse(html);
  final article = doc.querySelector('article.p-novel') ?? doc.body;
  if (article == null) return null;

  final body = article.querySelector('div.p-novel__body');
  if (body != null && body.querySelector('.p-novel__text') != null) {
    final title = _clean(
      article.querySelector('h1.p-novel__title')?.text ?? '',
    );
    return SyosetuEpisode(title: title, bodyHtml: body.innerHtml);
  }

  // Pre-2024 markup: #novel_p (preface), #novel_honbun, #novel_a (afterword).
  final honbun = doc.querySelector('#novel_honbun');
  if (honbun != null) {
    String wrap(dom.Element? el, String modifier) => el == null
        ? ''
        : '<div class="js-novel-text p-novel__text$modifier">'
              '${el.innerHtml}</div>';
    final title = _clean(doc.querySelector('.novel_subtitle')?.text ?? '');
    return SyosetuEpisode(
      title: title,
      bodyHtml:
          wrap(doc.querySelector('#novel_p'), ' p-novel__text--preface') +
          wrap(honbun, '') +
          wrap(doc.querySelector('#novel_a'), ' p-novel__text--afterword'),
    );
  }
  return null;
}
