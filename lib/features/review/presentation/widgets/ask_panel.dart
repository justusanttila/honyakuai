import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../../core/language/book_languages.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/utils/open_link.dart';
import '../../../ai/domain/services/ai_service.dart';
import '../../../ai/presentation/chat_composer_style.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../reader/domain/original_text.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../domain/editor_chat.dart';
import '../../domain/passage_explainer.dart';
import '../../domain/review_repository.dart';
import '../review_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';
import 'editor_entry_view.dart';
import 'paragraph_fields.dart';
import 'paragraph_peek.dart';
import 'searchable_source.dart';

/// Opens the Ask panel on [selection], which lies in paragraphs [first] to
/// [last] of the chapter at [chapterIndex]. It explains the words at once;
/// writing back goes on with a model that can also change the translation.
///
/// With [canEdit] the panel can also show the paragraphs ready to type in,
/// and with [startEditing] it opens that way, without asking the model
/// anything. [openAssistant] brings the Assistant tab into view, for a conversation
/// taken along to it.
Future<void> askAboutSelection(
  BuildContext context,
  WidgetRef ref, {
  required String bookId,
  required int chapterIndex,
  required int first,
  int? last,
  required String selection,
  required VoidCallback openAssistant,
  bool inSource = false,
  bool original = false,
  bool canEdit = false,
  bool startEditing = false,
}) async {
  final snacks = Snacks.of(context);
  final ai = ref.read(aiServiceProvider);
  if (ai == null && !startEditing) {
    snacks.warning('Choose a model in Settings first.');
    return;
  }
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = ref.read(reviewRepositoryProvider);
  final database = ref.read(databaseProvider);
  final projectId = ref.read(currentProjectIdProvider);
  ExplainContext? passage;
  try {
    final chapter = await repository.chapter(bookId, chapterIndex);
    final glossary = await loadGlossary(
      database,
      projectId,
    ).catchError((_) => <Never>[]);
    final languages = await languagesOfBook(
      database,
      bookId,
      container.read(targetLanguageProvider),
    );
    passage = ExplainContext.fromDocument(
      // A book read as is: the paragraphs as the reader shows them, with
      // no translation.
      original ? originalText(chapter.document) : chapter.document,
      untranslated: original,
      languages: languages,
      first: first,
      last: last,
      selection: selection,
      glossary: glossary,
      inSource: inSource,
    );
  } catch (_) {
    passage = null;
  }
  if (!context.mounted) return;
  if (passage == null) {
    snacks.error('Could not find that paragraph.');
    return;
  }

  final workspace = container.read(editorWorkspaceProvider(bookId));
  // A book read as is has no translation to change.
  final canChange = ai != null && workspace != null && !original;
  // Holds the assistant's chat between opening the conversation in it and
  // the Assistant tab showing it.
  ProviderSubscription<EditorChat?>? assistant;

  final result = await showAskPanel(
    context,
    AskPanel(
      bookId: bookId,
      passage: passage,
      explainer: ai == null ? null : PassageExplainer(ai: ai, context: passage),
      startChat: !canChange
          ? null
          : (opening) => EditorChat.aside(
              workspace: workspace,
              backend: ai.toolBackend!,
              model: ai.model,
              database: database,
              systemPrompt: PassageExplainer.followUpPromptFor,
              toolNames: PassageExplainer.followUpTools,
              // Nothing from after the passage: it would give away what
              // comes later.
              summariesBefore: (chapterIndex: chapterIndex, number: first),
              opening: opening,
              contextLength: () => container
                  .read(translationContextSettingsProvider)
                  .contextLength,
            ),
      continueInAssistant: !canChange
          ? null
          : (chat) async {
              assistant ??= container.listen(
                editorChatProvider(bookId),
                (_, _) {},
              );
              return await assistant!.read()?.continueFrom(chat) ?? false;
            },
      editor: !canEdit || original
          ? null
          : ParagraphEditor(
              load: () async => (await repository.chapter(
                bookId,
                chapterIndex,
              )).document.range(first, last ?? first),
              save: (lines, before) async => repository.replaceLines(
                bookId: bookId,
                chapterIndex: chapterIndex,
                lines: lines,
                expectedBefore: before,
                byHand: true,
                glossary: await loadGlossary(database, projectId),
                description: lines.length == 1
                    ? 'Edited ${ChapterText.aliasFor(chapterIndex, lines.keys.single)}'
                    : null,
              ),
            ),
      startEditing: startEditing,
    ),
  );

  switch (result) {
    case AskSaved(:final edit):
      snacks.success(
        'Saved.',
        actionLabel: 'Undo',
        onAction: () async {
          try {
            await repository.undo(
              bookId,
              edit,
              await loadGlossary(database, projectId),
            );
            snacks.info('Undone.');
          } catch (e) {
            snacks.error('$e');
          }
        },
      );
    case AskTakenAlong():
      if (context.mounted) openAssistant();
    case null:
  }
  final held = assistant;
  if (held == null) return;
  // The tab holds the chat itself from its first frame on.
  WidgetsBinding.instance
    ..addPostFrameCallback((_) => held.close())
    ..scheduleFrame();
}

