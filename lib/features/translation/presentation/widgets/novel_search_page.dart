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

  /// The result cards of one request.
  List<Widget> _cards(NovelSearchRound round) {
    final search = ref.read(novelSearchProvider);
    return [
      for (final (i, pick) in (round.picks ?? const <NovelPick>[]).indexed)
        NovelPickCard(
          key: ValueKey('${pick.novel.site.name}:${pick.novel.ncode}'),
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
          onAsk: () => _askAbout(pick),
        ),
    ];
  }

  Future<void> _askAbout(NovelPick pick) async {
    final question = await showDialog<String>(
      context: context,
      builder: (_) => _AskDialog(title: pick.englishTitle),
    );
    if (question == null || question.trim().isEmpty || !mounted) return;
    ref
        .read(novelSearchProvider)
        .askAbout(pick, question, ai: ref.read(aiServiceProvider));
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(novelSearchProvider);
    final theme = Theme.of(context);
    final latest = search.rounds.lastOrNull;
    // Older answers stay on screen, folded, newest first.
    final earlier = [
      for (final round in search.rounds.reversed.skip(1))
        if (round.answered) round,
    ];
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final side = narrow ? 12.0 : 24.0;
    final refining = search.hasResults;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          search.title ?? 'Find a web novel',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (search.saved.isNotEmpty)
            IconButton(
              key: const Key('saved-searches'),
              tooltip: 'Saved searches',
              icon: Badge.count(
                count: search.saved.length,
                child: const Icon(Icons.history),
              ),
              onPressed: () => showSavedSearches(context),
            ),
          if (search.rounds.isNotEmpty && !search.busy)
            IconButton(
              key: const Key('new-search'),
              tooltip: 'New search (this one stays saved)',
              icon: const Icon(Icons.add),
              onPressed: () {
                search.startNew();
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
                    'come back for more. Start a new search for another kind '
                    'of story; earlier ones stay under Saved searches.',
                    style: theme.textTheme.bodyMedium,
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
                      ? 'Refine the results, or ask a question'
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
              if (latest != null) ...[
                const SizedBox(height: 16),
                _RequestLine(latest.request),
                const SizedBox(height: 8),
                if (latest.picks?.isEmpty ?? false)
                  const Text(
                    'Nothing fit. Try describing it differently, or with '
                    'fewer conditions.',
                  ),
                if (latest.answer != null) _AnswerCard(latest.answer!),
                ..._cards(latest),
              ],
              if (earlier.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Earlier results', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final round in earlier)
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      key: PageStorageKey(round),
                      shape: const Border(),
                      leading: Icon(
                        Icons.history,
                        color: theme.colorScheme.outline,
                      ),
                      title: Text(
                        round.request,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        round.picks == null
                            ? 'Answer'
                            : '${round.picks!.length} '
                                  '${round.picks!.length == 1 ? 'result' : 'results'}',
                      ),
                      childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      children: [
                        if (round.answer != null) _AnswerCard(round.answer!),
                        ..._cards(round),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The model's answer to a question.
class _AnswerCard extends StatelessWidget {
  const _AnswerCard(this.answer);

  final String answer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: SelectableText(answer, style: theme.textTheme.bodyMedium),
      ),
    );
  }
}

/// Asks for a question about one result.
class _AskDialog extends StatefulWidget {
  const _AskDialog({required this.title});

  final String title;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: narrow
          ? const EdgeInsets.symmetric(horizontal: 16, vertical: 24)
          : null,
      title: Text('Ask about "${widget.title}"'),
      content: SizedBox(
        width: 480,
        child: TextField(
          key: const Key('ask-about-question'),
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText:
                'e.g. Does it get dark? Is there romance? How is the '
                'writing in the first episode?',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Ask'),
        ),
      ],
    );
  }
}

/// What the user asked, above its results.
class _RequestLine extends StatelessWidget {
  const _RequestLine(this.request);

  final String request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.search, size: 18, color: theme.colorScheme.outline),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            request,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// Lists the saved searches: tap one to open it, or delete it.
Future<void> showSavedSearches(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _SavedSearches(),
    );

class _SavedSearches extends ConsumerWidget {
  const _SavedSearches();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(novelSearchProvider);
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Saved searches', style: theme.textTheme.titleMedium),
          ),
          if (search.saved.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No saved searches yet.'),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final saved in search.saved)
                  ListTile(
                    key: ValueKey(saved.id),
                    selected: saved.id == search.currentId,
                    title: Text(
                      saved.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${saved.requests} '
                      '${saved.requests == 1 ? 'request' : 'requests'} · '
                      '${localizations.formatMediumDate(saved.updatedAt.toLocal())}',
                    ),
                    onTap: search.busy
                        ? null
                        : () {
                            Navigator.of(context).pop();
                            search.open(saved.id);
                          },
                    trailing: IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: search.busy && saved.id == search.currentId
                          ? null
                          : () async {
                              final sure = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Delete this search?'),
                                  content: Text(saved.title),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(false),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(true),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              );
                              if (sure == true) await search.delete(saved.id);
                            },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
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
    this.onAsk,
    this.busy = false,
    this.imported = false,
  });

  final int rank;
  final NovelPick pick;
  final VoidCallback onImport;
  final VoidCallback onMoreLike;

  /// Asks the model a question about this novel.
  final VoidCallback? onAsk;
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
                  if (widget.onAsk != null)
                    TextButton(
                      key: Key('ask-${novel.ncode}'),
                      onPressed: widget.busy ? null : widget.onAsk,
                      child: const Text('Ask'),
                    ),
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
