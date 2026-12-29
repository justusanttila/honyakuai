import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import '../../../core/database/app_database.dart';
import '../../../core/language/language_profile.dart';
import '../../../services/app_logger.dart';
import '../../../services/background_work.dart';
import '../../../services/work_notices.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../translation/domain/session/context_pruning.dart';
import '../../translation/domain/session/context_usage.dart';
import 'added_paragraphs.dart';
import 'chat_title.dart';
import 'editor_chat_store.dart';
import 'editor_tasks.dart';
import 'editor_tools.dart';
import 'fitted_backend.dart';
import 'review_position.dart';
import 'review_repository.dart';

/// A change the assistant proposed, waiting for the user or decided.
class EditProposal {
  EditProposal({required this.call, required this.preview});

  final mpa.ToolCall call;
  final EditPreview preview;

  /// null while waiting; true approved; false rejected.
  bool? approved;
  String? rejectReason;

  /// True when the user moved on with a new message instead of deciding.
  /// The change can still be applied ([EditorChat.applySkipped]) or
  /// rejected then.
  bool skipped = false;

  /// True while a skipped change is being applied.
  bool applying = false;

  /// Why applying a skipped change did not work.
  String? applyError;

  /// True when the call could not apply as written (see the preview's
  /// error) and went straight back to the model, unseen by the user.
  bool returned = false;

  /// What applying the approved change gave, once it ran.
  mpa.ToolResult? result;
}

/// One entry of the chat as the panel shows it.
sealed class EditorEntry {
  EditorEntry(this.id);
  final String id;
}

class UserEntry extends EditorEntry {
  UserEntry(
    super.id,
    this.text, {
    this.mode,
    this.added = const [],
    this.words = const {},
  });
  final String text;
  final EditorMode? mode;

  /// Aliases of the paragraphs the user added to the message.
  final List<String> added;

  /// The words selected in those, when only they were meant, by alias.
  final Map<String, String> words;
}

class AssistantEntry extends EditorEntry {
  AssistantEntry(super.id, this.text);
  String text;
}

class ToolEntry extends EditorEntry {
  ToolEntry(super.id, this.label, {this.failed = false, this.done = false});
  String label;
  bool failed;
  bool done;
}

/// Consecutive tool rows of a finished stretch of work, shown folded as
/// "N tool calls used" until opened.
class ToolGroupEntry extends EditorEntry {
  ToolGroupEntry(this.tools) : super('tools-${tools.first.id}');
  final List<ToolEntry> tools;

  int get failedCount => tools.where((t) => t.failed).length;
}

/// The chat as the panel shows it: each run of two or more tool rows is
/// folded into a [ToolGroupEntry] once something else follows it or the
/// turn has ended ([busy] false). The run still in progress stays open so
/// its rows can be watched as they finish.
List<EditorEntry> foldToolRuns(
  List<EditorEntry> entries, {
  required bool busy,
}) {
  final out = <EditorEntry>[];
  var i = 0;
  while (i < entries.length) {
    if (entries[i] is! ToolEntry) {
      out.add(entries[i++]);
      continue;
    }
    final run = <ToolEntry>[];
    while (i < entries.length && entries[i] is ToolEntry) {
      run.add(entries[i++] as ToolEntry);
    }
    final finished = !busy || i < entries.length;
    if (run.length > 1 && finished) {
      out.add(ToolGroupEntry(run));
    } else {
      out.addAll(run);
    }
  }
  return out;
}

class ProposalEntry extends EditorEntry {
  ProposalEntry(super.id, this.proposal);
  final EditProposal proposal;
}

/// The edits one turn applied, with a way to undo them.
class TurnEditsEntry extends EditorEntry {
  TurnEditsEntry(super.id, List<TranslationEdit> edits)
    : edits = List.of(edits);

  /// The edits still in the text. One that Undo took back while an earlier
  /// one could not be leaves the list, so trying again goes on from there.
  final List<TranslationEdit> edits;
  bool undone = false;
  String? undoError;
}

class ErrorEntry extends EditorEntry {
  ErrorEntry(super.id, this.message);
  final String message;
}

/// The editing assistant's conversation for one book: runs the tool loop,
/// pauses on proposals for approval, and keeps per-turn undo.
class EditorChat extends ChangeNotifier {
  EditorChat({
    required this.workspace,
    required this.backend,
    required this.model,
    required this.database,
    int Function()? contextLength,
    this.position,
    this.writeTitle,
  }) : _contextLength = contextLength ?? (() => defaultContextLength),
       aside = false,
       summariesBefore = null,
       _passage = null,
       _systemPrompt = editorSystemPromptFor,
       _toolNames = null,
       _opening = const [];

  /// A conversation of its own beside the Assistant tab's: Ask, once the
  /// reader writes back. It goes on from [opening] (what was asked about a
  /// passage and the explanation of it), works by [systemPrompt] with only
  /// the tools in [toolNames], and isn't stored unless it goes on in the
  /// Assistant tab ([continueFrom]). Without an [opening], the first
  /// message takes the [passage] along: a question asked straight away.
  EditorChat.aside({
    required this.workspace,
    required this.backend,
    required this.model,
    required this.database,
    required String Function(LanguagePair pair) systemPrompt,
    required Set<String> toolNames,
    required List<mpa.ChatMessage> opening,
    ({List<String> aliases, String text})? passage,
    this.summariesBefore,
    int Function()? contextLength,
  }) : _contextLength = contextLength ?? (() => defaultContextLength),
       position = null,
       writeTitle = null,
       aside = true,
       _systemPrompt = systemPrompt,
       _toolNames = toolNames,
       _passage = passage,
       _opening = opening {
    _messages = [
      mpa.ChatMessage(role: 'system', content: systemPrompt(_languages)),
      ...opening,
    ];
  }

  /// Where the summaries the model may read end: the passage asked about.
  final ({int chapterIndex, int number})? summariesBefore;

  /// Whether this conversation is beside the Assistant tab's.
  final bool aside;

  final String Function(LanguagePair pair) _systemPrompt;

  /// The tools the model has; null for all of them.
  final Set<String>? _toolNames;

  /// What was said before this conversation started, which the panel shows
  /// itself.
  final List<mpa.ChatMessage> _opening;

  /// What the first message is about, until it is sent.
  ({List<String> aliases, String text})? _passage;

  static const kind = 'editor';

  /// How many chats a book keeps, the ones used last. They stay on this
  /// device.
  static const keptChats = 20;

