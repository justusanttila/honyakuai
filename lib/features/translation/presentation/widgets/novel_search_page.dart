import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/ai_service_provider.dart';
import '../../../input/domain/syosetu/novel_search_agent.dart';
import '../providers/novel_search.dart';

/// Opens the search screen; resolves to the link of the novel the user
/// chose to import, or null.
Future<String?> showNovelSearch(BuildContext context) => Navigator.of(
  context,
).push<String>(MaterialPageRoute(builder: (_) => const NovelSearchPage()));

/// Finds Syosetu novels from an English description: the model searches
/// the Narou APIs and lists the best matches, translated.
class NovelSearchPage extends ConsumerStatefulWidget {
  const NovelSearchPage({super.key});

  @override
  ConsumerState<NovelSearchPage> createState() => _NovelSearchPageState();
}

class _NovelSearchPageState extends ConsumerState<NovelSearchPage> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _ask({required bool refine}) {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    ref
        .read(novelSearchProvider)
        .ask(text, ai: ref.read(aiServiceProvider), refine: refine);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(novelSearchProvider);
    final theme = Theme.of(context);
    final picks = search.picks;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final side = narrow ? 12.0 : 24.0;
    final refining = search.hasResults;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Find a web novel'),
        actions: [
          if (search.rounds.isNotEmpty && !search.busy)
            IconButton(
              tooltip: 'Start over',
              icon: const Icon(Icons.restart_alt),
              onPressed: () {
                search.clear();
                _controller.clear();
              },
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: EdgeInsets.fromLTRB(side, 12, side, 24),
            children: [
              if (search.rounds.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Describe the story you want in English. The model '
                    'searches Syosetu in Japanese and lists the novels that '
                    'fit best, with translated titles and summaries. The '
                    'search is kept, so you can import one, read it and '
                    'come back for more.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              for (final round in search.rounds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.search,
                        size: 18,
                        color: theme.colorScheme.outline,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          round.request,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              TextField(
                key: const Key('novel-search-request'),
                controller: _controller,
                enabled: !search.busy,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: refining
                      ? 'Refine the results, or ask something else'
                      : 'What do you want to read?',
                  hintText: refining
                      ? 'e.g. only finished ones, no harem'
                      : 'e.g. finished isekai with slow-life farming, over '
                            '300 chapters, no harem',
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _ask(refine: refining),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('novel-search-go'),
                    onPressed: search.busy
                        ? null
                        : () => _ask(refine: refining),
                    icon: Icon(refining ? Icons.tune : Icons.search),
                    label: Text(refining ? 'Refine' : 'Search'),
                  ),
                  if (refining)
                    TextButton(
                      onPressed: search.busy ? null : () => _ask(refine: false),
                      child: const Text('New search'),
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        key: const Key('novel-search-r18'),
                        value: search.includeR18,
                        onChanged: search.busy
                            ? null
                            : (v) => search.includeR18 = v,
                      ),
                      const Text('Include 18+ sites'),
                    ],
                  ),
                ],
              ),
              if (search.busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        search.activity ?? 'Working…',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: search.stop,
                      child: const Text('Stop'),
                    ),
                  ],
                ),
              ],
              if (search.error != null) ...[
                const SizedBox(height: 12),
                Text(
                  search.error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ],
              if (picks != null) ...[
                const SizedBox(height: 16),
                if (picks.isEmpty)
                  const Text(
                    'Nothing fit. Try describing it differently, or with '
                    'fewer conditions.',
                  ),
                for (final (i, pick) in picks.indexed)
                  NovelPickCard(
                    key: ValueKey(
                      '${pick.novel.site.name}:${pick.novel.ncode}',
                    ),
                    rank: i + 1,
                    pick: pick,
                    busy: search.busy,
                    imported: search.isImported(pick),
                    onImport: () {
                      search.markImported(pick);
                      Navigator.of(context).pop(pick.novel.link);
                    },
                    onMoreLike: () =>
                        search.moreLike(pick, ai: ref.read(aiServiceProvider)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One result: translated title, facts from the API, summary, tags, why it
/// fits, and the Import / More like this buttons. Tapping it shows the
/// original synopsis.
class NovelPickCard extends StatefulWidget {
  const NovelPickCard({
    super.key,
    required this.rank,
    required this.pick,
    required this.onImport,
    required this.onMoreLike,
    this.busy = false,
    this.imported = false,
  });

  final int rank;
  final NovelPick pick;
  final VoidCallback onImport;
  final VoidCallback onMoreLike;
  final bool busy;

  /// Imported from these results before; Import then loads more episodes.
  final bool imported;

  @override
  State<NovelPickCard> createState() => _NovelPickCardState();
}

class _NovelPickCardState extends State<NovelPickCard> {
  bool _original = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pick = widget.pick;
    final novel = pick.novel;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final facts = [
      novelSiteLabel(novel),
      novel.statusLabel,
      if (!novel.shortStory) '${novel.episodes} episodes',
      '${formatCount(novel.characters)} chars',
      '${formatCount(novel.points)} pts',
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => setState(() => _original = !_original),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.rank}. ${pick.englishTitle}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text('${novel.title} · ${novel.writer}', style: muted),
              const SizedBox(height: 4),
              Text(facts, style: muted),
              if (pick.summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(pick.summary),
              ],
              if (pick.tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in pick.tags)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          tag,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (pick.why.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lightbulb_outline,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        pick.why,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (_original) ...[
                const SizedBox(height: 8),
                SelectableText(
                  '${novel.link}\n${novel.keywords.join(' ')}\n\n${novel.story}',
                  style: muted,
                ),
              ],
              const SizedBox(height: 6),
              Text(
                _original ? 'Tap to hide the original' : 'Tap for the original',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: widget.busy ? null : widget.onMoreLike,
                    child: const Text('More like this'),
                  ),
                  if (widget.imported)
                    OutlinedButton.icon(
                      key: Key('import-${novel.ncode}'),
                      onPressed: widget.onImport,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Imported'),
                    )
                  else
                    FilledButton.tonal(
                      key: Key('import-${novel.ncode}'),
                      onPressed: widget.onImport,
                      child: const Text('Import'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
