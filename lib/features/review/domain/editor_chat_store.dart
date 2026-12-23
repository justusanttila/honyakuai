import 'package:multi_provider_ai/multi_provider_ai.dart' as mpa;

import 'editor_chat.dart';
import 'editor_tasks.dart';
import 'editor_tools.dart';
import 'review_repository.dart';

/// The assistant's chat as the user left it, kept beside the messages the
/// model is sent: those say nothing of the cards, and lose their oldest
/// turns when the context is full.
class StoredChat {
  const StoredChat({
    required this.entries,
    this.tasks,
    this.shownBefore = const {},
    this.turnEdits = const [],
    this.notes = const [],
    this.waiting = const [],
    this.rounds = 0,
    this.callsUsed = 0,
  });

  /// Raised when what is stored changes so that it can't be read as before.
  static const version = 1;

  final List<EditorEntry> entries;

  /// The assistant's task list; null when it keeps none.
  final EditorTaskList? tasks;

  /// The text each card was shown against ([EditorWorkspace.shownBefore]).
  final Map<String, Map<int, String?>> shownBefore;

  /// Edits of a turn that has not ended.
  final List<TranslationEdit> turnEdits;

  /// What the model is still to be told.
  final List<String> notes;

  /// The calls of the reply whose cards wait for the user; empty when none
  /// does.
  final List<mpa.PendingToolCall> waiting;
  final int rounds;
  final int callsUsed;

  Map<String, dynamic> toJson() => {
    'version': version,
    'entries': [for (final e in entries) _entryJson(e)],
    'tasks': ?tasks?.toJson(),
    if (turnEdits.isNotEmpty)
      'turnEdits': [for (final e in turnEdits) _editJson(e)],
    if (notes.isNotEmpty) 'notes': notes,
    if (waiting.isNotEmpty) ...{
      'waiting': [for (final call in waiting) call.toJson()],
      'rounds': rounds,
      'callsUsed': callsUsed,
    },
  };

  /// The chat stored as [json], or null when there is none this version
  /// can read. [newId] names the entries.
  static StoredChat? fromJson(
    Object? json,
    String Function(String prefix) newId,
  ) {
    if (json is! Map || json['version'] != version) return null;
    final shown = <String, Map<int, String?>>{};
    return StoredChat(
      entries: [
        for (final e in json['entries'] as List)
          ?_entry(Map<String, dynamic>.from(e as Map), newId, shown),
      ],
      tasks: switch (json['tasks']) {
        final Map tasks => EditorTaskList.fromArguments(
          Map<String, dynamic>.from(tasks),
        ),
        _ => null,
      },
      shownBefore: shown,
      turnEdits: _edits(json['turnEdits']),
      notes: [...?(json['notes'] as List?)?.cast<String>()],
      waiting: [
        for (final call in json['waiting'] as List? ?? const [])
          mpa.PendingToolCall.fromJson(Map<String, dynamic>.from(call as Map)),
      ],
      rounds: json['rounds'] as int? ?? 0,
      callsUsed: json['callsUsed'] as int? ?? 0,
    );
  }

  Map<String, dynamic> _entryJson(EditorEntry entry) => switch (entry) {
    UserEntry e => {
      'type': 'user',
      'text': e.text,
      if (e.mode != null) 'mode': e.mode!.name,
      if (e.added.isNotEmpty) 'added': e.added,
      if (e.words.isNotEmpty) 'words': e.words,
    },
    AssistantEntry e => {'type': 'assistant', 'text': e.text},
    ToolEntry e => _toolJson(e),
    // Made for the screen only, never part of the chat itself.
    ToolGroupEntry e => {
      'type': 'tools',
      'tools': [for (final t in e.tools) _toolJson(t)],
    },
    ProposalEntry(:final proposal) => {
      'type': 'proposal',
      'call': proposal.call.toJson(),
      'title': proposal.preview.title,
      'rows': [
        for (final r in proposal.preview.rows)
          [r.alias, r.source, r.before, r.after],
      ],
      'reason': ?proposal.preview.reason,
      'approved': ?proposal.approved,
      'rejectReason': ?proposal.rejectReason,
      if (proposal.skipped) 'skipped': true,
      'applyError': ?proposal.applyError,
      'result': ?proposal.result?.toJson(),
      if (shownBefore[proposal.call.id] case final shown?)
        'shown': {
          for (final MapEntry(:key, :value) in shown.entries) '$key': value,
        },
    },
    TurnEditsEntry e => {
      'type': 'edits',
      'edits': [for (final edit in e.edits) _editJson(edit)],
      if (e.undone) 'undone': true,
      'undoError': ?e.undoError,
    },
    ErrorEntry e => {'type': 'error', 'text': e.message},
  };

  static Map<String, dynamic> _toolJson(ToolEntry e) => {
    'type': 'tool',
    'id': e.id,
    'text': e.label,
    if (e.failed) 'failed': true,
  };

  static EditorEntry? _entry(
    Map<String, dynamic> json,
    String Function(String prefix) newId,
    Map<String, Map<int, String?>> shown,
  ) {
    final text = json['text'] as String? ?? '';
    switch (json['type']) {
      case 'user':
        return UserEntry(
          newId('user'),
          text,
          mode: EditorMode.values.asNameMap()[json['mode']],
          added: [...?(json['added'] as List?)?.cast<String>()],
          words: {...?(json['words'] as Map?)?.cast<String, String>()},
        );
      case 'assistant':
        return AssistantEntry(newId('assistant'), text);
      case 'tool':
        return ToolEntry(
          json['id'] as String,
          text,
          failed: json['failed'] == true,
          done: true,
        );
      case 'proposal':
        final call = mpa.ToolCall.fromJson(
          Map<String, dynamic>.from(json['call'] as Map),
        );
        if (json['shown'] case final Map before) {
          shown[call.id] = {
            for (final MapEntry(:key, :value) in before.entries)
              int.parse(key as String): value as String?,
          };
        }
        final result = json['result'];
        return ProposalEntry(
          newId('proposal'),
          EditProposal(
              call: call,
              preview: EditPreview(
                title: json['title'] as String,
                rows: [
                  for (final row in json['rows'] as List)
                    (
                      alias: (row as List)[0] as String,
                      source: row[1] as String,
                      before: row[2] as String,
                      after: row[3] as String,
                    ),
                ],
                reason: json['reason'] as String?,
              ),
            )
            ..approved = json['approved'] as bool?
            ..rejectReason = json['rejectReason'] as String?
            ..skipped = json['skipped'] == true
            ..applyError = json['applyError'] as String?
            ..result = result is Map
                ? mpa.ToolResult.fromJson(Map<String, dynamic>.from(result))
                : null,
        );
      case 'edits':
        return TurnEditsEntry(newId('edits'), _edits(json['edits']))
          ..undone = json['undone'] == true
          ..undoError = json['undoError'] as String?;
      case 'error':
        return ErrorEntry(newId('error'), text);
      default:
        return null;
    }
  }

  static Map<String, dynamic> _editJson(TranslationEdit e) => {
    'id': ?e.id,
    'description': e.description,
    'changes': e.encodeChanges(),
    'turn': ?e.turnId,
  };

  static List<TranslationEdit> _edits(Object? json) => [
    for (final e in json as List? ?? const [])
      if (e case {
        'id': final int id,
        'description': final String description,
        'changes': final String changes,
      })
        ?TranslationEdit.decode(
          id: id,
          description: description,
          changes: changes,
          turnId: e['turn'] as String?,
        ),
  ];
}
