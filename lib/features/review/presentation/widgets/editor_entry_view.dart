import 'package:material_ui/material_ui.dart';

import '../../../dictation/presentation/dictate_button.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../domain/editor_chat.dart';
import '../../domain/editor_tools.dart';
import '../../domain/paragraph_mentions.dart';
import 'edit_diff_text.dart';
import 'paragraph_peek.dart';

/// One entry of an [EditorChat] on screen: a message, the tools used, a
/// change to approve, or the changes a turn made with their Undo. Shared by
/// the Assistant tab and Ask.
class EditorEntryView extends StatelessWidget {
  const EditorEntryView({
    super.key,
    required this.entry,
    required this.chat,
    this.openGroups = const {},
    this.onToggleGroup,
    this.onOpenInReview,
  });

  final EditorEntry entry;
  final EditorChat chat;
  final Set<String> openGroups;
  final ValueChanged<String>? onToggleGroup;

  /// Opens paragraphs in Review from the sheet that shows them; without it
  /// they are only shown.
  final ValueChanged<List<String>>? onOpenInReview;

  void _show(
    BuildContext context,
    List<String> aliases, [
    Map<String, String> words = const {},
  ]) => showParagraphs(
    context,
    bookId: chat.workspace.bookId,
    spans: [for (final alias in aliases) ?ParagraphMentions.of(alias)],
    words: words,
    onOpenInReview: onOpenInReview,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (entry) {
      UserEntry(:final text, :final mode, :final added, :final words) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(48, 8, 12, 4),
          child: Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Ask is about its passage throughout.
                  if (added.isNotEmpty && !chat.aside)
                    InkWell(
                      key: const ValueKey('sent-paragraphs'),
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => _show(context, added, words),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.format_quote,
                              size: 14,
                              color: theme.colorScheme.outline,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                added.join(', '),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  SelectableText(text, style: ChatText.of(context)),
                  if (mode == EditorMode.discuss)
                    Text(
                      'Discuss',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      AssistantEntry(:final text) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 24, 6),
        child: AnswerText(
          text: text,
          bookId: chat.workspace.bookId,
          onOpenInReview: onOpenInReview,
        ),
      ),
      final ToolEntry tool => _ToolRow(tool: tool),
      final ToolGroupEntry group => _ToolGroup(
        group: group,
        open: openGroups.contains(group.id),
        onToggle: () => onToggleGroup?.call(group.id),
      ),
      ProposalEntry(:final proposal) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: _ProposalCard(
          key: ValueKey(proposal.call.id),
          proposal: proposal,
          chat: chat,
          onShow: (alias) => _show(context, [alias]),
        ),
      ),
      final TurnEditsEntry e => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Row(
          children: [
            Icon(
              e.undone ? Icons.undo : Icons.done_all,
              size: 16,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                e.undoError ??
                    (e.undone
                        ? 'Undid ${e.edits.length} edit${e.edits.length == 1 ? '' : 's'}'
                        : '${e.edits.length} edit${e.edits.length == 1 ? '' : 's'} applied'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: e.undoError != null ? theme.colorScheme.error : null,
                ),
              ),
            ),
            if (!e.undone)
              TextButton.icon(
                icon: const Icon(Icons.undo, size: 16),
                label: const Text('Undo'),
                onPressed: chat.busy ? null : () => chat.undoTurn(e),
              ),
          ],
        ),
      ),
      ErrorEntry(:final message) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        child: Text(
          message,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      ),
    };
  }
}

/// One tool the assistant used: done, failed or still running.
class _ToolRow extends StatelessWidget {
  const _ToolRow({required this.tool, this.indent = 0});

