import 'dart:async';
import 'dart:math' as math;

import 'package:conversation_ui/conversation_ui.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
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
import '../../../ai/presentation/keep_end_scroll_controller.dart';
import '../../../dictation/dictation_beta.dart';
import '../../../dictation/dictation_providers.dart';
import '../../../dictation/presentation/dictate_button.dart';
import '../../../dictation/presentation/voice_waveform.dart';
import '../../../listening/domain/book_listening.dart';
import '../../../listening/domain/spoken_answer.dart';
import '../../../listening/presentation/edits_aloud.dart';
import '../../../listening/presentation/read_answer_button.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../../reader/domain/original_text.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../domain/editor_chat.dart';
import '../../domain/passage_explainer.dart';
import '../../domain/review_repository.dart';
import '../../domain/selected_place.dart';
import '../../domain/spoken_change.dart';
import '../review_providers.dart';
import '../../../../core/presentation/app_snack_bar.dart';
import 'editor_entry_view.dart';
import 'paragraph_fields.dart';
import 'paragraph_peek.dart';
import 'searchable_source.dart';

/// Makes the Ask panel for [selection], which lies in paragraphs [first] to
/// [last] of the chapter at [chapterIndex]. It explains the words at once,
/// or answers [question] when the reader asked one; writing back goes on
/// with a model that can also change the translation. Null, after telling
/// the reader why, when it can't be made.
///
/// With [startEditing] it opens with the paragraphs ready to type in,
/// without asking the model anything. [onBack] leaves those for what was
/// there before the panel. With [heardOn] the question was asked aloud about
/// the page of those paragraphs, and [selection] is where the voice was.
/// With [readsAnswer] the book's voice reads the answer to [question].
/// [onFlag] flags them instead, and [onClosed] is told when the panel is done.
/// [openAssistant] brings the Assistant tab into view, for a conversation
/// taken along to it.
Future<AskPanel?> loadAskPanel(
  BuildContext context,
  WidgetRef ref, {
  required String bookId,
  required int chapterIndex,
  required int first,
  int? last,
  required String selection,
  SelectedPlace? place,
  required VoidCallback openAssistant,
  required VoidCallback onBack,
  required VoidCallback onClosed,
  Key? key,
  String? question,
  bool readsAnswer = false,
  bool inSource = false,
  bool original = false,
  bool startEditing = false,
  VoidCallback? onFlag,
  bool flagged = false,
  ({int first, int last})? heardOn,
}) async {
  final snacks = Snacks.of(context);
  final ai = ref.read(aiServiceProvider);
  if (ai == null && !startEditing) {
    snacks.warning('Choose a model in Settings first.');
    return null;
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
      place: place,
      glossary: glossary,
      inSource: inSource,
      heardOn: heardOn,
    );
  } catch (_) {
    passage = null;
  }
  if (!context.mounted) return null;
  final about = passage;
  if (about == null) {
    snacks.error('Could not find that paragraph.');
    return null;
  }

  final workspace = container.read(editorWorkspaceProvider(bookId));
  // A book read as is has no translation to change.
  final canChange = ai != null && workspace != null && !original;
  // Holds the assistant's chat between opening the conversation in it and
  // the Assistant tab showing it.
  ProviderSubscription<EditorChat?>? assistant;

  void close(AskResult? result) {
    onClosed();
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

  return AskPanel(
    key: key,
    bookId: bookId,
    passage: about,
    explainer: ai == null ? null : PassageExplainer(ai: ai, context: about),
    question: question,
    readsAnswer: readsAnswer,
    onBack: onBack,
    onClose: close,
    startChat: !canChange
        ? null
        : (opening) => EditorChat.aside(
            workspace: workspace,
            backend: ai.toolBackend!,
            model: ai.model,
            database: database,
            systemPrompt: (pair) =>
                PassageExplainer.followUpPromptFor(pair, spoken: about.spoken),
            toolNames: PassageExplainer.followUpTools,
            // Nothing from after the passage: it would give away what
            // comes later.
            summariesBefore: (chapterIndex: chapterIndex, number: first),
            opening: opening,
            passage: opening.isNotEmpty
                ? null
                : (
                    aliases: [for (final p in about.target) p.alias],
                    text: about.prompt(),
                  ),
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
    editor: original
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
    onFlag: onFlag,
    flagged: flagged,
  );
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
    this.question,
    this.readsAnswer = false,
    this.startEditing = false,
    this.onFlag,
    this.flagged = false,
    required this.onBack,
    required this.onClose,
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

  /// What the reader asked, answered in place of an explanation.
  final String? question;

  /// [question] was asked aloud, so the voice reads its answer without being
  /// told to, if the book is being listened to.
  final bool readsAnswer;

  /// Opens with the paragraphs ready to type in, asking nothing.
  final bool startEditing;

  /// Flags the paragraphs, from under their fields; [flagged] when they are
  /// already.
  final VoidCallback? onFlag;
  final bool flagged;

  /// Leaves the paragraphs when the panel opened on them.
  final VoidCallback onBack;

  /// The panel is done.
  final ValueChanged<AskResult?> onClose;

  @override
  State<AskPanel> createState() => AskPanelState();
}

class AskPanelState extends State<AskPanel> {
  final _turns = <ExplainTurn>[];
  final _question = SpokenTextController();
  final _focus = FocusNode();
  final _scroll = KeepEndScrollController();

  /// The last question with its answer.
  final _askedKey = GlobalKey();
  StreamSubscription<String>? _subscription;
  CancelToken? _cancel;
  GenerationPhase _phase = GenerationPhase.waiting;
  Object? _error;
  bool _showSource = false;

  EditorChat? _chat;
  final _openToolGroups = <String>{};

  /// The answer to come is to a question asked aloud, and is read once it is
  /// all there.
  late bool _readsAnswer = widget.readsAnswer;

  /// The voice said that the answer to it didn't come.
  bool _toldFailure = false;

  late bool _editing = widget.startEditing;

  /// Typed text that isn't saved.
  bool _draft = false;
  bool get hasDraft => _draft;

  /// The model is writing or running tools; not while changes wait.
  bool get _busy => _subscription != null || (_chat?.busy ?? false);

  @override
  void initState() {
    super.initState();
    if (_editing) return;
    final question = widget.question;
    final chat = question == null ? null : _conversation();
    if (chat == null) {
      _ask(question);
    } else {
      chat.send(question!);
    }
  }

  @override
  void dispose() {
    if (_applying case final applying? when !applying.isCompleted) {
      applying.complete();
    }
    _cancel?.cancel();
    _subscription?.cancel();
    _chat
      ?..removeListener(_chatChanged)
      ..cancel()
      ..dispose();
    _question.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _chatChanged() {
    if (!mounted) return;
    setState(() {});
    // Decided on the screen, or passed over with a message.
    if (_askedAbout case final asked?
        when asked.approved != null || _chat!.busy) {
      _edits?.giveUp();
    }
    _readAnswer();
  }

  /// Has the voice read the answer to a question asked aloud, once the model
  /// is done with it. Not when the reader has gone on meanwhile: to speaking
  /// again, or to listening to something else.
  void _readAnswer() {
    if (!_readsAnswer || _busy || _decides) return;
    final answer = _answerThere;
    final changes = _chat?.pendingProposals ?? const <EditProposal>[];
    if (answer == null && changes.isEmpty) return _tellFailure();
    _readsAnswer = false;
    // After an approved change only another one is worth hearing of.
    final onlyChanges = _onlyChanges;
    _onlyChanges = false;
    if (onlyChanges && changes.isEmpty) return;
    final voice = AnswerVoice.find(context);
    if (voice == null || !_canRead(voice)) return;
    final text = answer == null || answer.id == _readLast
        ? ''
        : _spoken(answer.text);
    _readLast = answer?.id;
    if (changes.isNotEmpty) {
      unawaited(_readChanges(voice, text, changes));
    } else if (text.isNotEmpty) {
      unawaited(voice.readAside(answer!.id, text));
    }
  }

  /// The answer the voice read last by itself.
  Object? _readLast;
  bool _onlyChanges = false;

  /// Whether the voice is asking about changes, and about which one.
  bool _decides = false;
  EditProposal? _askedAbout;

  EditsAloud? get _edits => AnswerVoice.editsOf(context);

  /// Has the voice read [text] and then the [changes] that came with it, one
  /// after the other, each to be approved or rejected by ear. When they are
  /// too much for that it only says that they are there.
  Future<void> _readChanges(
    BookListening voice,
    String text,
    List<EditProposal> changes,
  ) async {
    final chat = _chat!;
    final edits = _edits;
    final passage = widget.passage;
    final read = edits == null
        ? null
        : SpokenChange.read(
            [for (final change in changes) change.preview],
            near: {
              for (final paragraph in [
                ...passage.before,
                ...passage.target,
                ...passage.after,
              ])
                paragraph.alias,
            },
          );
    if (edits == null || read == null) {
      final waiting = changes.length == 1
          ? 'There is a change to look at on the screen.'
          : 'There are ${changes.length} changes to look at on the screen.';
      await voice.readAside(changes.first, _lines([text, waiting]));
      return;
    }
    _decides = true;
    var said = text;
    var rejected = false;
    try {
      for (final (i, change) in changes.indexed) {
        _askedAbout = change;
        final answer = await edits.ask(
          _lines([said, read[i], 'Approve it, or reject it?']),
        );
        _askedAbout = null;
        if (!mounted || answer == null || change.approved != null) return;
        if (answer.approves) {
          unawaited(chat.approve(change.call.id));
          await _applied(chat, change);
          if (!mounted) return;
          said = change.result?.isError ?? true
              ? 'The change could not be made.'
              : 'Changed.';
        } else {
          rejected = true;
          unawaited(chat.reject(change.call.id, reason: answer.reason));
          said = answer.reason == null
              ? 'It stays as it was.'
              : 'Just a moment.';
        }
      }
      // The AI goes on once all are decided.
      _readsAnswer = true;
      _onlyChanges = !rejected;
      if (rejected) edits.onAwaitsAnswer();
      edits.tell(said);
    } finally {
      _askedAbout = null;
      _decides = false;
      if (mounted) _readAnswer();
    }
  }

  static String _lines(List<String> lines) =>
      lines.where((line) => line.isNotEmpty).join('\n');

  /// Done once the approved [change] is in the text, or failed to be.
  Future<void> _applied(EditorChat chat, EditProposal change) async {
    bool isOver() => change.result != null || (!chat.busy && _isIdle(chat));
    if (isOver()) return;
    final done = Completer<void>();
    void look() {
      if (!done.isCompleted && isOver()) done.complete();
    }

    chat.addListener(look);
    _applying = done;
    try {
      await done.future;
    } finally {
      _applying = null;
      if (mounted) chat.removeListener(look);
    }
  }

  static bool _isIdle(EditorChat chat) => !chat.awaitingApproval;

  /// Waited for until the panel goes.
  Completer<void>? _applying;

  /// The last answer that is all there, for the button that has it read:
  /// while the next one is being written, the one before it.
  ({Object id, String text})? get _newestAnswer {
    final chat = _chat;
    final entries = chat?.entries ?? const <EditorEntry>[];
    // What it says before it uses a tool isn't the answer.
    final done = chat != null && chat.busy
        ? entries.sublist(
            0,
            entries.lastIndexWhere((entry) => entry is UserEntry) + 1,
          )
        : entries;
    for (final entry in done.reversed) {
      if (entry is AssistantEntry && entry.text.trim().isNotEmpty) {
        return (id: entry.id, text: entry.text);
      }
    }
    for (final turn in _turns.reversed) {
      final writes = _subscription != null && identical(turn, _turns.last);
      if (!writes && turn.answer.trim().isNotEmpty) {
        return (id: turn, text: turn.answer);
      }
    }
    return null;
  }

  bool _canRead(BookListening voice) =>
      voice.isOn && (!voice.isGoing || voice.givesWay) && !_speaks;

  /// With the app out of view nobody sees that something went wrong, so the
  /// voice says it. Trying again still has the answer read.
  void _tellFailure() {
    final failed = _error != null || _chat?.entries.lastOrNull is ErrorEntry;
    final unseen = switch (WidgetsBinding.instance.lifecycleState) {
      AppLifecycleState.hidden || AppLifecycleState.paused => true,
      _ => false,
    };
    if (!failed || !unseen || _toldFailure) return;
    _toldFailure = true;
    final voice = AnswerVoice.find(context);
    if (voice == null || !_canRead(voice)) return;
    unawaited(voice.readAside(this, 'Your question could not be answered.'));
  }

  /// The answer to the last question. Null without one, which a retry may
  /// still bring.
  ({Object id, String text})? get _answerThere {
    final chat = _chat;
    if (chat == null) {
      final turn = _turns.lastOrNull;
      if (turn == null || _error != null || turn.answer.isEmpty) return null;
      return (id: turn, text: turn.answer);
    }
    // Between two rounds of tools it isn't done.
    if (chat.awaitingApproval && chat.pendingProposals.isEmpty) return null;
    for (final entry in chat.entries.reversed) {
      if (entry is ErrorEntry || entry is UserEntry) return null;
      if (entry is AssistantEntry && entry.text.trim().isNotEmpty) {
        return (id: entry.id, text: entry.text);
      }
    }
    return null;
  }

  /// Whether the microphone is on, which would hear the voice.
  bool get _speaks =>
      dictationInBuild &&
      !ProviderScope.containerOf(
        context,
        listen: false,
      ).read(dictationProvider).isIdle;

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
            _readAnswer();
          },
          onDone: () {
            if (!mounted) return;
            setState(() {
              _subscription = null;
              if (turn.answer.trim().isEmpty && _error == null) {
                _error = 'The model sent an empty answer.';
              }
            });
            _readAnswer();
          },
          cancelOnError: true,
        );
    if (mounted) setState(() {});
  }

  void _stop() {
    _readsAnswer = false;
    _cancel?.cancel();
    _chat?.cancel();
  }

  /// The conversation that can change the text, started from the
  /// explanation the first time it is needed, or from nothing when the
  /// reader asked a question of their own first.
  EditorChat? _conversation() {
    final start = widget.startChat;
    if (start == null) return null;
    return _chat ??= start(widget.explainer!.opening(_turns))
      ..addListener(_chatChanged);
  }

  /// What is written in the field.
  String get question => _question.text;

  /// Sends what is written in the field, as its button does. False when there
  /// is nothing to send, or the model is still at work.
  bool sendQuestion() {
    final text = question.trim();
    if (_busy || _editing || text.isEmpty) return false;
    _send(text);
    return true;
  }

  void _send(String text) {
    if (_busy) return;
    final spoken = _question.hasSpoken;
    _question.clear();
    _say(text, spoken: spoken);
  }

  /// Asks [question], which was spoken, after what was said so far. False
  /// when there is nothing yet, or the model is still at work.
  bool followUp(String question) {
    if (_busy || _editing || !_talked) return false;
    _say(question, spoken: true);
    return true;
  }

  void _say(String text, {bool spoken = false}) {
    _onlyChanges = false;
    _readsAnswer = spoken;
    _toldFailure = false;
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
  /// The last turn is at least as tall as the view, so there is room to.
  void _showQuestion() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final asked = _askedKey.currentContext?.findRenderObject();
      if (!mounted || !_scroll.hasClients || asked == null) return;
      // Not the end of the list: some of the answer may be there already.
      final top = RenderAbstractViewport.of(
        asked,
      ).getOffsetToReveal(asked, 0).offset;
      _scroll.animateTo(
        math.min(top, _scroll.position.maxScrollExtent),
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
    if (mounted) widget.onClose(const AskTakenAlong());
  }

  /// Whether there is a conversation to go back to from the paragraphs.
  bool get _talked => _turns.isNotEmpty || _chat != null;

  /// From the paragraphs back to the conversation, keeping what was typed,
  /// or to where the panel was opened from.
  void _leaveFields() {
    if (!_talked) {
      unawaited(leave());
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _editing = false);
  }

  /// Closes the panel, or when it opened on the paragraphs goes back to
  /// where that was. With typed text that isn't saved it asks first.
  Future<void> leave() async {
    if (_draft && !await _confirmDiscard()) return;
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    if (_talked) {
      widget.onClose(null);
    } else {
      widget.onBack();
    }
  }

  Future<bool> _confirmDiscard() async {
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
    return discard ?? false;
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
    final editor = widget.editor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                place: widget.passage.place,
                onDraft: (draft) {
                  if (draft != _draft) setState(() => _draft = draft);
                },
                onSaved: (edit) =>
                    widget.onClose(edit == null ? null : AskSaved(edit)),
                onBack: _leaveFields,
                onFlag: widget.onFlag,
                flagged: widget.flagged,
              ),
            ),
          ),
        if (!_editing) ...[
          Flexible(child: _conversationView(context)),
          if ((_chat?.pendingProposals.length ?? 0) > 1)
            ApproveAllRow(chat: _chat!),
          _suggestions(),
          if (_edits case final edits?) _AnswerHeard(edits: edits),
          _composer(),
        ],
      ],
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
              onPressed: () {
                FocusScope.of(context).unfocus();
                _say('Fix this');
              },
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
          if (!_editing)
            ReadAnswerButton(answer: _newestAnswer, spoken: _spoken),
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
              if (widget.continueInAssistant != null && _talked)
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
      if (last && _error != null) {
        children.add(inset(_failed(theme)));
      }
    }
    // A first question has nothing above it to scroll away, so the panel
    // only grows as far as its answer.
    var earlier = _turns.length + (chat == null ? 0 : 1) > 1;
    if (chat != null) {
      final entries = foldToolRuns(chat.entries, busy: chat.busy);
      final lastSent = entries.lastIndexWhere((e) => e is UserEntry);
      earlier = earlier || lastSent > 0;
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
    }

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        controller: _scroll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...before,
            ConstrainedBox(
              key: _askedKey,
              constraints: BoxConstraints(
                minHeight: asked.isEmpty || !earlier
                    ? 0
                    : constraints.maxHeight,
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

  String _spoken(String answer) => spokenAnswer(
    answer,
    readings: _readings,
    language: widget.passage.languages.source.name,
  );

  /// How words of the passage are read, as far as the book or its glossary
  /// says.
  late final Map<String, String> _readings = {
    for (final entry in widget.passage.glossary)
      if (entry.reading?.trim() case final reading? when reading.isNotEmpty)
        entry.term: reading,
    ...readingsIn([
      for (final paragraph in [
        ...widget.passage.before,
        ...widget.passage.target,
        ...widget.passage.after,
      ])
        paragraph.annotatedSource,
    ]),
  };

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

  /// The Assistant's own message field, which also says what the model is
  /// doing. Paragraphs can't be added to a message here: the passage asked
  /// about is part of the conversation already.
  Widget _composer() => SafeArea(
    top: false,
    child: ConversationComposer(
      controller: _question,
      focusNode: _focus,
      mode: _busy ? ComposerMode.busy : ComposerMode.compose,
      hintText: widget.startChat == null
          ? 'Ask a follow-up…'
          : 'Ask more, or for a change…',
      status: _subscription != null ? _status : _chat?.activity,
      submitInsideField: true,
      decoration: ChatComposerStyle.decoration(context),
      actionBuilder: ChatComposerStyle.actionFor(_question),
      submitOnEnter: true,
      onSubmit: _send,
      onCancel: _stop,
    ),
  );
}

/// Over the field while the voice waits to hear what to do with a change.
class _AnswerHeard extends StatelessWidget {
  const _AnswerHeard({required this.edits});

  final EditsAloud edits;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: edits,
    builder: (context, _) {
      if (!edits.isListening) return const SizedBox.shrink();
      final theme = Theme.of(context);
      final color = theme.colorScheme.onSurfaceVariant;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Row(
          children: [
            VoiceWaveform(
              level: edits.dictation.level,
              color: color,
              width: 45,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Say “approve it” or “reject it”',
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
          ],
        ),
      );
    },
  );
}