  /// The answer length asked for when the context has room for it.
  static const _wantedOutput = 8000;

  /// Tokens left spare for the tool definitions and message framing.
  static const _margin = 2000;

  /// The context length set in Settings, read at each turn.
  final int Function() _contextLength;

  final EditorWorkspace workspace;
  final mpa.AiService backend;
  final String model;
  final AppDatabase database;

  /// Where the user is in the Review tab, read as each message is sent.
  final ReviewPosition? Function()? position;

  /// Has the model name a chat from what was said in it. Until it has, or
  /// without this, the chat goes by its first question.
  final Future<String?> Function(List<EditorEntry> entries)? writeTitle;

  final List<EditorEntry> entries = [];

  /// The steps of the job the assistant is on; null when it keeps none.
  EditorTaskList? tasks;

  /// The book's languages, read again as each message is sent.
  LanguagePair _languages = LanguagePair.japaneseToEnglish;

  List<mpa.ChatMessage> _messages = [
    mpa.ChatMessage(role: 'system', content: editorSystemPrompt),
  ];
  int? _sessionId;
  String? _title;

  /// The chats a title is being written for, and how often that failed.
  final Set<int> _naming = {};
  final Map<int, int> _failedTitles = {};

  /// The open chat among the stored ones; null until it is stored.
  int? get sessionId => _sessionId;

  /// Counts the chats shown here one after the other, so the panel can
  /// tell another one from more of the same.
  int conversation = 0;

  EditorMode mode = EditorMode.edit;
  bool autoApprove = false;
  bool busy = false;
  String? activity;

  CancelToken? _cancel;
  mpa.ToolRunOutcome? _paused;
  mpa.ToolCoordinator? _coordinator;
  final Map<String, EditProposal> _proposals = {};
  final List<TranslationEdit> _turnEdits = [];
  String? _turnId;

  /// What the user did while proposals wait, told to the model with the
  /// next message: nothing may come between a call and its result.
  final List<String> _heldNotes = [];
  AssistantEntry? _streaming;

  /// The approved changes being applied while others still wait, one after
  /// the other.
  Future<void> _applying = Future.value();

  /// Counts for every chat, so entries taken over from another one keep
  /// ids of their own.
  static int _ids = 0;
  bool _disposed = false;

  bool get awaitingApproval => _paused != null;
  List<EditProposal> get pendingProposals =>
      _proposals.values.where((p) => p.approved == null).toList();

  static String _id(String prefix) => '$prefix-${_ids++}';

  final ChatContextMeter _meter = ChatContextMeter();

  /// Tokens the conversation takes, as the model is sent it.
  int get contextTokens => _meter.used(() => ContextPruner.estimate(_messages));

  /// The context length set in Settings.
  int get contextLimit => _contextLength();

  /// How full the conversation is, for the context meter.
  ContextUsage get contextUsage => ContextUsage(
    used: contextTokens,
    limit: contextLimit,
    reported: _meter.reported,
    cacheRead: _meter.cacheRead,
    remembered: _messages.where((m) => m.role == 'user').length,
    dropped: _meter.droppedTurns,
  );

  Future<void>? _loading;

  /// Loads the book's last conversation.
  Future<void> load() => _loading = _load();

  Future<void> _load() async {
    final row = await database.aiSessionsDao.activeSession(
      workspace.bookId,
      kind,
    );
    if (row == null) return;
    _show(row);
    notifyListeners();
  }

  /// Puts the stored conversation [row] on screen.
  void _show(AiSessionRow row) {
    _sessionId = row.id;
    Object? state;
    try {
      state = jsonDecode(row.state);
      if (state is Map) {
        _meter.restore(Map<String, dynamic>.from(state));
        _title = state['title'] as String?;
      }
    } catch (e) {
      // The conversation still loads; only its context meter starts over.
      AppLogger().w('Could not read the editor chat\'s context meter: $e');
    }
    try {
      final raw = jsonDecode(row.messages);
      if (raw is List && raw.isNotEmpty) {
        _messages = [
          for (final m in raw)
            mpa.ChatMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ];
      }
    } catch (e) {
      AppLogger().w('Could not read the editor chat: $e');
    }
    StoredChat? stored;
    try {
      stored = StoredChat.fromJson(state is Map ? state['chat'] : null, _id);
    } catch (e) {
      AppLogger().w('Could not read the editor chat\'s cards: $e');
    }
    if (stored == null) {
      // Stored by a version that kept only the messages.
      entries
        ..clear()
        ..addAll(_entriesFrom(_messages));
    } else {
      _takeUp(stored);
    }
  }

  /// Puts the chat back as it was left, with its cards: the ones that
  /// waited can still be approved or rejected, and the model then goes on.
  void _takeUp(StoredChat stored) {
    entries
      ..clear()
      ..addAll(stored.entries);
    tasks = stored.tasks;
    final cards = [
      for (final e in entries)
        if (e is ProposalEntry) e.proposal,
    ];
    _proposals
      ..clear()
      ..addAll({for (final p in cards) p.call.id: p});
    workspace.shownBefore.addAll(stored.shownBefore);
    _heldNotes
      ..clear()
      ..addAll(stored.notes);

    // The results of cards already applied follow the reply in the stored
    // messages; while others wait they are given again with theirs.
    final open = List.of(_messages);
    while (open.isNotEmpty && open.last.toolCallId != null) {
      open.removeLast();
    }
    final asked = {...?open.lastOrNull?.toolCalls.map((c) => c.id)};
    final waits =
        stored.waiting.isNotEmpty &&
        stored.waiting.every((w) => asked.contains(w.call.id));
    if (waits) {
      _messages = open;
      _paused = mpa.ToolRunOutcome(
        messages: open,
        pendingCalls: stored.waiting,
        rounds: stored.rounds,
        callsUsed: stored.callsUsed,
      );
      _turnId = _id('turn');
      _turnEdits.addAll(stored.turnEdits);
      // Discuss has no tools to apply them with.
      mode = EditorMode.edit;
    } else if (stored.turnEdits.isNotEmpty) {
      entries.add(TurnEditsEntry(_id('edits'), stored.turnEdits));
    }
    for (final p in cards) {
      // Approved, but the app closed before it was applied.
      final unapplied = p.approved == true && p.result == null;
      if (!unapplied && p.approved != null) continue;
      if (waits && asked.contains(p.call.id)) {
        p.approved = null;
      } else {
        p
          ..approved = false
          ..skipped = true;
      }
    }
  }

