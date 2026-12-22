import '../../input/domain/syosetu/kakuyomu_pages.dart';
import '../../input/domain/syosetu/narou_search_api.dart';
import '../../input/domain/syosetu/syosetu_importer.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';

/// What a web novel's site says about the story: shown on its book page.
class WebNovelDetails {
  const WebNovelDetails({
    this.synopsis,
    this.tags = const [],
    this.totalChapters,
    this.status,
    this.coverUrl,
    this.startedAt,
    this.latestChapterAt,
  });

  final String? synopsis;
  final List<String> tags;

  /// Chapters published on the site.
  final int? totalChapters;

  /// `finished`, `ongoing`, `on hiatus` or `short story`.
  final String? status;
  final String? coverUrl;

  /// When the first chapter came out.
  final DateTime? startedAt;

  /// When the newest chapter came out.
  final DateTime? latestChapterAt;
}

/// Looks a web novel's details up: Narou and Nocturne through the Narou
/// API, Kakuyomu from the work page.
class WebNovelDetailsFetcher {
  WebNovelDetailsFetcher({NarouSearchApi? api, SyosetuFetch? fetch})
    : _api = api ?? NarouSearchApi(),
      _fetch = fetch ?? dioSyosetuFetch();

  final NarouSearchApi _api;
  final SyosetuFetch _fetch;

  Future<WebNovelDetails?> fetch(SyosetuNovelRef novel) async {
    if (novel.isKakuyomu) {
      final res = await _fetch(novel.indexUri());
      if (res.status != 200) return null;
      final details = parseKakuyomuWorkDetails(res.body, workId: novel.ncode);
      if (details == null) return null;
      final synopsis = [
        ?details.catchphrase,
        ?details.introduction,
      ].join('\n\n');
      return WebNovelDetails(
        synopsis: synopsis.isEmpty ? null : synopsis,
        tags: details.tags,
        totalChapters: details.episodeCount,
        status: details.status,
        coverUrl: details.coverUrl,
        startedAt: details.publishedAt,
        latestChapterAt: details.lastEpisodeAt,
      );
    }
    final found = await _api.lookup(
      novel.isR18 ? NovelSite.r18 : NovelSite.narou,
      novel.ncode,
    );
    if (found == null) return null;
    return WebNovelDetails(
      synopsis: found.story.isEmpty ? null : found.story,
      tags: found.keywords,
      totalChapters: found.episodes > 0 ? found.episodes : null,
      status: found.statusLabel,
      startedAt: found.firstPublished,
      latestChapterAt: found.lastUpdate,
    );
  }
}
