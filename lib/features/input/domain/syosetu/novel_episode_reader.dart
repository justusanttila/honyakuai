import 'package:html/parser.dart' as html_parser;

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
    NarouNovel novel,
    int episode,
  ) async {
    var uri = Uri.parse(
      novel.shortStory ? novel.link : '${novel.link}$episode/',
    );
    SyosetuResponse res = await _fetch(uri);
    for (var hops = 0; res.isRedirect && hops < 4; hops++) {
      uri = uri.resolve(res.location!);
      res = await _fetch(uri);
    }
    if (res.status != 200) return null;
    final page = parseEpisodePage(res.body);
    if (page == null) return null;
    return (title: page.title, text: episodeText(page.bodyHtml));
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
