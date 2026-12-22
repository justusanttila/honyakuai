import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/added_paragraphs.dart';
import '../../domain/editor_chat.dart';
import '../../domain/editor_tools.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../../ai/presentation/pin_sent_message.dart';
import '../../../translation/presentation/widgets/context_meter.dart';
import '../../../translation/presentation/widgets/work_panes.dart';
import '../review_providers.dart';
import 'edit_diff_text.dart';

/// The book screen's tab that holds the assistant.
const assistantTabIndex = 2;

/// Brings the assistant into view: its tab, or on a wide window its pane
/// beside the others.
void showAssistant(BuildContext context, WidgetRef ref) {
  if (!assistantInSidePane(context, ref)) {
    ref.read(mainTabRequestProvider.notifier).state = assistantTabIndex;
  }
}

/// Whether a wide window shows the assistant beside the other views.
bool assistantInSidePane(BuildContext context, WidgetRef ref) {
  final size = MediaQuery.sizeOf(context);
  return showsWorkPanes(size) &&
      fittingPanes(
        ref.read(openPanesProvider),
        size.width,
      ).contains(assistantTabIndex);
}

/// The editing assistant: a chat that reads the book, flags problems and
/// proposes edits for the user to approve.
class EditorChatPanel extends ConsumerStatefulWidget {
  const EditorChatPanel({super.key, required this.bookId, this.onClose});

  final String bookId;
  final VoidCallback? onClose;

  @override
  ConsumerState<EditorChatPanel> createState() => _EditorChatPanelState();
}

class _EditorChatPanelState extends ConsumerState<EditorChatPanel>
    with PinSentMessage {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _conversation = ConversationController();

  /// Folded tool groups the user opened, by their entry id.
  final _openToolGroups = <String>{};

  @override
  ConversationController get pinController => _conversation;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _conversation.dispose();
    super.dispose();
  }

  void _send(EditorChat chat, String text) {
    if (text.trim().isEmpty) return;
    _text.clear();
    final added = ref.read(addedParagraphsProvider(widget.bookId).notifier);
    chat.send(text, added: added.state);
    added.state = const [];
    // The sent message moves to the top and the reply appears under it.
    pinSentMessage(() => _lastUserEntryId(chat));
  }

  static String? _lastUserEntryId(EditorChat chat) =>
      chat.entries.whereType<UserEntry>().lastOrNull?.id;

  @override
  Widget build(BuildContext context) {
    final chat = ref.watch(editorChatProvider(widget.bookId));
    final theme = Theme.of(context);

    if (chat == null) {
      return _Shell(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'The editing assistant needs a model with tool calling. '
              'Choose one in Settings.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
      );
    }

    final shown = foldToolRuns(chat.entries, busy: chat.busy);
    final items = [
      for (final e in shown)
        ConversationItem(
          id: e.id,
          role: e is UserEntry
              ? ConversationRole.user
              : e is AssistantEntry
              ? ConversationRole.assistant
              : ConversationRole.custom,
          blocks: const [],
          metadata: e,
        ),
    ];
    final pending = chat.pendingProposals;
    final added = ref.watch(addedParagraphsProvider(widget.bookId));

    return _Shell(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Phones drop the segment icons so the row never wraps.
                final roomy = constraints.maxWidth >= 420;
                return Row(
                  children: [
                    SegmentedButton<EditorMode>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: [
                        ButtonSegment(
                          value: EditorMode.discuss,
                          label: const Text('Discuss'),
                          icon: roomy
                              ? const Icon(Icons.forum_outlined, size: 16)
                              : null,
                        ),
                        ButtonSegment(
                          value: EditorMode.edit,
                          label: const Text('Edit'),
                          icon: roomy
                              ? const Icon(Icons.edit_outlined, size: 16)
                              : null,
                        ),
                      ],
                      selected: {chat.mode},
                      onSelectionChanged: (s) => chat.setMode(s.first),
                    ),
                    const SizedBox(width: 4),
                    // A toggle icon rather than a labelled switch, so the bar
                    // fits a phone; filled while edits are applied without asking.
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      key: const Key('editor-auto-approve'),
                      tooltip: chat.autoApprove
                          ? 'Auto-approve is on: edits are applied without asking'
                          : 'Auto-approve edits (apply without asking)',
                      isSelected: chat.autoApprove,
                      icon: const Icon(Icons.done_all),
                      style: chat.autoApprove
                          ? IconButton.styleFrom(
                              backgroundColor:
                                  theme.colorScheme.secondaryContainer,
                              foregroundColor:
                                  theme.colorScheme.onSecondaryContainer,
                            )
                          : null,
                      onPressed: chat.mode == EditorMode.edit
                          ? () => chat.setAutoApprove(!chat.autoApprove)
                          : null,
                    ),
                    const Spacer(),
                    AssistantContextMeterButton(bookId: widget.bookId),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'New conversation',
                      icon: const Icon(Icons.add_comment_outlined),
                      onPressed: chat.busy ? null : chat.clear,
                    ),
                    if (widget.onClose != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                        onPressed: widget.onClose,
                      ),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ChatConversationView(
              items: items,
              controller: _conversation,
              isLoading: false,
              // The newest entry grows in place while the assistant works
              // (streamed text, a tool row turning done), and whole entries
              // are added after it; both are followed unless the reader has
              // scrolled up.
              streamingItemId: chat.busy && shown.isNotEmpty
                  ? shown.last.id
                  : null,
              behavior: behaviorFor(busy: chat.busy),
              reserveTrailingViewport: reserveFor(busy: chat.busy),
              reserveAnchorItemId: _lastUserEntryId(chat),
              reserveAnchorAlignment: PinSentMessage.alignment,
              builders: ConversationBuilders(
                itemBuilder: (context, item, _) => _EntryView(
                  entry: item.metadata! as EditorEntry,
                  chat: chat,
                  openGroups: _openToolGroups,
                  onToggleGroup: (id) => setState(() {
                    if (!_openToolGroups.remove(id)) _openToolGroups.add(id);
                  }),
                ),
                emptyBuilder: (context) => const _Intro(),
              ),
              composer: ChatComposerConfig(
                textController: _text,
                focusNode: _focus,
                mode: chat.busy && !chat.awaitingApproval
                    ? ComposerMode.busy
                    : ComposerMode.compose,
                hintText: chat.mode == EditorMode.edit
                    ? 'Ask for a change, a check or a fix…'
                    : 'Ask about the translation…',
                status: chat.activity,
                submitInsideField: true,
                decoration: ChatComposerStyle.decoration(context),
                actionBuilder: ChatComposerStyle.action,
                submitOnEnter: true,
                onSubmit: (text) => _send(chat, text),
                onCancel: chat.cancel,
                above: pending.length > 1 || added.isNotEmpty
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (added.isNotEmpty)
                            _AddedChips(bookId: widget.bookId, added: added),
                          if (pending.length > 1)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                0,
                                12,
                                6,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${pending.length} changes waiting',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: chat.approveAll,
                                    child: const Text('Approve all'),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The paragraphs added to the next message, as chips over the field. A
/// chip opens its paragraph in Review; its x takes it out.
class _AddedChips extends ConsumerWidget {
  const _AddedChips({required this.bookId, required this.added});

  final String bookId;
  final List<AddedParagraph> added;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    void remove(AddedParagraph p) {
      final notifier = ref.read(addedParagraphsProvider(bookId).notifier);
      notifier.state = [
        for (final x in notifier.state)
          if (x != p) x,
      ];
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final p in added)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        key: ValueKey('added-${p.alias}'),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        tooltip: 'Open ${p.alias} in Review',
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: p.alias,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (p.preview.isNotEmpty)
                                  TextSpan(text: '  ${p.preview}'),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        onPressed: () {
                          ref
                              .read(
                                selectedReviewBatchProvider(bookId).notifier,
                              )
                              .state = p
                              .batchIndex;
                          ref.read(reviewFocusProvider(bookId).notifier).state =
                              [p.alias];
                          ref.read(mainTabRequestProvider.notifier).state = 1;
                        },
                        deleteButtonTooltipMessage: 'Remove',
                        onDeleted: () => remove(p),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (added.length > 1)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove all',
              icon: const Icon(Icons.clear_all),
              onPressed: () =>
                  ref.read(addedParagraphsProvider(bookId).notifier).state =
                      const [],
            ),
        ],
      ),
    );
  }
}