/// How the panel was closed, when there is something left to do.
sealed class AskResult {
  const AskResult();
}

/// A hand edit was saved.
class AskSaved extends AskResult {
  const AskSaved(this.edit);
  final TranslationEdit edit;
}

/// The conversation goes on in the Assistant tab.
class AskTakenAlong extends AskResult {
  const AskTakenAlong();
}

/// Shows [panel] at the bottom of the screen.
Future<AskResult?> showAskPanel(BuildContext context, AskPanel panel) =>
    showModalBottomSheet<AskResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => panel,
    );

/// Explains the selected words, then answers what the reader writes back.
///
/// The explanation is plain streamed text. From the second message on the
/// conversation is an [EditorChat.aside] ([startChat]), whose changes come
/// as cards to approve; without one, the follow-ups stay plain text too.
/// With an [editor] the paragraphs can also be typed in right here.
class AskPanel extends StatefulWidget {
  const AskPanel({
    super.key,
    required this.bookId,
    required this.passage,
    required this.explainer,
    this.startChat,
    this.continueInAssistant,
    this.editor,
    this.startEditing = false,
  }) : assert(explainer != null || (startEditing && editor != null));

  final String bookId;
  final ExplainContext passage;

  /// Null without a model: then the panel only edits.
  final PassageExplainer? explainer;

  /// Starts the conversation that can change the text, going on from the
  /// explanation. The panel disposes of it.
  final EditorChat Function(List<mpa.ChatMessage> opening)? startChat;

  /// Hands the conversation to the Assistant tab; false when the assistant
  /// is busy.
  final Future<bool> Function(EditorChat chat)? continueInAssistant;

  final ParagraphEditor? editor;

  /// Opens with the paragraphs ready to type in, asking nothing.
  final bool startEditing;

  @override
  State<AskPanel> createState() => _AskPanelState();
}

class _AskPanelState extends State<AskPanel> {
  final _turns = <ExplainTurn>[];
  final _question = TextEditingController();
  final _scroll = ScrollController();
  StreamSubscription<String>? _subscription;
  CancelToken? _cancel;
  GenerationPhase _phase = GenerationPhase.waiting;
  Object? _error;
  bool _showSource = false;

  EditorChat? _chat;
  final _openToolGroups = <String>{};

  late bool _editing = widget.startEditing;

  /// Typed text that isn't saved.
  bool _draft = false;

  /// The model is writing or running tools; not while changes wait.
  bool get _busy => _subscription != null || (_chat?.busy ?? false);

