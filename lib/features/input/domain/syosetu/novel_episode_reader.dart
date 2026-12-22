import 'package:html/parser.dart' as html_parser;

import 'kakuyomu_pages.dart';
import 'narou_search_api.dart';
import 'syosetu_importer.dart';
import 'syosetu_pages.dart';

/// Reads one episode of a novel found by the search, as plain text, so the
/// model can judge the writing instead of guessing from the synopsis.
class NovelEpisodeReader {
  NovelEpisodeReader({SyosetuFetch? fetch})
    : _fetch = fetch ?? dioSyosetuFetch();

  final SyosetuFetch _fetch;

  /// The episode's title and text; null when the page has no novel text.
  /// A short story's text is on its main page, whatever [episode] says.
  Future<({String title, String text})?> read(
    FoundNovel novel,
    int episode,
  ) async {
    if (novel.site == NovelSite.kakuyomu) return _readKakuyomu(novel, episode);
    final body = await _page(
      Uri.parse(novel.shortStory ? novel.link : '${novel.link}$episode/'),
    );
    final page = body == null ? null : parseEpisodePage(body);
    if (page == null) return null;
    return (title: page.title, text: episodeText(page.bodyHtml));
  }

  /// Kakuyomu's chapters have ids of their own, which the work's page lists.
  Future<({String title, String text})?> _readKakuyomu(
    FoundNovel novel,
    int episode,
  ) async {
    final work = await _page(Uri.parse(novel.link));
    if (work == null) return null;
    final ref = SyosetuNovelRef(
      host: SyosetuNovelRef.kakuyomuHost,
      ncode: novel.ncode,
    );
    final chapter = parseKakuyomuWorkPage(
      work,
      workId: novel.ncode,
    ).episodes.where((e) => e.number == episode).firstOrNull;
    if (chapter == null) return null;
    final body = await _page(ref.episodeUriOf(chapter));
    final page = body == null ? null : parseKakuyomuEpisodePage(body);
    if (page == null) return null;
    return (title: page.title, text: episodeText(page.bodyHtml));
  }

  Future<String?> _page(Uri uri) async {
    var res = await _fetch(uri);
    for (var hops = 0; res.isRedirect && hops < 4; hops++) {
      uri = uri.resolve(res.location!);
      res = await _fetch(uri);
    }
    return res.status == 200 ? res.body : null;
  }

  /// The text of an episode body, paragraph by paragraph, without ruby
  /// readings.
  static String episodeText(String bodyHtml) {
    final doc = html_parser.parse(bodyHtml);
    for (final rt in doc.querySelectorAll('rt, rp')) {
      rt.remove();
    }
    final paragraphs = doc.querySelectorAll('p');
    final lines = paragraphs.isEmpty
        ? [doc.body?.text ?? '']
        : [for (final p in paragraphs) p.text];
    return lines
        .map((l) => l.trimRight())
        .join('\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