  /// Leaves the open chat, which stays among the recent ones, for an empty
  /// one.
  Future<void> startNew() async {
    if (!await _settled()) return;
    _reset();
    notifyListeners();
    await database.aiSessionsDao.closeSessions(workspace.bookId, kind);
  }

  /// Leaves the open chat for the stored one [id], as it was left: the
  /// cards that waited there can still be decided on.
  Future<void> open(int id) async {
    if (id == _sessionId) return;
    final row = await database.aiSessionsDao.session(id);
    if (row == null || !await _settled()) return;
    _reset();
    _show(row);
    notifyListeners();
    await database.aiSessionsDao.activate(workspace.bookId, kind, id);
  }

  /// Deletes the stored chat [id]; deleting the open one leaves an empty
  /// one.
  Future<void> delete(int id) async {
    if (id == _sessionId) {
      if (!await _settled()) return;
      if (id == _sessionId) {
        _reset();
        notifyListeners();
      }
    }
    await database.aiSessionsDao.deleteSession(id);
  }

  /// Waits for the changes being applied or undone, whose outcome belongs
  /// to the open chat. False while the assistant is working: then the chat
  /// has to stay.
  Future<bool> _settled() async {
    await _loading;
    Future<void> last;
    do {
      last = _applying;
      await last;
    } while (!identical(last, _applying));
    return !busy && !_disposed;
  }

  void _reset() {
    conversation++;
    _messages = [
      mpa.ChatMessage(role: 'system', content: _systemPrompt(_languages)),
    ];
    _meter.reset();
    entries.clear();
    tasks = null;
    _proposals.clear();
    _heldNotes.clear();
    _turnEdits.clear();
    _paused = null;
    _sessionId = null;
    _title = null;
  }

  /// Reads the book's languages and puts the matching rules in the system
  /// message. They only change when the book's language or the
  /// translation language did.
  Future<void> _useBookLanguages() async {
    try {
      _languages = await workspace.repository.languages(workspace.bookId);
    } catch (e) {
      AppLogger().w('Could not read the book\'s languages: $e');
      return;
    }
    final prompt = _systemPrompt(_languages);
    if (_messages.isNotEmpty && _messages.first.role == 'system') {
      if (_messages.first.content != prompt) {
        _messages[0] = mpa.ChatMessage(role: 'system', content: prompt);
      }
    } else {
      _messages.insert(0, mpa.ChatMessage(role: 'system', content: prompt));
    }
  }

  void setMode(EditorMode value) {
    mode = value;
    notifyListeners();
  }

  void setAutoApprove(bool value) {
    autoApprove = value;
    _coordinator?.setAutoApproveRequiredTools(value);
    notifyListeners();
  }

  void cancel() => _cancel?.cancel();

  /// Takes the task list away, when the user is done with the job before
  /// the assistant is.
  Future<void> dropTasks() async {
    if (tasks == null || busy) return;
    final open = !tasks!.isDone;
    tasks = null;
    if (open) _tellModel(_droppedTasks);
    notifyListeners();
    await _store();
  }

  static const _droppedTasks = '[The user removed your task list.]';

  /// Sends [text], with the Japanese and English of the [added]
  /// paragraphs put before it.
  Future<void> send(
    String text, {
    List<AddedParagraph> added = const [],
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || busy) return;
    // The message shows at once, so the panel can scroll to it, and it
    // follows anything already on screen.
    final passage = _passage;
    _passage = null;
    entries.add(
      UserEntry(
        _id('user'),
        trimmed,
        mode: mode,
        added: [...?passage?.aliases, for (final p in added) p.alias],
        words: {
          for (final p in added)
            if (p.words.isNotEmpty) p.alias: p.words,
        },
      ),
    );
    // Working from here on: while the message is put together, a second
    // one or another chat opened would get between it and its answer.
    busy = true;
    _holdWork();
    notifyListeners();
    var addedBlock = '';
    try {
      if (added.isNotEmpty) {
        addedBlock = await AddedParagraphsBlock.build(
          workspace.repository,
          workspace.bookId,
          added,
        );
      }
      if (_paused != null) {
        try {
          await _closePending();
        } catch (e) {
          AppLogger().w('Could not close the waiting proposals: $e');
        }
      }
      await _useBookLanguages();
    } catch (_) {
      busy = false;
      BackgroundWork.instance.release(_workKey);
      notifyListeners();
      rethrow;
    }
    // Goes in the user turn, not the system message, so the cached prefix
    // stays the same whatever the user has open.
    final where = position?.call();
    if (tasks?.isDone ?? false) tasks = null;
    final prefix =
        '${tasks?.describe() ?? ''}'
        '${where == null ? '' : '${where.describe()}\n'}'
        '${passage == null ? '' : AddedParagraphsBlock.wrap(passage.aliases, passage.text)}'
        '$addedBlock'
        '${mode == EditorMode.discuss ? '[Discuss mode: do not edit.]\n' : ''}';
    _answerOpenCalls();
    final held = List.of(_heldNotes);
    _heldNotes.clear();
    held.forEach(_tellModel);
    _makeRoom('$prefix$trimmed');
    _messages.add(mpa.ChatMessage(role: 'user', content: '$prefix$trimmed'));
    _turnId = _id('turn');
    _turnEdits.clear();
    await _drive(
      () => _coordinatorFor().run(
        mpa.MessagesContext(_messages),
        model: model,
        cancelToken: _cancel,
        onEvent: _onEvent,
      ),
    );
  }

  /// The user wrote a new message instead of deciding on the waiting
  /// proposals: those are answered as not applied, without asking the model
  /// again, so the new message comes right after them and gets one answer.
  /// The ones already decided keep their answer.
  Future<void> _closePending() async {
    await _applying;
    final paused = _paused;
    if (paused == null) return;
    _paused = null;
    final results = <String, mpa.ToolResult>{};
    for (final call in paused.pendingApprovals) {
      final p = _proposals[call.id];
      if (p != null && p.approved == null) {
        p
          ..approved = false
          ..skipped = true;
      }
      results[call.id] = _answerTo(call, p);
    }
    // Nothing is left to run, so an earlier Stop must not get in the way.
    final outcome = await _coordinatorFor().resume(
      paused,
      model: model,
      approvedCallIds: const {},
      rejectedCallResults: results,
      continueRun: false,
    );
    _messages = List.of(outcome.messages);
    _endTurn();
  }

