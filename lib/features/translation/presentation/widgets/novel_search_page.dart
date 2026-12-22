import 'package:conversation_ui/conversation_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart' show StateProvider;

import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../input/domain/syosetu/narou_search_api.dart';
import '../../../input/domain/syosetu/novel_search_agent.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../core/utils/open_link.dart';
import '../../../books/presentation/book_navigation.dart';
import '../../../books/presentation/english_release_link.dart';
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../../../library_chat/domain/library_proposal.dart';
import '../../../library_chat/presentation/library_proposal_card.dart';
import '../../../library_chat/presentation/library_proposals.dart';
import '../providers/novel_search.dart';
import '../providers/web_novel_imports.dart';
import 'context_meter.dart';
import 'syosetu_import_dialog.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../../ai/presentation/pin_sent_message.dart';

/// Opens the search screen. Novels are imported from it without leaving
/// it: Import opens the Import screen over the chat, and the card follows
/// the import.
Future<void> showNovelSearch(BuildContext context) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => const NovelSearchPage()));

/// Words another screen put in the library chat's field, taken by the chat
/// when it shows them.
final libraryChatDraftProvider = StateProvider<String?>((ref) => null);

/// Opens a new library chat with [message] written in its field but not
/// sent, so the user can say more first, such as how to sort. A chat still
/// being answered stays open instead of a new one.
Future<void> askLibraryChat(
  BuildContext context,
  WidgetRef ref,
  String message,
) {
  ref.read(novelSearchProvider).startNew();
  ref.read(libraryChatDraftProvider.notifier).state = message;
  return findAndImportNovel(context);
}

/// The newest import of [novel] this session, if any.
WebNovelImport? importOfNovel(List<WebNovelImport> jobs, FoundNovel novel) {
  final key = SyosetuNovelRef.fromUserInput(novel.link)?.fileKey;
  if (key == null) return null;
  final bookId = webNovelBookId(key);
  return jobs.reversed.where((j) => j.targetBookId == bookId).firstOrNull;
}

/// What one entry of the search chat shows.
enum _EntryKind { user, assistant, error }

/// How far text sits from a result card's edge. Plain chat text (answers,
/// progress, errors) is inset by the same amount so it lines up with the
/// text in the cards.
const _cardTextInset = 14.0;

Widget _plain(Widget child) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: _cardTextInset),
  child: child,
);

class _Entry {
  const _Entry(this.kind, {this.round, this.index = 0});

  final _EntryKind kind;
  final NovelSearchRound? round;
  final int index;
}

/// The library's chat. The user describes what they want to read in English;
/// the model may ask a short clarifying question, searches the Japanese
/// sites and answers with result cards, and answers questions about them.
/// It also answers about the user's own books and proposes changes to the
/// library, each a card to approve. Every chat is saved.
class NovelSearchPage extends ConsumerStatefulWidget {
  const NovelSearchPage({super.key});

  @override
  ConsumerState<NovelSearchPage> createState() => _NovelSearchPageState();
}

