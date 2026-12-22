import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../translation/presentation/providers/novel_search.dart';
import '../../translation/presentation/widgets/cost_estimate_widget.dart'
    show formatTokens;
import '../domain/library_proposal.dart';
import 'library_proposals.dart';

/// A change the library chat proposed, with Apply and Not now. Lists can be
/// unticked line by line; changes to shelves and titles can be undone.
class LibraryProposalCard extends ConsumerWidget {
  const LibraryProposalCard({
    super.key,
    required this.proposal,
    required this.onImport,
    this.busy = false,
  });

  final LibraryProposal proposal;

  /// Opens the Import screen for a proposed import.
  final void Function(ImportProposal proposal) onImport;

  /// A reply is being written; the card waits.
  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final proposal = this.proposal;
    final waiting = proposal.state == ProposalState.waiting;
    void changed() =>
        ref.read(novelSearchProvider).proposalChanged(proposal, decided: false);

    final (IconData icon, String title, String apply) = switch (proposal) {
      ShelfProposal() => (Icons.shelves, 'Shelves', 'Apply'),
      TitleProposal(:final titles) => (
        Icons.title,
        titles.length == 1 ? 'New title' : '${titles.length} new titles',
        'Apply',
      ),
      ImportProposal() => (Icons.download, 'Import a novel', 'Import…'),
      QueueProposal() => (Icons.playlist_add, 'Translate', 'Add to queue'),
    };
    final canApply = switch (proposal) {
      ShelfProposal() => proposal.hasChosen,
      TitleProposal(:final titles) => titles.any((t) => t.chosen),
      _ => true,
    };
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 6),
            switch (proposal) {
              ShelfProposal() => _Shelves(
                proposal: proposal,
                onChanged: waiting ? changed : null,
              ),
              TitleProposal() => _Titles(
                proposal: proposal,
                onChanged: waiting ? changed : null,
              ),
              ImportProposal() => Text(
                [
                  proposal.englishTitle ?? proposal.title,
                  if (proposal.englishTitle != null) proposal.title,
                ].join('\n'),
              ),
              QueueProposal() => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(proposal.title),
                  Text(
                    [
                      _upperFirst(proposal.label),
                      if (proposal.tokens case final tokens?)
                        '~${formatTokens(tokens)} tokens of translation',
                    ].join(' · '),
                    style: muted,
                  ),
                ],
              ),
            },
            if (proposal.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  proposal.error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 4),
            _actions(context, ref, apply, waiting, canApply, muted),
          ],
        ),
      ),
    );
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    String apply,
    bool waiting,
    bool canApply,
    TextStyle? muted,
  ) {
    final proposals = ref.read(libraryProposalsProvider);
    final proposal = this.proposal;
    if (waiting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            key: const Key('proposal-dismiss'),
            onPressed: busy ? null : () => proposals.dismiss(proposal),
            child: const Text('Not now'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const Key('proposal-apply'),
            onPressed: busy || !canApply
                ? null
                : proposal is ImportProposal
                ? () => onImport(proposal)
                : () => proposals.apply(proposal),
            child: Text(apply),
          ),
        ],
      );
    }
    final undoes =
        proposal.state == ProposalState.applied &&
        (proposal is TitleProposal ||
            (proposal is ShelfProposal && proposal.undo != null));
    return Row(
      children: [
        Expanded(
          child: Text(switch (proposal.state) {
            ProposalState.dismissed => 'Not done',
            ProposalState.undone => 'Undone',
            _ => switch (proposal) {
              ImportProposal() => 'Import started',
              QueueProposal() => 'Added to the queue',
              _ => 'Applied',
            },
          }, style: muted),
        ),
        if (undoes)
          TextButton(
            key: const Key('proposal-undo'),
            onPressed: busy ? null : () => proposals.undo(proposal),
            child: const Text('Undo'),
          ),
      ],
    );
  }
}

String _upperFirst(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// One line that can be unticked.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.title,
    required this.chosen,
    required this.onChanged,
    this.note,
  });

  final String title;
  final String? note;
  final bool chosen;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    value: chosen,
    onChanged: onChanged == null ? null : (on) => onChanged!(on ?? false),
    title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: note == null
        ? null
        : Text(note!, maxLines: 2, overflow: TextOverflow.ellipsis),
    dense: true,
    visualDensity: VisualDensity.compact,
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
  );
}

/// Every shelf with the series going on it, then the series coming off
/// one, then the new names.
class _Shelves extends StatelessWidget {
  const _Shelves({required this.proposal, required this.onChanged});

  final ShelfProposal proposal;

  /// Null once decided.
  final VoidCallback? onChanged;

  /// With more lines than this the shelves start folded.
  static const _openLines = 25;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    ValueChanged<bool>? tick(ShelfMove move) => onChanged == null
        ? null
        : (on) {
            move.chosen = on;
            onChanged!();
          };
    final open = proposal.moves.length <= _openLines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final name in proposal.shelfNames)
          _shelf(name, open: open, tick: tick, muted: muted),
        if (proposal.removals.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Taken off', style: theme.textTheme.labelLarge),
          for (final move in proposal.removals)
            _Line(
              key: ValueKey('off-${move.shelf}-${move.projectId}'),
              title: move.title,
              note: 'off ${move.shelf}',
              chosen: move.chosen,
              onChanged: tick(move),
            ),
        ],
        for (final rename in proposal.renames)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('Rename "${rename.from}" to "${rename.to}"'),
          ),
      ],
    );
  }

  Widget _shelf(
    String name, {
    required bool open,
    required ValueChanged<bool>? Function(ShelfMove) tick,
    required TextStyle? muted,
  }) {
    final isNew = proposal.newShelves.contains(name);
    final added = [
      for (final m in proposal.moves)
        if (!m.remove && m.shelf == name) m,
    ];
    final stay = proposal.kept[name] ?? 0;
    return ExpansionTile(
      key: PageStorageKey('proposal-shelf-$name'),
      initiallyExpanded: open,
      shape: const Border(),
      collapsedShape: const Border(),
      dense: true,
      visualDensity: VisualDensity.compact,
      tilePadding: EdgeInsets.zero,
      title: Text(isNew ? '$name (new shelf)' : name),
      subtitle: Text(
        [
          '${added.where((m) => m.chosen).length} added',
          if (stay > 0) '$stay already there',
        ].join(' · '),
        style: muted,
      ),
      children: [
        for (final move in added)
          _Line(
            key: ValueKey('on-$name-${move.projectId}'),
            title: move.title,
            note: switch (proposal.movedFrom(move)) {
              final from? => 'moved from $from',
              _ => null,
            },
            chosen: move.chosen,
            onChanged: tick(move),
          ),
      ],
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.proposal, required this.onChanged});

  final TitleProposal proposal;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final change in proposal.titles)
        _Line(
          key: ValueKey('title-${change.bookId}'),
          title: change.after,
          note: (change.before ?? '').isEmpty ? change.original : change.before,
          chosen: change.chosen,
          onChanged: onChanged == null
              ? null
              : (on) {
                  change.chosen = on;
                  onChanged!();
                },
        ),
    ],
  );
}