  /// What the model is told about a proposal that needs no more running.
  mpa.ToolResult _answerTo(mpa.ToolCall call, EditProposal? p) {
    if (p?.result case final result?) return result;
    final reason = p?.rejectReason;
    return mpa.ToolResult(
      toolCallId: call.id,
      isError: true,
      content: p != null && p.returned
          ? 'Not applied: ${p.preview.error}'
          : p != null && p.skipped
          ? 'Not applied yet: the user did not approve or reject this '
                'change and wrote a new message instead. They can still '
                'apply it themselves, so propose it again only if it should '
                'change.'
          : reason == null
          ? '${ContextPruner.rejected}. Do not repeat it; ask what '
                'they want or propose something different.'
          : '${ContextPruner.rejected} and said why: '
                '"$reason". Take that into account; do not '
                'repeat the change.',
    );
  }

  /// Gives every tool call that has no result yet one, so the provider
  /// accepts the next user message. Happens when proposals were waiting
  /// as the app closed, or a mutation timed out.
  void _answerOpenCalls([
    String answer =
        'Not applied: the user wrote a new message instead of '
        'deciding on this change.',
  ]) {
    final answered = {
      for (final m in _messages)
        if (m.toolCallId != null) m.toolCallId!,
    };
    // Only the trailing assistant turn can be open; results must follow it.
    var i = _messages.length - 1;
    while (i >= 0 && _messages[i].toolCallId != null) {
      i--;
    }
    final calls = i >= 0 && _messages[i].role == 'assistant'
        ? _messages[i].toolCalls
        : const <mpa.ToolCall>[];
    for (final call in calls) {
      if (answered.contains(call.id)) continue;
      // One the user did decide on keeps its answer, a reason included.
      final p = _proposals[call.id];
      final rejected = p != null && p.approved == false && !p.skipped;
      final decided = rejected || p?.result != null ? _answerTo(call, p) : null;
      _messages.add(
        mpa.ChatMessage.toolResult(
          toolCallId: call.id,
          content: decided?.content ?? answer,
          isError: decided?.isError ?? true,
        ),
      );
    }
  }

  Future<void> approve(String callId) => _decide(callId, approve: true);

  /// Also for a change passed over with a new message, which stays open.
  Future<void> reject(String callId, {String? reason}) {
    final proposal = _proposals[callId];
    return proposal != null && proposal.skipped
        ? _rejectSkipped(proposal, reason)
        : _decide(callId, approve: false, reason: reason);
  }

  Future<void> approveAll() => _decideAll(approve: true);

  Future<void> _decide(
    String callId, {
    required bool approve,
    String? reason,
  }) async {
    final proposal = _proposals[callId];
    if (proposal == null || proposal.approved != null) return;
    proposal.approved = approve;
    proposal.rejectReason = reason;
    notifyListeners();
    if (pendingProposals.isEmpty) {
      await _resume();
    } else if (approve) {
      // The model answers once all are decided, but the text changes now:
      // the user may write or leave before deciding on the rest.
      await (_applying = _applying.then((_) => _applyApproved(proposal)));
    } else {
      await _store();
    }
  }

  /// Applies one approved change while others still wait, and stores that
  /// it was.
  Future<void> _applyApproved(EditProposal proposal) async {
    final call = proposal.call;
    if (_cancel?.isCancelled ?? true) _cancel = CancelToken();
    _holdWork();
    final result = await _runTool(call, _workspaceForTurn());
    proposal.result = result;
    if (result.isError) {
      entries.add(ErrorEntry(_id('error'), result.content));
    }
    if (!busy) BackgroundWork.instance.release(_workKey);
    notifyListeners();
    // Not for a conversation cleared meanwhile.
    if (!identical(_proposals[call.id], proposal)) return;
    await _store();
  }

  /// Stores the chat after something the user did to a card, which counts
  /// also when that fails.
  Future<void> _store() async {
    try {
      await _persist();
    } catch (e) {
      AppLogger().w('Could not store the editor chat: $e');
    }
  }

  /// The editor's tools, whose changes also tell the model that they were
  /// approved. The model makes them as proposals, so with a result that
  /// says only what changed, it can tell the user that they still wait for
  /// approval.
  List<mpa.RegisteredTool> _toolsFor(EditorWorkspace ws, EditorMode mode) => [
    for (final tool in buildEditorTools(ws, mode, _languages))
      if (editorMutatingTools.contains(tool.definition.name))
        mpa.RegisteredTool(
          definition: tool.definition,
          policy: tool.policy,
          handler: (call, {cancelToken}) async {
            final result = await tool.handler(call, cancelToken: cancelToken);
            if (result.isError) return result;
            // Only a change applied without asking has no card.
            final approval = _proposals.containsKey(call.id)
                ? 'The user has approved this change; it is not waiting for '
                      'approval.'
                : 'The user has auto-approve on, so this change was not '
                      'shown for approval and is not waiting for it.';
            return mpa.ToolResult(
              toolCallId: result.toolCallId,
              content: '${result.content}\n$approval',
            );
          },
        )
      else
        tool,
  ];

  /// Runs a change outside the model's own rounds.
  Future<mpa.ToolResult> _runTool(mpa.ToolCall call, EditorWorkspace ws) async {
    String error;
    try {
      final tool = _toolsFor(
        ws,
        EditorMode.edit,
      ).firstWhere((t) => t.definition.name == call.name);
      return await tool.handler(call, cancelToken: _cancel);
    } on DioException catch (e) {
      error = e.type == DioExceptionType.cancel
          ? _stopped
          : (e.message ?? '$e');
    } catch (e) {
      error = '$e';
    }
    return mpa.ToolResult(toolCallId: call.id, content: error, isError: true);
  }

  static const _stopped =
      'Stopped before it finished. Part of it may be applied, so read the '
      'text before trying again.';

  Future<void> _decideAll({required bool approve, String? reason}) async {
    for (final p in pendingProposals) {
      p.approved = approve;
      p.rejectReason = reason;
    }
    notifyListeners();
    await _resume();
  }