  @override
  void initState() {
    super.initState();
    if (!_editing) _ask(null);
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _subscription?.cancel();
    _chat
      ?..removeListener(_chatChanged)
      ..cancel()
      ..dispose();
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _chatChanged() {
    if (mounted) setState(() {});
  }

  void _ask(String? question) {
    _turns.add(ExplainTurn(question));
    _run();
  }

  void _run() {
    final turn = _turns.last;
    turn.answer = '';
    _error = null;
    _phase = GenerationPhase.waiting;
    final cancel = _cancel = CancelToken();
    _subscription = widget.explainer!
        .answer(
          _turns,
          cancelToken: cancel,
          onProgress: (phase, _, _) {
            if (phase != _phase && mounted) setState(() => _phase = phase);
          },
        )
        .listen(
          (chunk) {
            if (!mounted) return;
            setState(() => turn.answer += chunk);
            // The answer to a question grows below it; the view stays put.
            if (turn.question == null) _followEnd();
          },
          onError: (Object e) {
            if (!mounted) return;
            setState(() {
              _subscription = null;
              final cancelled =
                  e is DioException && e.type == DioExceptionType.cancel;
              if (!cancelled) _error = e;
              if (cancelled && turn.answer.isEmpty) turn.answer = '(Stopped.)';
            });
          },
          onDone: () {
            if (!mounted) return;
            setState(() {
              _subscription = null;
              if (turn.answer.trim().isEmpty && _error == null) {
                _error = 'The model sent an empty answer.';
              }
            });
          },
          cancelOnError: true,
        );
    if (mounted) setState(() {});
  }

  void _stop() {
    _cancel?.cancel();
    _chat?.cancel();
  }

  /// The conversation that can change the text, started from the
  /// explanation the first time it is needed.
  EditorChat? _conversation() {
    final start = widget.startChat;
    if (start == null) return null;
    return _chat ??= start(widget.explainer!.opening(_turns))
      ..addListener(_chatChanged);
  }

  void _send() {
    final text = _question.text.trim();
    if (text.isEmpty || _busy) return;
    _question.clear();
    _say(text);
  }

  void _say(String text) {
    FocusScope.of(context).unfocus();
    final chat = _conversation();
    if (chat == null) {
      setState(() => _ask(text));
    } else {
      // A failed explanation is behind us now.
      _error = null;
      chat.send(text);
    }
    _showQuestion();
  }

  /// Moves the question just sent to the top, its answer coming in below.
  /// The last turn is at least as tall as the view, so the end of the list
  /// is where the question is at the top.
  void _showQuestion() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _followEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      // Only follow when already at (or near) the end.
      if (position.maxScrollExtent - position.pixels < 120) {
        _scroll.jumpTo(position.maxScrollExtent);
      }
    });
  }

  Future<void> _takeAlong() async {
    final chat = _conversation();
    if (chat == null) return;
    final snacks = Snacks.of(context);
    var taken = false;
    try {
      taken = await widget.continueInAssistant!(chat);
    } catch (e) {
      snacks.error('Could not continue in the Assistant: $e');
      return;
    }
    if (!taken) {
      snacks.warning('The assistant is still working on something else.');
      return;
    }
    if (mounted) Navigator.pop(context, const AskTakenAlong());
  }

  /// From the paragraphs back to the explanation, asking for it now if the
  /// panel opened on Edit.
  void _explain() {
    FocusScope.of(context).unfocus();
    setState(() => _editing = false);
    if (_turns.isEmpty) _ask(null);
  }

  /// Closing with typed text that isn't saved asks first.
  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  String get _status => switch (_phase) {
    GenerationPhase.thinking => 'Thinking…',
    _ => 'Asking the model…',
  };

  /// The words of the original the explanation says were selected, once it
  /// is there.
  String? get _namedWords => widget.passage.inSource || _turns.isEmpty
      ? null
      : _subscription != null && _turns.length == 1
      ? null
      : sourceWordsNamed(_turns.first.answer, widget.passage.target);

  String get _source =>
      widget.passage.target.map((p) => p.source.trim()).join('\n');

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final editor = widget.editor;
    return PopScope<AskResult>(
      canPop: !_draft,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      // Pulling the panel down closes it without asking, so while there is
      // unsaved text it stays where it is.
      child: GestureDetector(
        onVerticalDragUpdate: _draft ? (_) {} : null,
        child: Padding(
          padding: EdgeInsets.only(bottom: insets),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Handle(),
                _header(context),
                // Kept while the explanation shows, with what was typed.
                if (editor != null)
                  Flexible(
                    flex: _editing ? 1 : 0,
                    child: Offstage(
                      offstage: !_editing,
                      child: ParagraphFields(
                        editor: editor,
                        shown: _editing,
                        selection: widget.passage.selection,
                        onDraft: (draft) {
                          if (draft != _draft) setState(() => _draft = draft);
                        },
                        onSaved: (edit) => Navigator.pop(
                          context,
                          edit == null ? null : AskSaved(edit),
                        ),
                        backLabel: widget.explainer == null
                            ? null
                            : _turns.isEmpty
                            ? 'Explain'
                            : 'Back',
                        onBack: _explain,
                      ),
                    ),
                  ),
                if (!_editing) ...[
                  Flexible(child: _conversationView(context)),
                  const Divider(height: 1),
                  if ((_chat?.pendingProposals.length ?? 0) > 1)
                    ApproveAllRow(chat: _chat!),
                  _suggestions(),
                  _composer(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What an explanation often leads to, a tap away under it: having the
  /// passage fixed, and looking the original words up.
  Widget _suggestions() {
    final explained =
        _turns.length == 1 &&
        _chat == null &&
        !_busy &&
        _error == null &&
        _turns.single.answer.isNotEmpty;
    final words = _namedWords;
    // A selection without a translation has nothing to fix.
    final canFix = widget.startChat != null && !widget.passage.inSource;
    if (!explained || (!canFix && words == null)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          if (canFix)
            ActionChip(
              key: const ValueKey('ask-fix'),
              visualDensity: VisualDensity.compact,
              label: const Text('Fix this'),
              onPressed: () => _say('Fix this'),
            ),
          if (words != null)
            ActionChip(
              key: const ValueKey('ask-search-source'),
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.search, size: 18),
              label: Text(words, maxLines: 1, overflow: TextOverflow.ellipsis),
              tooltip: 'Search the web for “$words”',
              onPressed: () => searchTheWeb(context, words),
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final passage = widget.passage;
    final words = _namedWords;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '“${passage.selection}”',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          if (widget.editor != null && !_editing)
            IconButton(
              key: const ValueKey('ask-edit'),
              tooltip: 'Edit the paragraph',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => setState(() => _editing = true),
            ),
          PopupMenuButton<VoidCallback>(
            key: const ValueKey('ask-more'),
            tooltip: 'More',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => searchTheWeb(context, passage.selection),
                child: const Text('Search the web'),
              ),
              if (words != null)
                PopupMenuItem(
                  value: () => searchTheWeb(context, words),
                  child: Text('Search the web for “$words”'),
                ),
              if (widget.continueInAssistant != null && _turns.isNotEmpty)
                PopupMenuItem(
                  enabled: !_busy,
                  value: _takeAlong,
                  child: const Text('Continue in Assistant'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// The original, the explanation and the conversation after it.
  Widget _conversationView(BuildContext context) {
    final theme = Theme.of(context);
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: child,
    );

    final before = <Widget>[
      inset(
        SearchableSource(
          child: InkWell(
            key: const ValueKey('ask-source'),
            onTap: () => setState(() => _showSource = !_showSource),
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                _source,
                maxLines: _showSource ? null : 2,
                overflow: _showSource ? null : TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
      inset(const Divider(height: 24)),
    ];
    // The last question with its answer, once there is one.
    final asked = <Widget>[];
    final chat = _chat;
    for (var i = 0; i < _turns.length; i++) {
      final turn = _turns[i];
      final last = i == _turns.length - 1;
      final children = last && turn.question != null ? asked : before;
      if (turn.question != null) {
        children.add(
          inset(
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                margin: const EdgeInsets.only(left: 48, top: 8, bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(turn.question!, style: ChatText.of(context)),
              ),
            ),
          ),
        );
      }
      if (turn.answer.isNotEmpty) {
        children.add(
          inset(AnswerText(text: turn.answer, bookId: widget.bookId)),
        );
      }
      if (last && _subscription != null && turn.answer.isEmpty) {
        children.add(inset(_Working(_status)));
      }
      if (last && _error != null) {
        children.add(inset(_failed(theme)));
      }
    }
    if (chat != null) {
      final entries = foldToolRuns(chat.entries, busy: chat.busy);
      final lastSent = entries.lastIndexWhere((e) => e is UserEntry);
      for (final (i, entry) in entries.indexed) {
        (i < lastSent ? before : asked).add(
          Padding(
            key: ValueKey(entry.id),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: EditorEntryView(
              entry: entry,
              chat: chat,
              openGroups: _openToolGroups,
              onToggleGroup: (id) => setState(() {
                if (!_openToolGroups.remove(id)) _openToolGroups.add(id);
              }),
            ),
          ),
        );
      }
      final activity = chat.activity;
      if (chat.busy && activity != null && entries.last is! AssistantEntry) {
        asked.add(inset(_Working(activity)));
      }
    }

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...before,
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: asked.isEmpty ? 0 : constraints.maxHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: asked,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _failed(ThemeData theme) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            'Could not get an answer: $_error',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
        TextButton(
          key: const ValueKey('ask-retry'),
          onPressed: _run,
          child: const Text('Retry'),
        ),
      ],
    ),
  );

  Widget _composer() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
            child: TextField(
              key: const ValueKey('ask-question'),
              controller: _question,
              minLines: 1,
              maxLines: 4,
              textAlignVertical: TextAlignVertical.top,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: widget.startChat == null
                    ? 'Ask a follow-up'
                    : 'Ask more, or ask for a change',
                isDense: true,
                contentPadding: ChatComposerStyle.densePadding,
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        _busy
            ? IconButton(
                key: const ValueKey('ask-stop'),
                tooltip: 'Stop',
                onPressed: _stop,
                icon: const Icon(Icons.stop_circle_outlined),
              )
            : IconButton(
                key: const ValueKey('ask-send'),
                tooltip: 'Send',
                onPressed: _send,
                icon: const Icon(Icons.send),
              ),
      ],
    ),
  );
}

/// What the model is doing, while nothing of its answer shows.
class _Working extends StatelessWidget {
  const _Working(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    ),
  );
}

/// The bar to pull the panel down by. The panel draws it itself, as the
/// sheet's own would close it over unsaved text.
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 32,
      height: 4,
      margin: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}