/// The panel's background. The tab (or the side pane's switch) already
/// names the assistant, so there is no title bar of its own.
class _Shell extends StatelessWidget {
  const _Shell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(color: Theme.of(context).colorScheme.surface, child: child);
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Dimmed so the example text reads as a hint, not as a message.
    final dim = theme.colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Ask about the translation or for changes.',
            style: theme.textTheme.titleSmall?.copyWith(
              color: dim.withValues(alpha: 0.7),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            'For example: “Call her Yuki everywhere, not Yukki”.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: dim.withValues(alpha: 0.5),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({
    required this.entry,
    required this.chat,
    this.openGroups = const {},
    this.onToggleGroup,
  });

  final EditorEntry entry;
  final EditorChat chat;
  final Set<String> openGroups;
  final ValueChanged<String>? onToggleGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return switch (entry) {
      UserEntry(:final text, :final mode, :final added) => Padding(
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
                if (added.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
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
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        ),
                      ],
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
        child: ChatText.sized(context, MarkdownBlockView(source: text)),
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
  const _ProposalCard({super.key, required this.proposal, required this.chat});

  final EditProposal proposal;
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
      TextField(
        controller: _reason,
        autofocus: true,
        minLines: 1,
        maxLines: 4,
        textAlignVertical: TextAlignVertical.top,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _reject(),
        decoration: InputDecoration(
          hintText: 'Why? (optional)',
          isDense: true,
          contentPadding: ChatComposerStyle.densePadding,
          border: const OutlineInputBorder(),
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
            for (final row in preview.rows) ...[
              const SizedBox(height: 8),
              Text(
                '${row.alias}  ${row.source}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
              const SizedBox(height: 2),
              EditDiffText(before: row.before, after: row.after),
            ],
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
            if (decided == null && _asking)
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
              _SkippedActions(proposal: proposal, chat: chat)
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
/// applied, and still can be.
class _SkippedActions extends StatelessWidget {
  const _SkippedActions({required this.proposal, required this.chat});

  final EditProposal proposal;
  final EditorChat chat;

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