  Future<void> _resume() async {
    final paused = _paused;
    if (paused == null) return;
    // The model's answer can take minutes. If the app closes before it, the
    // chat opened again still has what was decided, with the reasons. What
    // is stored is taken now, while the proposals still count as waiting.
    final stored = _store();
    _paused = null;
    busy = true;
    _holdWork();
    notifyListeners();
    await _applying;
    await stored;
    final approved = <String>{};
    final rejected = <String, mpa.ToolResult>{};
    for (final call in paused.pendingApprovals) {
      final p = _proposals[call.id];
      if (p?.approved == true && p?.result == null) {
        approved.add(call.id);
      } else {
        rejected[call.id] = _answerTo(call, p);
      }
    }
    await _drive(
      () => _coordinatorFor().resume(
        paused,
        model: model,
        approvedCallIds: approved,
        rejectedCallResults: rejected,
        cancelToken: _cancel,
        onEvent: _onEvent,
      ),
    );
  }

  /// Makes the conversation shorter when it would not fit the context
  /// length with the new message and room for the work it starts: first
  /// without the chapters and other text the model read earlier, then, if
  /// that is not enough, without the oldest turns, whole. The system
  /// message always stays. The chat on screen keeps
  /// showing everything; only what the model is sent gets shorter.
  void _makeRoom(String incoming) {
    final limit = _contextLength();
    // Room for reading and an answer, but no more than a third of a small
    // context, so the conversation itself keeps a place in it.
    final work = 2 * ContextPruner.outputReserve(limit ~/ 2, _wantedOutput);
    final room = ContextPruner.estimateText(incoming) + work + _margin;
    final shed = ContextPruner.shedResults(
      messages: _messages,
      limit: limit,
      incoming: room,
    );
    if (!identical(shed, _messages)) {
      _messages = shed;
      _meter.invalidate();
    }
    final fitted = ContextPruner.fit(
      messages: _messages,
      groupStarts: [
        for (var i = 0; i < _messages.length; i++)
          if (_messages[i].role == 'user') i,
      ],
      limit: limit,
      incoming: room,
    );
    if (!fitted.pruned) return;
    AppLogger().i(
      'Editor chat would pass $limit tokens; the model no longer sees its '
      '${fitted.droppedGroups} oldest turn(s).',
    );
    _messages = List.of(fitted.messages);
    _meter
      ..droppedTurns += fitted.droppedGroups
      ..invalidate();
  }

  /// The most model rounds one message may take.
  static const _maxSteps = 24;

  mpa.ToolCoordinator _coordinatorFor({int maxSteps = _maxSteps}) {
    final limit = _contextLength();
    return _coordinator = mpa.ToolCoordinator(
      service: FittedBackend(
        backend,
        limit: limit,
        onShed: (tokens) {
          AppLogger().i(
            'Editor chat left out about $tokens tokens the model read '
            'earlier, to stay under $limit.',
          );
          _meter.shrink(tokens);
        },
      ),
      tools: [
        for (final tool in _toolsFor(_workspaceForTurn(), mode))
          if (_toolNames?.contains(tool.definition.name) ?? true) tool,
      ],
      autoApproveRequiredTools: autoApprove,
      options: mpa.ToolRunOptions(
        maxRounds: maxSteps,
        maxTokens: ContextPruner.outputReserve(limit, _wantedOutput),
        // Results are cut to [EditorWorkspace.resultCharBudget] characters.
        // This only has to be out of its way, at three bytes for a Japanese
        // character; a result past it would be lost whole.
        maxResultBytes: 256 * 1024,
        temperature: 0.4,
        maxInvalidArgumentRetries: 1,
        maxEmptyTurnRetries: 1,
        // Approved edits often touch the same chapter. Run them one after
        // the other so each one saves on top of the last.
        parallelExecution: false,
      ),
      historyType: 'editor',
    );
  }

  /// The workspace for the running turn, or for a change applied outside
  /// it, whose edits go to [edits].
  EditorWorkspace _workspaceForTurn({
    List<TranslationEdit>? edits,
    String? turnId,
  }) {
    final ws = workspace;
    return EditorWorkspace(
        bookId: ws.bookId,
        repository: ws.repository,
        loadGlossary: ws.loadGlossary,
        saveGlossary: ws.saveGlossary,
        retranslate: ws.retranslate,
        retranslatePassages: ws.retranslatePassages,
        onTitlesChanged: ws.onTitlesChanged,
        onTasks: (list) => tasks = list.tasks.isEmpty ? null : list,
        shownBefore: ws.shownBefore,
        summariesBefore: summariesBefore,
        readersPlace: () async => switch (position?.call()) {
          final open? => (
            chapterIndex: open.chapterIndex,
            number: ChapterText.parseAlias(
              open.selected ?? open.lastVisible ?? '',
            )?.number,
          ),
          null => await ws.readersPlace?.call(),
        },
        onEdit: (edit) {
          (edits ?? _turnEdits).add(edit);
          ws.onEdit(edit);
        },
      )
      ..turnId = turnId ?? _turnId
      // A sixth of the context per result, so a few reads fit in one turn.
      ..resultCharBudget = (_contextLength() * ContextPruner.charsPerToken / 6)
          .round()
          .clamp(3000, 40000);
  }

  /// Names this chat's model rounds to [BackgroundWork].
  final Object _workKey = Object();

  @visibleForTesting
  Object get backgroundWorkKey => _workKey;

  /// Every model round, the first after a message and each one after the
  /// user decided on proposals, keeps going with the app in the
  /// background, shown in the background notification.
  void _holdWork() {
    BackgroundWork.instance.hold(_workKey, 'Assistant working');
  }

  /// Ends the background hold, and if nobody is looking says why the
  /// assistant stopped: waiting for approval, replied, or failed.
  void _releaseWork() {
    if (!BackgroundWork.instance.isHeld(_workKey)) return;
    BackgroundWork.instance.release(_workKey);
    final last = entries.lastOrNull;
    final waiting = pendingProposals.length;
    final (title, message) = waiting > 0
        ? (
            'Assistant needs your approval',
            '${waiting == 1 ? '1 change is' : '$waiting changes are'} '
                'waiting${aside ? '' : ' in the Assistant tab'}.',
          )
        : last is ErrorEntry
        ? ('Assistant stopped', last.message)
        : (
            'Assistant replied',
            last is AssistantEntry && last.text.trim().isNotEmpty
                ? _snippet(last.text)
                : aside
                ? 'The answer is in the book.'
                : 'The answer is in the Assistant tab.',
          );
    WorkNotices.instance
        .show(id: WorkNotices.assistant, title: title, message: message)
        .ignore();
  }

  static String _snippet(String text) {
    final flat = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return flat.length <= 160 ? flat : '${flat.substring(0, 157)}…';
  }