class _NovelSearchPageState extends ConsumerState<NovelSearchPage>
    with PinSentMessage {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _conversation = ConversationController();

  @override
  ConversationController get pinController => _conversation;

  /// The newest request, which a send pins to the top.
  String? _lastUserItemId() {
    final rounds = ref.read(novelSearchProvider).rounds;
    return rounds.isEmpty ? null : 'u${rounds.length - 1}';
  }

  /// Results left open above the newest message until the next send. The
  /// newest results show open and older ones fold, so without this a reply
  /// with results would fold the ones above the pinned message, the chat
  /// would get shorter above it and the view would land at the end.
  /// Held with the chat's id, since another saved search can be opened.
  ({String? chat, int index})? _keptOpen;

  /// Called before a message is pinned: what is open now stays open
  /// while the reply comes in, and anything older folds right away.
  void _keepOpenResults() {
    final search = ref.read(novelSearchProvider);
    final open = search.rounds.lastIndexWhere((r) => r.picks != null);
    _keptOpen = open < 0 ? null : (chat: search.currentId, index: open);
  }

  /// The message being edited (its index), like ChapterAI's brainstorm:
  /// long-press your message, change it in the field and send, and the
  /// chat from there is asked again.
  int? _editing;

  @override
  void initState() {
    super.initState();
    ref.listenManual(libraryChatDraftProvider, (_, draft) {
      if (draft == null) return;
      // Once the frame is done: a provider can't change while one builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _editing = null);
        _draftBeforeEdit = '';
        _text.text = draft;
        _text.selection = TextSelection.collapsed(offset: draft.length);
        ref.read(libraryChatDraftProvider.notifier).state = null;
        _focus.requestFocus();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    }, fireImmediately: true);
  }

  /// What was in the field before an edit began; Cancel puts it back.
  String _draftBeforeEdit = '';

  void _startEdit(int index, NovelSearchRound round) {
    final search = ref.read(novelSearchProvider);
    if (!search.canEdit) return;
    if (_editing == null) _draftBeforeEdit = _text.text;
    setState(() => _editing = index);
    _text.text = round.request;
    _text.selection = TextSelection.collapsed(offset: round.request.length);
    _conversation.scrollToItem('u$index', alignment: PinSentMessage.alignment);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _cancelEdit() {
    if (_editing == null) return;
    setState(() => _editing = null);
    _text.text = _draftBeforeEdit;
    _draftBeforeEdit = '';
    _focus.unfocus();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _conversation.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    _keepOpenResults();
    final editing = _editing;
    if (editing != null) {
      setState(() => _editing = null);
      _draftBeforeEdit = '';
      ref
          .read(novelSearchProvider)
          .edit(editing, text, ai: ref.read(aiServiceProvider));
    } else {
      ref.read(novelSearchProvider).send(text, ai: ref.read(aiServiceProvider));
    }
    _text.clear();
    pinSentMessage(_lastUserItemId);
  }

  /// Opens the Import screen for a novel the chat offered to import; the
  /// card says so once the import starts.
  void _importProposed(ImportProposal proposal) => showSyosetuImportDialog(
    context,
    link: proposal.link,
    englishTitle: proposal.englishTitle,
    onStarted: () => ref.read(libraryProposalsProvider).apply(proposal),
  );

  /// The result cards of one answer.
  List<Widget> _cards(
    NovelSearch search,
    NovelSearchRound round,
    List<WebNovelImport> jobs,
  ) => [
    for (final (i, pick) in (round.picks ?? const <NovelPick>[]).indexed)
      NovelPickCard(
        importJob: jobs.isEmpty ? null : importOfNovel(jobs, pick.novel),
        onShowImport: (job) => showWebNovelImport(context, job),
        onOpenBook: (bookId) => BookRoutes.openPage(context, bookId),
        key: ValueKey('${pick.novel.site.name}:${pick.novel.ncode}'),
        rank: i + 1,
        pick: pick,
        busy: search.busy,
        imported: search.isImported(pick),
        inLibrary: search.isInLibrary(pick),
        englishRelease: EnglishReleaseLink(title: pick.novel.title),
        attached: search.attached.any((a) => a.novel.link == pick.novel.link),
        onImport: () {
          // A running import shows its progress instead of a second one.
          final job = importOfNovel(jobs, pick.novel);
          if (job != null && job.running) {
            showWebNovelImport(context, job);
            return;
          }
          showSyosetuImportDialog(
            context,
            link: pick.novel.link,
            englishTitle: pick.englishTitle,
            onStarted: () => search.markImported(pick),
          );
        },
        onReference: () {
          if (search.attached.any((a) => a.novel.link == pick.novel.link)) {
            search.detach(pick);
          } else {
            search.attach(pick);
            _focus.requestFocus();
          }
        },
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(novelSearchProvider);
    final jobs = ref.watch(webNovelImportsProvider);
    final theme = Theme.of(context);
    // Phones give the cards the width instead of side padding.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final side = narrow ? 0.0 : 12.0;
    final failed = search.failedText;
    if (failed != null) {
      search.failedText = null;
      if (_text.text.trim().isEmpty) _text.text = failed;
    }
    // An edit whose reply failed opens again, with the edited words.
    final failedEdit = search.failedEdit;
    if (failedEdit != null) {
      search.failedEdit = null;
      if (failedEdit.index < search.rounds.length) {
        _editing = failedEdit.index;
        _text.text = failedEdit.text;
      }
    }
    final editing = search.busy ? null : _editing;
    final rounds = search.rounds;
    // The newest answer with results shows them open; older ones fold,
    // except those kept open since the last send (see [_keptOpen]).
    final openResults = rounds.lastIndexWhere((r) => r.picks != null);
    final keptOpen = _keptOpen?.chat == search.currentId
        ? _keptOpen?.index
        : null;
    final items = <ConversationItem>[
      for (final (i, round) in rounds.indexed) ...[
        ConversationItem(
          id: 'u$i',
          role: ConversationRole.user,
          blocks: const [],
          metadata: _Entry(_EntryKind.user, round: round, index: i),
        ),
        if (round.answered || (search.busy && i == rounds.length - 1))
          ConversationItem(
            id: 'a$i',
            role: ConversationRole.assistant,
            blocks: const [],
            metadata: _Entry(_EntryKind.assistant, round: round, index: i),
          ),
      ],
      if (search.error != null)
        ConversationItem(
          id: 'error',
          role: ConversationRole.custom,
          blocks: const [],
          metadata: const _Entry(_EntryKind.error),
        ),
    ];

    Widget entryContent(_Entry e) {
      final round = e.round;
      switch (e.kind) {
        case _EntryKind.error:
          return Padding(
            padding: EdgeInsets.fromLTRB(
              side + _cardTextInset,
              4,
              side + _cardTextInset,
              8,
            ),
            child: Text(
              search.error ?? '',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          );
        case _EntryKind.user:
          return _UserBubble(
            round!,
            narrow: narrow,
            editing: editing == e.index,
            onLongPress: search.canEdit && editing == null
                ? () => _startEdit(e.index, round)
                : null,
          );
        case _EntryKind.assistant:
          final latest = e.index == rounds.length - 1;
          return Padding(
            padding: EdgeInsets.fromLTRB(side, 4, side, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!round!.answered)
                  _plain(
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            search.activity ?? 'Working…',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (round.answer != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _cardTextInset,
                      0,
                      _cardTextInset,
                      8,
                    ),
                    child: ChatText.sized(
                      context,
                      MarkdownBlockView(source: round.answer!),
                    ),
                  ),
                for (final (i, proposal) in round.proposals.indexed)
                  LibraryProposalCard(
                    key: ValueKey('proposal-${e.index}-$i'),
                    proposal: proposal,
                    busy: search.busy,
                    onImport: _importProposed,
                  ),
                if (latest && !search.busy && round.options.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _cardTextInset,
                      0,
                      _cardTextInset,
                      8,
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final option in round.options)
                          ActionChip(
                            label: Text(option),
                            onPressed: () => _send(option),
                          ),
                      ],
                    ),
                  ),
                if (round.picks != null && round.picks!.isEmpty)
                  _plain(
                    const Text(
                      'Nothing fit. Try describing it differently, or with '
                      'fewer conditions.',
                    ),
                  ),
                if (round.picks != null && round.picks!.isNotEmpty)
                  if (e.index == openResults || e.index == keptOpen)
                    ..._cards(search, round, jobs)
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        key: PageStorageKey('results-${e.index}'),
                        shape: const Border(),
                        leading: Icon(
                          Icons.history,
                          color: theme.colorScheme.outline,
                        ),
                        title: Text(
                          '${round.picks!.length} '
                          '${round.picks!.length == 1 ? 'result' : 'results'}',
                        ),
                        subtitle: Text(
                          round.picks!
                              .take(3)
                              .map((p) => p.englishTitle)
                              .join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        childrenPadding: EdgeInsets.fromLTRB(
                          narrow ? 4 : 8,
                          0,
                          narrow ? 4 : 8,
                          8,
                        ),
                        children: _cards(search, round, jobs),
                      ),
                    ),
              ],
            ),
          );
      }
    }

    Widget entry(_Entry e) {
      final child = entryContent(e);
      if (editing == null) return child;
      // While a message is edited the rest of the chat fades and taps on it
      // (which reach the page's tap handler) end the edit.
      final edited = e.kind == _EntryKind.user && e.index == editing;
      return IgnorePointer(
        ignoring: !edited,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 300),
          opacity: edited ? 1 : 0.3,
          child: child,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Wide: the saved searches can stay open beside the chat.
        final dockable = constraints.maxWidth >= savedSearchesDockWidth;
        final docked = dockable && _savedDocked && search.saved.isNotEmpty;
        return PopScope(
          // Back leaves the edit first, the screen on the next press.
          canPop: editing == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _cancelEdit();
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(
                search.title ?? 'Library chat',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              actions: [
                const NovelSearchContextMeterButton(),
                if (search.saved.isNotEmpty)
                  IconButton(
                    key: const Key('saved-searches'),
                    tooltip: docked ? 'Hide saved chats' : 'Saved chats',
                    isSelected: docked,
                    icon: Badge.count(
                      count: search.saved.length,
                      child: const Icon(Icons.history),
                    ),
                    onPressed: () {
                      if (!dockable) {
                        showSavedSearches(context);
                        return;
                      }
                      setState(() {
                        ref
                            .read(sharedPreferencesProvider)
                            .setBool(_savedDockedKey, !docked);
                      });
                    },
                  ),
                if (search.rounds.isNotEmpty && !search.busy)
                  IconButton(
                    key: const Key('new-search'),
                    tooltip:
                        search.attached.isEmpty && search.attachedBooks.isEmpty
                        ? 'New chat (this one stays saved)'
                        : 'New chat with the attached novels (this one stays '
                              'saved)',
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      search.startNew(keepAttachments: true);
                      _text.clear();
                    },
                  ),
              ],
            ),
            body: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: GestureDetector(
                          // A tap on the chat (not on a button or the field) closes the
                          // keyboard.
                          behavior: HitTestBehavior.translucent,
                          onTap: () {
                            if (_editing != null) {
                              _cancelEdit();
                            } else {
                              FocusScope.of(context).unfocus();
                            }
                          },
                          child: ChatConversationView(
                            theme: ConversationThemeData(
                              viewportPadding: EdgeInsets.symmetric(
                                horizontal: narrow ? 8 : 16,
                                vertical: 12,
                              ),
                              itemPadding: const EdgeInsets.only(bottom: 4),
                            ),
                            items: items,
                            controller: _conversation,
                            streamingItemId: search.busy && rounds.isNotEmpty
                                ? 'a${rounds.length - 1}'
                                : null,
                            behavior: behaviorFor(busy: search.busy),
                            reserveTrailingViewport: reserveFor(
                              busy: search.busy,
                            ),
                            reserveAnchorItemId: rounds.isEmpty
                                ? null
                                : 'u${rounds.length - 1}',
                            reserveAnchorAlignment: PinSentMessage.alignment,
                            builders: ConversationBuilders(
                              itemBuilder: (context, item, _) =>
                                  entry(item.metadata! as _Entry),
                              emptyBuilder: (context) =>
                                  _Intro(onExample: _send),
                            ),
                            composer: ChatComposerConfig(
                              textController: _text,
                              focusNode: _focus,
                              mode: search.busy
                                  ? ComposerMode.busy
                                  : editing != null
                                  ? ComposerMode.edit
                                  : ComposerMode.compose,
                              hintText: editing != null
                                  ? 'Edit your message…'
                                  : rounds.isEmpty
                                  ? 'Find a novel or ask about your books'
                                  : 'Reply, refine or ask…',
                              submitInsideField: true,
                              decoration: ChatComposerStyle.decoration(context),
                              actionBuilder: ChatComposerStyle.action,
                              submitOnEnter: true,
                              onSubmit: _send,
                              onCancel: search.stop,
                              above: editing != null
                                  ? _EditBar(onCancel: _cancelEdit)
                                  : search.attached.isEmpty &&
                                        search.attachedBooks.isEmpty
                                  ? null
                                  : Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        0,
                                        12,
                                        6,
                                      ),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          for (final pick in search.attached)
                                            InputChip(
                                              key: Key(
                                                'attached-${pick.novel.ncode}',
                                              ),
                                              avatar: const Icon(
                                                Icons.menu_book,
                                                size: 16,
                                              ),
                                              label: Text(
                                                pick.englishTitle,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              onDeleted: () =>
                                                  search.detach(pick),
                                            ),
                                          for (final book
                                              in search.attachedBooks)
                                            InputChip(
                                              key: Key(
                                                'attached-book-${book.title}',
                                              ),
                                              avatar: const Icon(
                                                Icons.local_library_outlined,
                                                size: 16,
                                              ),
                                              label: Text(
                                                book.title,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              onDeleted: () =>
                                                  search.detachBook(book),
                                            ),
                                          _MoreLikeChip(
                                            field: _text,
                                            several:
                                                search.attached.length +
                                                    search
                                                        .attachedBooks
                                                        .length >
                                                1,
                                            onSend: search.busy ? null : _send,
                                          ),
                                        ],
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (docked) ...[
                  const VerticalDivider(width: 1),
                  const SizedBox(
                    width: 300,
                    child: SafeArea(
                      top: false,
                      left: false,
                      child: _SavedSearches(docked: true),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Whether the saved searches stay open beside the chat on a wide
  /// window. Remembered between runs.
  bool get _savedDocked =>
      ref.read(sharedPreferencesProvider).getBool(_savedDockedKey) ?? true;

  static const _savedDockedKey = 'saved_searches_docked';
}

/// The narrowest search screen that keeps the saved searches open beside
/// the chat, on the right under their button.
const savedSearchesDockWidth = 900.0;

/// With novels attached and nothing written yet: asks for others like them
/// in one tap. Writing something hides it, since the message then says what
/// is wanted.
class _MoreLikeChip extends StatelessWidget {
  const _MoreLikeChip({
    required this.field,
    required this.several,
    required this.onSend,
  });

  final TextEditingController field;
  final bool several;
  final ValueChanged<String>? onSend;

  @override
  Widget build(BuildContext context) {
    final label = several ? 'More like these' : 'More like this';
    return ValueListenableBuilder(
      valueListenable: field,
      builder: (context, value, _) => value.text.trim().isNotEmpty
          ? const SizedBox.shrink()
          : ActionChip(
              key: const Key('more-like'),
              label: Text(label),
              onPressed: onSend == null ? null : () => onSend!(label),
            ),
    );
  }
}

/// Over the field while a message is edited: what is happening and a way
/// out.
class _EditBar extends StatelessWidget {
  const _EditBar({required this.onCancel});

  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 4, 2),
      child: Row(
        children: [
          Icon(Icons.edit_outlined, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Editing your message. The chat after it will be replaced.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          TextButton(
            key: const Key('cancel-edit'),
            onPressed: onCancel,
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}

/// The user's message, with the novels it was about. Long-press edits it.
class _UserBubble extends StatelessWidget {
  const _UserBubble(
    this.round, {
    this.narrow = false,
    this.editing = false,
    this.onLongPress,
  });

  final NovelSearchRound round;
  final bool narrow;

  /// Whether this message is being edited; it gets a border.
  final bool editing;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(narrow ? 40 : 48, 8, narrow ? 0 : 12, 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onLongPress: onLongPress,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            // The border takes 2.5 of the usual 14 by 10 padding.
            padding: const EdgeInsets.symmetric(
              horizontal: 11.5,
              vertical: 7.5,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: editing ? theme.colorScheme.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Plain text, so a long press edits instead of selecting.
                Text(
                  round.request,
                  style: ChatText.of(
                    context,
                  )?.copyWith(color: theme.colorScheme.onPrimaryContainer),
                ),
                for (final title in round.attached)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.menu_book,
                          size: 14,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            title,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown before the first message.
class _Intro extends StatelessWidget {
  const _Intro({required this.onExample});

  final ValueChanged<String> onExample;

  static const _examples = [
    'Finished isekai with slow-life farming, over 300 chapters, no harem',
    'A villainess romance where she gets her revenge',
    "What's popular this week?",
    'What did I leave half read?',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Find something to read, or ask about your books.',
            style: theme.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Describe a novel to find ones that fit on Syosetu, Kakuyomu and '
            'AlphaPolis. I can also sort your shelves, fix titles and queue '
            'translations; you approve each change.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final example in _examples)
                ActionChip(
                  label: Text(example),
                  onPressed: () => onExample(example),
                ),
            ],
          ),
        ],
      ),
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
  const _SavedSearches({this.docked = false});

  /// Open beside the chat rather than in a sheet: the list fills the
  /// height and stays open after a search is picked.
  final bool docked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(novelSearchProvider);
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: docked
            ? double.infinity
            : MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: Column(
        mainAxisSize: docked ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, docked ? 16 : 0, 20, 8),
            child: Text('Saved chats', style: theme.textTheme.titleMedium),
          ),
          if (search.saved.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('No saved chats yet.'),
            ),
          Flexible(
            child: ListView(
              shrinkWrap: !docked,
              children: [
                for (final saved in search.saved)
                  ListTile(
                    key: ValueKey(saved.id),
                    selected: saved.id == search.currentId,
                    selectedTileColor: docked
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
                        : null,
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
                            if (!docked) Navigator.of(context).pop();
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
                                  title: const Text('Delete this chat?'),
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
/// fits, and the Reference and Import buttons. Tapping it shows the
/// original synopsis.
class NovelPickCard extends StatefulWidget {
  const NovelPickCard({
    super.key,
    required this.rank,
    required this.pick,
    required this.onImport,
    this.onReference,
    this.busy = false,
    this.imported = false,
    this.inLibrary = false,
    this.attached = false,
    this.importJob,
    this.onShowImport,
    this.onOpenBook,
    this.englishRelease,
  });

  final int rank;
  final NovelPick pick;
  final VoidCallback onImport;

  /// Attaches this novel to the next chat message (or takes it off).
  final VoidCallback? onReference;

  /// Attached to the next message.
  final bool attached;
  final bool busy;

  /// Imported from these results before; Import then loads more episodes.
  final bool imported;

  /// Already in the library (however it got there); Import then loads
  /// more chapters too.
  final bool inLibrary;

  /// The newest import of this novel, which the card follows.
  final WebNovelImport? importJob;

  /// Opens the Import screen of [importJob] again.
  final void Function(WebNovelImport job)? onShowImport;

  /// Says whether the novel has an English version already.
  final Widget? englishRelease;

  /// Opens the book an import made.
  final void Function(String bookId)? onOpenBook;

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
      if (!novel.shortStory && novel.episodes > 0) '${novel.episodes} chapters',
      '${formatCount(novel.characters)} chars',
      if (novel.points > 0) '${formatCount(novel.points)} pts',
    ].join(' · ');
    final dates = novelDatesLabel(novel);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      // Only the "original" line shows the Japanese; a tap anywhere else on
      // the card just closes the keyboard, as elsewhere in the chat.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            _cardTextInset,
            12,
            _cardTextInset,
            8,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.rank}. ${pick.englishTitle}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              // The Japanese title is part of the original, behind a tap.
              Text(novel.writer, style: muted),
              const SizedBox(height: 4),
              Text(facts, style: muted),
              if (dates != null) Text(dates, style: muted),
              ?widget.englishRelease,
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
                  '${novel.title}\n${novel.link}\n'
                  '${novel.keywords.join(' ')}\n\n${novel.story}',
                  style: muted,
                ),
              ],
              const SizedBox(height: 2),
              InkWell(
                key: const Key('novel-pick-original'),
                borderRadius: BorderRadius.circular(4),
                onTap: () => setState(() => _original = !_original),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    _original
                        ? 'Tap to hide the original'
                        : 'Tap for the original',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) =>
                    _buttons(constraints.maxWidth < 420),
              ),
              if (widget.importJob case final job?) _importStatus(job),
            ],
          ),
        ),
      ),
    );
  }

  /// Where this novel's import is: progress while it runs, then what it
  /// did with a button to the book. Tapping it shows the Import screen.
  Widget _importStatus(WebNovelImport job) {
    final theme = Theme.of(context);
    final result = job.result;
    final failed =
        job.stage == WebNovelImportStage.failed ||
        job.stage == WebNovelImportStage.stopped;
    final String text;
    if (job.running) {
      text = 'Importing: ${job.shortProgress}';
    } else if (failed) {
      text = job.stage == WebNovelImportStage.stopped
          ? 'Import stopped'
          : 'Import failed';
    } else if (result != null && result.keptEpisodes > 0) {
      text = result.addedEpisodes == 0
          ? 'No new chapters to add'
          : 'Added ${result.addedEpisodes} chapters';
    } else {
      text = result == null
          ? 'Imported'
          : 'Imported ${result.episodeCount} chapters';
    }
    final bookId = job.bookId;
    return Padding(
      key: Key('import-status-${widget.pick.novel.ncode}'),
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (job.running)
            LinearProgressIndicator(value: job.progress?.fraction),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: widget.onShowImport == null
                      ? null
                      : () => widget.onShowImport!(job),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      text,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: failed ? theme.colorScheme.error : null,
                      ),
                    ),
                  ),
                ),
              ),
              if (job.running && widget.onShowImport != null)
                TextButton(
                  onPressed: () => widget.onShowImport!(job),
                  child: const Text('Details'),
                )
              else if (failed && widget.onShowImport != null)
                TextButton(
                  onPressed: widget.onImport,
                  child: const Text('Try again'),
                )
              else if (bookId != null && widget.onOpenBook != null)
                TextButton.icon(
                  key: Key('open-book-${widget.pick.novel.ncode}'),
                  onPressed: () => widget.onOpenBook!(bookId),
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('Open book'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Reference and Import in one row, with tight padding on phones.
  Widget _buttons(bool narrow) {
    final novel = widget.pick.novel;
    final style = narrow
        ? const ButtonStyle(
            visualDensity: VisualDensity.compact,
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 10),
            ),
            minimumSize: WidgetStatePropertyAll(Size(0, 36)),
          )
        : null;
    final iconSize = narrow ? 16.0 : 18.0;
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (widget.onReference != null)
          Flexible(
            child: TextButton.icon(
              key: Key('reference-${novel.ncode}'),
              style: style,
              onPressed: widget.onReference,
              icon: Icon(
                widget.attached ? Icons.check : Icons.attach_file,
                size: iconSize,
              ),
              label: Text(
                widget.attached ? 'Attached' : 'Reference',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        SizedBox(width: narrow ? 4 : 8),
        if (!novel.site.imports)
          FilledButton.tonalIcon(
            key: Key('open-site-${novel.ncode}'),
            style: style,
            onPressed: () => openInBrowser(context, novel.link),
            icon: Icon(Icons.open_in_new, size: iconSize),
            label: const Text('Open on site'),
          )
        else if (widget.imported || widget.inLibrary)
          OutlinedButton.icon(
            key: Key('import-${novel.ncode}'),
            style: style,
            onPressed: widget.onImport,
            icon: Icon(Icons.check, size: iconSize),
            label: Text(widget.inLibrary ? 'In library' : 'Imported'),
          )
        else
          FilledButton.tonal(
            key: Key('import-${novel.ncode}'),
            style: style,
            onPressed: widget.onImport,
            child: const Text('Import'),
          ),
      ],
    );
  }
}