  final ToolEntry tool;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16 + indent, 1, 16, 1),
      child: Row(
        children: [
          Icon(
            tool.failed
                ? Icons.error_outline
                : tool.done
                ? Icons.check
                : Icons.more_horiz,
            size: 14,
            color: tool.failed
                ? theme.colorScheme.error
                : theme.colorScheme.outline,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              tool.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A finished run of tools folded to one line ("▸ 4 tool calls used"),
/// which opens to show each of them.
class _ToolGroup extends StatelessWidget {
  const _ToolGroup({
    required this.group,
    required this.open,
    required this.onToggle,
  });

  final ToolGroupEntry group;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = group.failedCount;
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.outline,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 16, 0),
          child: InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(2, 2, 8, 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    open ? Icons.arrow_drop_down : Icons.arrow_right,
                    size: 18,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 2),
                  Text('${group.tools.length} tool calls used', style: style),
                  if (failed > 0)
                    Text(
                      ' · $failed failed',
                      style: style?.copyWith(color: theme.colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          for (final tool in group.tools) _ToolRow(tool: tool, indent: 14),
      ],
    );
  }
}

class _ProposalCard extends StatefulWidget {
  const _ProposalCard({
    super.key,
    required this.proposal,
    required this.chat,
    required this.onShow,
  });

  final EditProposal proposal;

  /// Shows the paragraph with this alias.
  final ValueChanged<String> onShow;
  final EditorChat chat;

  @override
  State<_ProposalCard> createState() => _ProposalCardState();
}

/// Quick reasons offered when rejecting an edit; tapping one fills the
/// reason field.
const rejectReasonPicks = [
  'Too literal',
  'Changes the meaning',
  'Keep the original',
  'Wrong name or term',
  'Sounds unnatural',
];

class _ProposalCardState extends State<_ProposalCard> {
  /// Showing the "why" box after Reject was tapped.
  bool _asking = false;

  /// Showing every paragraph of a long replacement.
  bool _allRows = false;

  /// How many paragraphs a replacement shows before "Show all": it can
  /// change a hundred, and its buttons should stay within reach.
  static const _fewRows = 3;
  final _reason = TextEditingController();

  EditProposal get proposal => widget.proposal;
  EditorChat get chat => widget.chat;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _pick(String pick) {
    final text = _reason.text.trim();
    _reason.text = text.isEmpty ? pick : '$text; ${pick.toLowerCase()}';
    _reason.selection = TextSelection.collapsed(offset: _reason.text.length);
  }

  void _reject() {
    final reason = _reason.text.trim();
    chat.reject(proposal.call.id, reason: reason.isEmpty ? null : reason);
  }

  Widget _whyBox(ThemeData theme) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final pick in rejectReasonPicks)
            ActionChip(
              label: Text(pick),
              visualDensity: VisualDensity.compact,
              onPressed: () => _pick(pick),
            ),
        ],
      ),
      const SizedBox(height: 8),
      WithDictation(
        controller: _reason,
        builder: (context, microphone) => TextField(
          controller: _reason,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textAlignVertical: TextAlignVertical.top,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _reject(),
          decoration: InputDecoration(
            suffixIcon: microphone,
            hintText: 'Why? (optional)',
            isDense: true,
            contentPadding: ChatComposerStyle.densePadding,
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => setState(() => _asking = false),
            child: const Text('Back'),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: _reject, child: const Text('Reject')),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = proposal.preview;
    final decided = proposal.approved;
    final folds =
        proposal.call.name == 'replace_text' &&
        preview.rows.length > _fewRows + 1;
    final rows = folds && !_allRows
        ? preview.rows.take(_fewRows)
        : preview.rows;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(preview.title, style: theme.textTheme.titleSmall),
            if (preview.reason != null && preview.reason!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(preview.reason!, style: theme.textTheme.bodySmall),
              ),
            for (final row in rows) ...[
              const SizedBox(height: 8),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: ParagraphMentions.of(row.alias) == null
                    ? null
                    : () => widget.onShow(row.alias),
                child: Text(
                  '${row.alias}  ${row.source}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              EditDiffText(before: row.before, after: row.after),
            ],
            if (folds)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _allRows = !_allRows),
                  child: Text(
                    _allRows
                        ? 'Show fewer'
                        : 'Show all ${preview.rows.length} paragraphs',
                  ),
                ),
              ),
            if (preview.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  preview.error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (_asking && (decided == null || proposal.skipped))
              _whyBox(theme)
            else if (decided == null)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => setState(() => _asking = true),
                    child: const Text('Reject'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => chat.approve(proposal.call.id),
                    child: const Text('Approve'),
                  ),
                ],
              )
            else if (!decided && proposal.skipped)
              _SkippedActions(
                proposal: proposal,
                chat: chat,
                onReject: () => setState(() => _asking = true),
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  decided
                      ? 'Approved'
                      : proposal.rejectReason == null
                      ? 'Rejected'
                      : 'Rejected: ${proposal.rejectReason}',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: decided
                        ? Colors.green.shade700
                        : theme.colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Under a proposal the user passed over with a new message: it was not
/// applied, and still can be, or rejected.
class _SkippedActions extends StatelessWidget {
  const _SkippedActions({
    required this.proposal,
    required this.chat,
    required this.onReject,
  });

  final EditProposal proposal;
  final EditorChat chat;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = proposal.applyError;
    return Row(
      children: [
        Expanded(
          child: Text(
            error ?? 'Not applied',
            style: theme.textTheme.labelMedium?.copyWith(
              color: error == null
                  ? theme.colorScheme.outline
                  : theme.colorScheme.error,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: proposal.applying ? null : onReject,
          child: const Text('Reject'),
        ),
        const SizedBox(width: 8),
        FilledButton.tonal(
          onPressed: chat.busy
              ? null
              : () => chat.applySkipped(proposal.call.id),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

/// Over the message box while several changes wait: applies all of them.
class ApproveAllRow extends StatelessWidget {
  const ApproveAllRow({super.key, required this.chat});

  final EditorChat chat;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '${chat.pendingProposals.length} changes waiting',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        TextButton(
          onPressed: chat.approveAll,
          child: const Text('Approve all'),
        ),
      ],
    ),
  );
}