  /// Goes on with [other], a conversation held beside this one, as a chat
  /// of its own: the one open here stays among the recent ones. The cards
  /// that waited there still wait, and its changes can still be undone.
  /// False while either is working.
  Future<bool> continueFrom(EditorChat other) async {
    if (!await other._settled() || !await _settled()) return false;
    busy = true;
    try {
      await _useBookLanguages();
      final stored = other._encode(
        messages: [
          // The assistant's own rules from here on, not Ask's.
          mpa.ChatMessage(role: 'system', content: _systemPrompt(_languages)),
          ...other._messages.where((m) => m.role != 'system'),
        ],
        entries: [..._entriesFrom(other._opening), ...other.entries],
      );
      final dao = database.aiSessionsDao;
      final id = await dao.startSession(
        workspace.bookId,
        kind,
        messages: stored.messages,
        state: stored.state,
        keep: keptChats,
      );
      final row = (await dao.session(id))!;
      _reset();
      _show(row);
    } finally {
      busy = false;
    }
    notifyListeners();
    _nameChat().ignore();
    return true;
  }

  /// Has the model write the open chat's title, once there is an answer to
  /// go by. When that fails, the next answer is the last try.
  Future<void> _nameChat() async {
    final write = writeTitle;
    final id = _sessionId;
    if (write == null || id == null || _title != null) return;
    if (!entries.any((e) => e is AssistantEntry || e is ProposalEntry)) return;
    if (_failedTitles[id] == 2 || !_naming.add(id)) return;
    String? title;
    try {
      title = await write(List.of(entries));
    } catch (e) {
      AppLogger().w('Could not name the editor chat: $e');
    } finally {
      _naming.remove(id);
    }
    if (title == null) {
      _failedTitles[id] = (_failedTitles[id] ?? 0) + 1;
      return;
    }
    // The chat may have been left meanwhile; the title is still its own.
    if (id == _sessionId) _title = title;
    try {
      await database.aiSessionsDao.setTitle(id, title);
    } catch (e) {
      AppLogger().w('Could not store the editor chat\'s title: $e');
    }
  }

