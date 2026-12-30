import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/presentation/app_snack_bar.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../domain/added_paragraphs.dart';
import '../../domain/editor_chat.dart';
import '../../domain/editor_tasks.dart';
import '../../domain/editor_tools.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/pin_sent_message.dart';
import '../../../translation/presentation/widgets/context_meter.dart';
import '../../../translation/presentation/widgets/work_panes.dart';
import '../review_providers.dart';
import 'editor_entry_view.dart';
import 'paragraph_peek.dart';
import 'recent_chats_sheet.dart';

/// The book screen's tab that holds the assistant.
const assistantTabIndex = 2;

/// Brings the assistant into view: its tab, or on a wide window its pane
/// beside the others.
void showAssistant(BuildContext context, WidgetRef ref) {
  if (!assistantInSidePane(context, ref)) {
    ref.read(mainTabRequestProvider.notifier).state = assistantTabIndex;
  }
}

/// Sends the assistant [request] in [mode] and shows it at work. While it is
/// still busy, or waits for an answer about its edits, the chat opens as it
/// is: a new message would close those.
void askAssistant(
  BuildContext context,
  WidgetRef ref,
  String bookId,
  String request, {
  required EditorMode mode,
}) {
  final chat = ref.read(editorChatProvider(bookId));
  final snacks = Snacks.of(context);
  if (chat == null) {
    snacks.warning('Choose a model that supports tool calls in Settings.');
    return;
  }
  showAssistant(context, ref);
  if (chat.busy || chat.pendingProposals.isNotEmpty) {
    snacks.info(
      chat.pendingProposals.isNotEmpty
          ? 'Decide on the edits waiting in the chat first.'
          : 'The assistant is still working. Try again once it is done.',
    );
    return;
  }
  chat.setMode(mode);
  chat.send(request);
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

  /// The chat on screen ([EditorChat.conversation]).
  int? _conversationShown;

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

    if (_conversationShown != chat.conversation) {
      if (_conversationShown != null) unpinSentMessage();
      _conversationShown = chat.conversation;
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
                    // Shrinks a little where large text leaves no room
                    // for the buttons beside it.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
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
                                        ? const Icon(
                                            Icons.forum_outlined,
                                            size: 16,
                                          )
                                        : null,
                                  ),
                                  ButtonSegment(
                                    value: EditorMode.edit,
                                    label: const Text('Edit'),
                                    icon: roomy
                                        ? const Icon(
                                            Icons.edit_outlined,
                                            size: 16,
                                          )
                                        : null,
                                  ),
                                ],
                                selected: {chat.mode},
                                onSelectionChanged: (s) =>
                                    chat.setMode(s.first),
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
                                        backgroundColor: theme
                                            .colorScheme
                                            .secondaryContainer,
                                        foregroundColor: theme
                                            .colorScheme
                                            .onSecondaryContainer,
                                      )
                                    : null,
                                onPressed: chat.mode == EditorMode.edit
                                    ? () =>
                                          chat.setAutoApprove(!chat.autoApprove)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    AssistantContextMeterButton(bookId: widget.bookId),
                    IconButton(
                      key: const Key('recent-chats'),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Recent chats',
                      icon: const Icon(Icons.history),
                      onPressed: () => showRecentChats(context, widget.bookId),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: 'New conversation',
                      icon: const Icon(Icons.add_comment_outlined),
                      onPressed: chat.busy ? null : chat.startNew,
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
              // Another chat opens at its own end, not where this one was.
              key: ValueKey(chat.conversation),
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
                itemBuilder: (context, item, _) => EditorEntryView(
                  entry: item.metadata! as EditorEntry,
                  chat: chat,
                  onOpenInReview: (aliases) =>
                      _openInReview(ref, widget.bookId, aliases),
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
                actionBuilder: ChatComposerStyle.actionFor(_text),
                submitOnEnter: true,
                onSubmit: (text) => _send(chat, text),
                onCancel: chat.cancel,
                above:
                    chat.tasks != null || pending.length > 1 || added.isNotEmpty
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (chat.tasks case final tasks?)
                            _TaskStrip(
                              key: ValueKey('tasks-${chat.conversation}'),
                              tasks: tasks,
                              onRemove: chat.busy ? null : chat.dropTasks,
                            ),
                          if (added.isNotEmpty)
                            _AddedChips(bookId: widget.bookId, added: added),
                          if (pending.length > 1) ApproveAllRow(chat: chat),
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

/// Brings [aliases], paragraphs of one chapter, into view in Review.
void _openInReview(WidgetRef ref, String bookId, List<String> aliases) {
  ref.read(selectedReviewChapterProvider(bookId).notifier).state =
      ChapterText.parseAlias(aliases.first)!.chapterIndex;
  ref.read(reviewFocusProvider(bookId).notifier).state = aliases;
  ref.read(mainTabRequestProvider.notifier).state = 1;
}

/// The paragraphs added to the next message, as chips over the field. A
/// chip shows its paragraph; its x takes it out.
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
                        tooltip: 'Show ${p.alias}',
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
                        onPressed: () => showParagraphs(
                          context,
                          bookId: bookId,
                          spans: [
                            (
                              chapterIndex: p.chapterIndex,
                              from: p.number,
                              to: p.number,
                            ),
                          ],
                          words: {p.alias: p.words},
                          onOpenInReview: (aliases) =>
                              _openInReview(ref, bookId, aliases),
                        ),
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

/// The assistant's task list over the field: how far the job is and the
/// step it is on. A tap opens the whole list.
class _TaskStrip extends StatefulWidget {
  const _TaskStrip({super.key, required this.tasks, required this.onRemove});

  final EditorTaskList tasks;

  /// Null while the assistant works.
  final VoidCallback? onRemove;

  @override
  State<_TaskStrip> createState() => _TaskStripState();
}

class _TaskStripState extends State<_TaskStrip> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final list = widget.tasks;
    final current = list.current;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                key: const Key('assistant-tasks'),
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: [
                      Icon(
                        list.isDone ? Icons.task_alt : Icons.checklist,
                        size: 18,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${list.doneCount} of ${list.tasks.length} done'
                          '${current == null ? '' : ' · $current'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Icon(
                        _open ? Icons.expand_more : Icons.expand_less,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Remove the task list',
              icon: const Icon(Icons.close, size: 18),
              onPressed: widget.onRemove,
            ),
          ],
        ),
        if (_open)
          ConstrainedBox(
            // Leaves the chat in view, also over a phone's keyboard.
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height / 5,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              children: [
                for (final t in list.tasks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          switch (t.status) {
                            EditorTaskStatus.todo =>
                              Icons.radio_button_unchecked,
                            EditorTaskStatus.doing => Icons.timelapse,
                            EditorTaskStatus.done => Icons.check_circle,
                          },
                          size: 16,
                          color: t.status == EditorTaskStatus.todo
                              ? colors.onSurfaceVariant
                              : colors.primary,
                          semanticLabel: switch (t.status) {
                            EditorTaskStatus.todo => 'Not started',
                            EditorTaskStatus.doing => 'In progress',
                            EditorTaskStatus.done => 'Done',
                          },
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(t.text, style: theme.textTheme.bodySmall),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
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
