import '../../../services/app_logger.dart';
import '../../books/domain/web_novel_details.dart';
import '../../input/domain/syosetu/narou_search_api.dart';
import 'followed_novel.dart';

/// Shows that [novel] has [count] new chapters.
typedef NotifyNewChapters =
    Future<void> Function(FollowedNovel novel, int count);

/// Asks the sites how many chapters followed novels have.
///
/// Syosetu answers for many novels in one request. Kakuyomu has a page for
/// each, asked for one at a time with a pause between.
class FollowCheck {
  FollowCheck({
    NarouSearchApi? api,
    WebNovelDetailsFetcher? details,
    this.pause = const Duration(milliseconds: 1500),
  }) : _api = api ?? NarouSearchApi(),
       _details = details ?? WebNovelDetailsFetcher();

  final NarouSearchApi _api;
  final WebNovelDetailsFetcher _details;

  /// The wait between two Kakuyomu pages.
  final Duration pause;

  /// What the sites say about [novels], by book id. A novel whose site
  /// didn't answer is left out.
  Future<Map<String, FollowFinding>> ask(List<FollowedNovel> novels) async {
    final out = <String, FollowFinding>{};
    final bySite = <NovelSite, Map<String, FollowedNovel>>{};
    final kakuyomu = <FollowedNovel>[];
    for (final novel in novels) {
      final ref = novel.novel;
      if (ref == null) continue;
      if (ref.isKakuyomu) {
        kakuyomu.add(novel);
      } else {
        final site = ref.isR18 ? NovelSite.r18 : NovelSite.narou;
        (bySite[site] ??= {})[ref.ncode.toLowerCase()] = novel;
      }
    }

    for (final MapEntry(key: site, value: wanted) in bySite.entries) {
      final codes = wanted.keys.toList();
      for (var i = 0; i < codes.length; i += NarouSearchApi.lookupLimit) {
        final some = codes.skip(i).take(NarouSearchApi.lookupLimit).toList();
        try {
          final found = {
            for (final novel in await _api.lookupAll(site, some))
              novel.ncode.toLowerCase(): novel,
          };
          for (final code in some) {
            final novel = found[code];
            out[wanted[code]!.bookId] = novel == null
                ? const FollowFinding(hidden: true)
                : FollowFinding(
                    total: novel.episodes > 0 ? novel.episodes : null,
                    status: novel.statusLabel,
                    latestAt: novel.lastUpdate,
                  );
          }
        } catch (e) {
          AppLogger().w('Could not check ${some.length} followed novels: $e');
        }
      }
    }

    for (final (i, novel) in kakuyomu.indexed) {
      if (i > 0) await Future<void>.delayed(pause);
      try {
        final details = await _details.fetch(novel.novel!);
        // No answer can be a page that is down as well as one deleted.
        if (details == null) continue;
        out[novel.bookId] = FollowFinding(
          total: details.totalChapters,
          status: details.status,
          latestAt: details.latestChapterAt,
        );
      } catch (e) {
        AppLogger().w('Could not check a followed novel: $e');
      }
    }
    return out;
  }
}

/// Checks the novels listed in [files] and writes down what it found. For
/// each with chapters the reader hasn't seen and this device hasn't told
/// about, [notify] is called, once per batch of new chapters.
///
/// Used by the open app and by the check while it is closed alike.
Future<Map<String, FollowFinding>> runFollowCheck(
  FollowFiles files,
  FollowCheck check, {
  required NotifyNewChapters notify,
}) async {
  final novels = await files.novels();
  if (novels.isEmpty) {
    // Nothing is followed: what was found before is of no use.
    if ((await files.found()).isNotEmpty) await files.writeFound(const {});
    return const {};
  }
  final answers = await check.ask(novels);
  final before = await files.found();
  final found = <String, FollowFinding>{};
  final news = <(FollowedNovel, int)>[];
  for (final novel in novels) {
    final old = before[novel.bookId];
    final answer = answers[novel.bookId];
    if (answer == null) {
      if (old != null) found[novel.bookId] = old;
      continue;
    }
    var notified = old?.notified;
    final total = answer.total;
    if (total != null) {
      final seen = novel.seen;
      if (seen == null) {
        // The first count: none of these are news.
        notified ??= total;
      }
      final known = [seen ?? 0, notified ?? 0].reduce((a, b) => a > b ? a : b);
      if (total > known) {
        news.add((novel, total - (seen ?? known)));
        notified = total;
      }
    }
    found[novel.bookId] = answer.withNotified(notified);
  }
  // Written first: a notice that fails is not tried again and again.
  await files.writeFound(found);
  for (final (novel, count) in news) {
    await notify(novel, count);
  }
  return found;
}