  /// Work that ends after the panel closed has nobody left to tell.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    BackgroundWork.instance.release(_workKey);
    super.dispose();
  }

  Future<void> _drive(Future<mpa.ToolRunOutcome> Function() run) async {
    busy = true;
    _cancel ??= CancelToken();
    if (_cancel!.isCancelled) _cancel = CancelToken();
    activity = 'Thinking…';
    _holdWork();
    notifyListeners();
    try {
      final outcome = await run();
      _messages = List.of(outcome.messages);
      if (outcome.isPaused && outcome.pendingApprovals.isEmpty) {
        // Stopped while a change was being applied: there is nothing to
        // decide, and the model learns how far it came.
        for (final item in outcome.pendingCalls) {
          _messages.add(
            mpa.ChatMessage.toolResult(
              toolCallId: item.call.id,
              content: item.result?.content ?? _stopped,
              isError: item.result?.isError ?? true,
            ),
          );
        }
        _endTurn();
        entries.add(ErrorEntry(_id('error'), 'Stopped.'));
      } else if (outcome.isPaused) {
        _paused = outcome;
        for (final call in outcome.pendingApprovals) {
          if (_proposals.containsKey(call.id)) continue;
          final proposal = EditProposal(
            call: call,
            preview: await previewCall(workspace, call),
          );
          _proposals[call.id] = proposal;
          if (proposal.preview.error != null) {
            // A call that cannot apply as written is not put to the user:
            // it shows as a failed tool row and goes back to the model.
            proposal
              ..approved = false
              ..returned = true;
            entries.add(
              ToolEntry(
                'tool-${call.id}',
                '${proposal.preview.title}: not applied',
                failed: true,
                done: true,
              ),
            );
          } else {
            entries.add(ProposalEntry(_id('proposal'), proposal));
          }
        }
      } else {
        _endTurn();
        if (outcome.cancelled) {
          entries.add(ErrorEntry(_id('error'), 'Stopped.'));
        } else if (outcome.failure is mpa.ToolLimitExceededFailure) {
          // The calls over the limit never ran, so the model is not told
          // that the user passed over a change.
          _answerOpenCalls(
            'Not run: too many tool calls for one message. Call it again if '
            'you still need it.',
          );
          await _sumUp();
          entries.add(
            ErrorEntry(
              _id('error'),
              'Stopped after too many steps for one message. Send another '
              'message, such as "go on", to continue from here.',
            ),
          );
        } else if (outcome.failure != null) {
          entries.add(ErrorEntry(_id('error'), outcome.failure!.message));
        }
      }
      await _persist();
    } on DioException catch (e) {
      _endTurn();
      entries.add(
        ErrorEntry(
          _id('error'),
          e.type == DioExceptionType.cancel ? 'Stopped.' : (e.message ?? '$e'),
        ),
      );
      await _store();
    } catch (e) {
      _endTurn();
      entries.add(ErrorEntry(_id('error'), '$e'));
      await _store();
    } finally {
      busy = false;
      activity = null;
      _streaming = null;
      notifyListeners();
    }
    // Every waiting call went back to the model: let it try again (still
    // held, so the notification stays up between the rounds).
    if (_paused != null && pendingProposals.isEmpty) {
      await _resume();
      return;
    }
    _nameChat().ignore();
    _releaseWork();
  }

  static const _lastStepNote =
      '[That was the last step this message could take. Do not call tools '
      'now. Answer with what you have so far: what you found or did, and '
      'what is left. The user can write "go on" to continue.]';

  /// Has the model answer from what it has when a message ran out of steps,
  /// so everything it read is not for nothing. Without a usable answer the
  /// conversation stays as it was.
  Future<void> _sumUp() async {
    if (_cancel?.isCancelled ?? false) return;
    final shown = entries.length;
    mpa.ToolRunOutcome? outcome;
    try {
      outcome = await _coordinatorFor(maxSteps: 1).run(
        mpa.MessagesContext([
          ..._messages,
          mpa.ChatMessage(role: 'user', content: _lastStepNote),
        ]),
        model: model,
        cancelToken: _cancel,
        toolChoice: const mpa.ToolChoice.none(),
        onEvent: _onEvent,
      );
    } catch (e) {
      AppLogger().w('The editor chat could not sum up: $e');
    }
    if (outcome?.finalText.trim().isNotEmpty ?? false) {
      _messages = List.of(outcome!.messages);
    } else {
      // Half an answer the model won't remember would only confuse.
      entries.removeRange(shown, entries.length);
      _streaming = null;
    }
  }

  void _endTurn() {
    if (_turnEdits.isNotEmpty) {
      entries.add(TurnEditsEntry(_id('edits'), List.of(_turnEdits)));
      _turnEdits.clear();
    }
  }

  /// Undoes a turn's edits, newest first.
  Future<void> undoTurn(TurnEditsEntry entry) {
    final undoing = _applying.then((_) => _undoTurn(entry));
    _applying = undoing.catchError((_) {});
    return undoing;
  }

  Future<void> _undoTurn(TurnEditsEntry entry) async {
    if (entry.undone || !entries.contains(entry)) return;
    final glossary = await workspace.loadGlossary();
    final undone = <TranslationEdit>[];
    String? error;
    try {
      for (final edit in entry.edits.reversed) {
        await workspace.repository.undo(workspace.bookId, edit, glossary);
        undone.insert(0, edit);
      }
    } on StaleEditException catch (e) {
      error = e.message;
    } on ChapterBusyException catch (e) {
      error = '$e';
    }
    entry
      ..undone = error == null
      ..undoError = error;
    if (error != null) entry.edits.removeWhere(undone.contains);
    if (undone.isNotEmpty) {
      _tellModel(
        '[The user undid your edits from that turn: '
        '${undone.map((e) => e.description).join('; ')}.]',
      );
    }
    await _store();
    notifyListeners();
  }

  /// Puts [note], something the user did in the app, in the conversation.
  void _tellModel(String note) {
    if (_paused != null) {
      _heldNotes.add(note);
      return;
    }
    _messages
      ..add(mpa.ChatMessage(role: 'user', content: note))
      ..add(mpa.ChatMessage(role: 'assistant', content: 'Understood.'));
  }

  /// Applies a proposal the user had passed over with a new message, say
  /// to ask about it first. The change is checked against the text as it
  /// is now, like any other, and can be undone.
  Future<void> applySkipped(String callId) async {
    final proposal = _proposals[callId];
    if (proposal == null ||
        !proposal.skipped ||
        proposal.approved == true ||
        busy) {
      return;
    }
    busy = true;
    activity = toolLabel(proposal.call);
    proposal
      ..applying = true
      ..applyError = null;
    _cancel = CancelToken();
    _holdWork();
    notifyListeners();
    final edits = <TranslationEdit>[];
    // The tool uses this up; a second try must be checked against it too.
    final shown = workspace.shownBefore[callId];
    final result = await _runTool(
      proposal.call,
      _workspaceForTurn(edits: edits, turnId: _id('turn')),
    );
    proposal.applying = false;
    if (result.isError) {
      proposal.applyError = result.content;
    } else {
      proposal
        ..approved = true
        ..result = result;
      _tellModel(
        '[The user applied the change you proposed before: '
        '${proposal.preview.title}.]',
      );
    }
    if (proposal.approved != true && shown != null) {
      workspace.shownBefore[callId] = shown;
    }
    if (edits.isNotEmpty) entries.add(TurnEditsEntry(_id('edits'), edits));
    busy = false;
    activity = null;
    BackgroundWork.instance.release(_workKey);
    notifyListeners();
    await _store();
  }

  /// Rejects a proposal the user had passed over with a new message. This
  /// also works while the model answers that message; it is told with the
  /// next one, like of a change applied late.
  Future<void> _rejectSkipped(EditProposal proposal, String? reason) async {
    if (proposal.approved == true || proposal.applying) return;
    proposal
      ..skipped = false
      ..applyError = null
      ..rejectReason = reason;
    final note =
        '[The user rejected the change you proposed before: '
        '${proposal.preview.title}.'
        '${reason == null ? '' : ' They said why: "$reason".'}'
        ' Do not repeat it.]';
    // A running turn replaces the messages when it ends.
    if (busy) {
      _heldNotes.add(note);
    } else {
      _tellModel(note);
    }
    notifyListeners();
    await _store();
  }

  Future<void> _onEvent(mpa.ToolRunEvent event) async {
    switch (event.type) {
      case mpa.ToolRunEventType.assistantThinking:
        activity = 'Thinking…';
      case mpa.ToolRunEventType.assistantText:
        if (event.turn == null) {
          final s = _streaming ??= AssistantEntry(_id('assistant'), '');
          if (!entries.contains(s)) entries.add(s);
          s.text += event.text ?? '';
        } else {
          // The whole text of a finished turn: it replaces what streamed,
          // and the next turn's text starts a new entry.
          final s = _streaming;
          if (s == null) {
            entries.add(AssistantEntry(_id('assistant'), event.text ?? ''));
          } else {
            s.text = event.text ?? s.text;
          }
          _streaming = null;
        }
      case mpa.ToolRunEventType.modelTurn:
        final turn = event.turn;
        _meter.record(
          turn == null ? null : turnContextTokens(turn),
          cacheRead: turn?.cacheReadInputTokens,
        );
        // A turn with text is followed by its full text (above), which
        // must land on the entry that streamed it; one without text ends
        // the streamed entry here.
        if (event.turn?.text.isEmpty ?? true) _streaming = null;
      case mpa.ToolRunEventType.executing:
        final call = event.call!;
        activity = toolLabel(call);
        if (!editorMutatingTools.contains(call.name)) {
          entries.add(ToolEntry('tool-${call.id}', toolLabel(call)));
        }
      case mpa.ToolRunEventType.result:
        final call = event.call;
        final entry = entries
            .whereType<ToolEntry>()
            .where(
              (e) => e.id == 'tool-${call?.id ?? event.result?.toolCallId}',
            )
            .firstOrNull;
        if (entry != null) {
          entry
            ..done = true
            ..failed = event.result?.isError ?? false;
        }
        // A long job can end with the app: the list says how far it came.
        if (call?.name == 'update_tasks') await _store();
        final proposal = _proposals[event.result?.toolCallId];
        if (proposal != null) {
          proposal.result = event.result;
          if (event.result!.isError) {
            entries.add(ErrorEntry(_id('error'), event.result!.content));
          }
          // The model's answer can take minutes. The chat may be gone by
          // then, and the next one must know the change was made.
          await _persist();
        }
      case mpa.ToolRunEventType.awaitingApproval:
        activity = 'Waiting for your approval';
      default:
        break;
    }
    BackgroundWork.instance.describe(_workKey, activity);
    notifyListeners();
  }

  Future<void> _persist() async {
    if (aside) return;
    final (:messages, :state) = _encode(messages: _messages, entries: entries);
    if (_sessionId == null) {
      _sessionId = await database.aiSessionsDao.startSession(
        workspace.bookId,
        kind,
        messages: messages,
        state: state,
        keep: keptChats,
      );
    } else {
      await database.aiSessionsDao.saveSession(
        _sessionId!,
        messages: messages,
        state: state,
      );
    }
  }

  /// The chat as it is stored.
  ({String messages, String state}) _encode({
    required List<mpa.ChatMessage> messages,
    required List<EditorEntry> entries,
  }) {
    final last = messages.lastOrNull;
    final encoded = jsonEncode([
      for (final m in messages) m.toJson(),
      // Changes already made, whose reply is still open.
      for (final call in last?.toolCalls ?? const <mpa.ToolCall>[])
        if (_proposals[call.id]?.result case final result?)
          mpa.ChatMessage.toolResult(
            toolCallId: call.id,
            content: result.content,
            isError: result.isError,
          ).toJson(),
    ]);
    final state = jsonEncode({
      ..._meter.chatState(
        used: contextTokens,
        turns: messages.where((m) => m.role == 'user').length,
      ),
      'title': ?_title,
      'question': ?_questionIn(entries),
      'chat': StoredChat(
        entries: entries,
        tasks: tasks,
        shownBefore: workspace.shownBefore,
        turnEdits: _turnEdits,
        notes: _heldNotes,
        waiting: _paused?.pendingCalls ?? const [],
        rounds: _paused?.rounds ?? 0,
        callsUsed: _paused?.callsUsed ?? 0,
      ).toJson(),
    });
    return (messages: encoded, state: state);
  }

  /// The first question of a chat, short enough for a list.
  static String? _questionIn(List<EditorEntry> entries) {
    final first = entries.whereType<UserEntry>().firstOrNull?.text ?? '';
    return first.trim().isEmpty ? null : clipChatTitle(first);
  }

  /// The first question in the stored [messages] of a chat that names none
  /// itself.
  static String? questionInMessages(String messages) {
    try {
      return _questionIn(
        _entriesFrom([
          for (final m in jsonDecode(messages) as List)
            mpa.ChatMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ]),
      );
    } catch (e) {
      AppLogger().w('Could not read a stored editor chat: $e');
      return null;
    }
  }

  /// Rebuilds the visible chat from stored messages.
  static List<EditorEntry> _entriesFrom(List<mpa.ChatMessage> messages) {
    final out = <EditorEntry>[];
    for (final m in messages) {
      switch (m.role) {
        case 'user':
          if (m.content.startsWith('[The user undid') ||
              m.content.startsWith('[The user applied') ||
              m.content.startsWith('[The user rejected') ||
              m.content == _droppedTasks) {
            continue;
          }
          final content = ReviewPosition.strip(EditorTaskList.strip(m.content));
          final (text, added) = AddedParagraphsBlock.strip(content);
          final discuss = text.startsWith('[Discuss mode: do not edit.]\n');
          out.add(
            UserEntry(
              _id('user'),
              discuss
                  ? text.substring('[Discuss mode: do not edit.]\n'.length)
                  : text,
              mode: discuss ? EditorMode.discuss : EditorMode.edit,
              added: added,
              words: AddedParagraphsBlock.wordsIn(content),
            ),
          );
        case 'assistant':
          if (m.content.trim().isNotEmpty && m.content != 'Understood.') {
            out.add(AssistantEntry(_id('assistant'), m.content));
          }
          for (final call in m.toolCalls) {
            out.add(ToolEntry(_id('tool'), toolLabel(call), done: true));
          }
      }
    }
    return out;
  }
}

