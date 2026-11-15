import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'syosetu_pages.dart';

/// Kakuyomu (kakuyomu.jp) pages, read into the same shapes as Narou's so
/// the importer and the combined file treat both sites alike.
///
/// A work page (`/works/<work id>`) is a Next.js page: the whole table of
/// contents sits in its `__NEXT_DATA__` JSON (Apollo cache), while the
/// visible list only shows the first few episodes. Episodes have long ids
/// rather than numbers, so they are numbered by their place in the table
/// of contents and keep their id for the download.

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Parses a work page into a table of contents. Episode numbers are
/// positions (1, 2, 3…) in the table of contents.
SyosetuIndexPage parseKakuyomuWorkPage(String html, {required String workId}) {
  final doc = html_parser.parse(html);
  final fromData = _fromNextData(doc, workId);
  if (fromData != null) return fromData;
  // An episode page links to a few other episodes, but it is no table of
  // contents.
  if (doc.querySelector('.widget-episodeBody') != null) {
    return const SyosetuIndexPage(
      title: '',
      author: null,
      episodes: [],
      nextPage: null,
      shortStory: null,
    );
  }
  return _fromMarkup(doc, workId);
}

SyosetuIndexPage? _fromNextData(dom.Document doc, String workId) {
  final script = doc.querySelector('script#__NEXT_DATA__');
  if (script == null) return null;
  Map<String, dynamic> state;
  try {
    final data = jsonDecode(script.text) as Map<String, dynamic>;
    state =
        ((data['props'] as Map)['pageProps'] as Map)['__APOLLO_STATE__']
            as Map<String, dynamic>;
  } catch (_) {
    return null;
  }

  Map<String, dynamic>? deref(Object? ref) {
    if (ref is! Map) return null;
    final key = ref['__ref'];
    final value = key is String ? state[key] : ref;
    return value is Map<String, dynamic> ? value : null;
  }

  final work = state['Work:$workId'];
  if (work is! Map<String, dynamic>) return null;

  final title = _clean(work['title'] as String? ?? '');
  var author = _clean(work['alternateAuthorName'] as String? ?? '');
  if (author.isEmpty) {
    final account = deref(work['author']);
    author = _clean(
      account?['activityName'] as String? ?? account?['name'] as String? ?? '',
    );
  }

  final episodes = <SyosetuEpisodeLink>[];
  final seen = <String>{};
  final toc = work['tableOfContentsV2'] ?? work['tableOfContents'];
  if (toc is List) {
    for (final entry in toc) {
      final chapterEntry = deref(entry);
      if (chapterEntry == null) continue;
      final chapter = deref(chapterEntry['chapter']);
      final part = chapter == null
          ? null
          : _clean(chapter['title'] as String? ?? '');
      final unions = chapterEntry['episodeUnions'] ?? chapterEntry['episodes'];
      if (unions is! List) continue;
      for (final u in unions) {
        final episode = deref(u);
        if (episode == null || episode['__typename'] != 'Episode') continue;
        final id = '${episode['id'] ?? ''}';
        if (id.isEmpty || !seen.add(id)) continue;
        episodes.add(
          SyosetuEpisodeLink(
            number: episodes.length + 1,
            id: id,
            title: _clean(episode['title'] as String? ?? ''),
            part: part == null || part.isEmpty ? null : part,
          ),
        );
      }
    }
  }

  return SyosetuIndexPage(
    title: title,
    author: author.isEmpty ? null : author,
    episodes: episodes,
    nextPage: null,
    shortStory: null,
  );
}

/// Fallback for a page without its data: the episode links visible on it.
SyosetuIndexPage _fromMarkup(dom.Document doc, String workId) {
  final titleEl =
      doc.querySelector('h1 a[href="/works/$workId"]') ??
      doc.querySelector('#workTitle') ??
      doc.querySelector('h1');
  var title = _clean(titleEl?.text ?? '');
  if (title.isEmpty) {
    title = _clean(
      (doc.querySelector('title')?.text ?? '').replaceFirst(
        RegExp(r'\s*-\s*カクヨム\s*$'),
        '',
      ),
    );
  }
  final authorEl =
      doc.querySelector('#workAuthor-activityName') ??
      doc.querySelector('a[href^="/users/"]');
  final author = _clean(authorEl?.text ?? '');

  final episodes = <SyosetuEpisodeLink>[];
  final seen = <String>{};
  final pattern = RegExp(
    '^(?:https://kakuyomu\\.jp)?/works/$workId/episodes/(\\d+)',
  );
  for (final a in doc.querySelectorAll('a[href]')) {
    final m = pattern.firstMatch(a.attributes['href']!);
    if (m == null || !seen.add(m.group(1)!)) continue;
    final text = _clean(a.text);
    if (text.isEmpty) continue;
    episodes.add(
      SyosetuEpisodeLink(
        number: episodes.length + 1,
        id: m.group(1),
        title: text,
      ),
    );
  }
  return SyosetuIndexPage(
    title: title,
    author: author.isEmpty ? null : author,
    episodes: episodes,
    nextPage: null,
    shortStory: null,
  );
}

/// Parses an episode page. Returns `null` when the page has no novel text.
/// The text becomes one main-text div, the shape Narou episodes have.
SyosetuEpisode? parseKakuyomuEpisodePage(String html) {
  final doc = html_parser.parse(html);
  final body = doc.querySelector('.widget-episodeBody');
  if (body == null || body.querySelector('p') == null) return null;
  final title = _clean(doc.querySelector('.widget-episodeTitle')?.text ?? '');
  return SyosetuEpisode(
    title: title,
    bodyHtml:
        '<div class="js-novel-text p-novel__text">${body.innerHtml.trim()}</div>',
  );
}