/// A short description of a tool call for the activity rows.
String toolLabel(mpa.ToolCall call) {
  final a = call.arguments;
  return switch (call.name) {
    'list_chapters' => 'Listed the chapters',
    'update_tasks' => 'Updated the task list',
    'list_glossary' =>
      (a['query'] ?? '').toString().isEmpty
          ? 'Read the glossary'
          : 'Looked up “${a['query']}” in the glossary',
    'edit_title' =>
      a['chapter'] == null
          ? 'Book title → ${a['title']}'
          : 'Chapter ${a['chapter']} title → ${a['title']}',
    'read_chapter' =>
      'Read chapter ${a['chapter']}'
          '${a['from'] == null
              ? ''
              : a['to'] == null
              ? ' from ${a['from']}'
              : ', ${a['from']}–${a['to']}'}',
    'read_summaries' =>
      (a['about'] ?? '').toString().isEmpty
          ? 'Read the summaries'
          : 'Looked for “${a['about']}” in the summaries',
    'edit_summary' => 'Correct the summary at ${a['paragraph']}',
    'search' => 'Searched for “${a['query']}”',
    'list_issues' =>
      a['chapter'] == null
          ? 'Listed issues'
          : 'Listed issues in chapter ${a['chapter']}',
    'run_checks' =>
      a['chapter'] == null
          ? 'Ran the checks'
          : 'Ran the checks on chapter ${a['chapter']}',
    'find_leftover_japanese' => 'Looked for untranslated text',
    'flag_issue' => 'Flagged ${a['paragraph']}: ${a['message']}',
    'edit_translation' =>
      'Edit ${a['from']}${a['to'] != null ? '–${a['to']}' : ''}',
    'replace_text' =>
      (a['replace'] ?? '').toString().isEmpty
          ? 'Remove “${a['find']}”'
          : 'Replace “${a['find']}” with “${a['replace']}”',
    'update_glossary' => 'Glossary ${a['term']} → ${a['preferred_en']}',
    'retranslate_passages' =>
      (a['paragraphs'] as List?)?.isNotEmpty ?? false
          ? 'Translate ${(a['paragraphs'] as List).take(6).join(', ')} again'
          : 'Translate flagged passages again${a['chapter'] != null ? ' in chapter ${a['chapter']}' : ''}',
    'shift_translations' =>
      'Move translations ${a['direction']} from ${a['from']}',
    'join_or_split' =>
      a['action'] == 'split'
          ? 'Split ${a['from']}'
          : 'Join ${a['from']} with ${a['to'] ?? 'the next one'}',
    'retranslate_chapters' =>
      a['only_missing'] == true
          ? 'Translate what is missing in chapter ${(a['chapters'] as List?)?.join(', ')}'
          : 'Translate chapter ${(a['chapters'] as List?)?.join(', ')} again',
    _ => call.name,
  };
}
