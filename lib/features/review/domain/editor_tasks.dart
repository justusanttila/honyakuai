/// How far one step of the assistant's task list is.
enum EditorTaskStatus { todo, doing, done }

/// The assistant's list of the steps of a longer job, with what it has to
/// remember for the rest of it. It is kept beside the conversation and
/// sent along with each message while steps are open, so the job goes on
/// even after the messages it started with no longer fit the context.
class EditorTaskList {
  const EditorTaskList(this.tasks, {this.notes = ''});

  final List<({String text, EditorTaskStatus status})> tasks;
  final String notes;

  static const _start = '[Your task list for the job you are on:\n';
  static const _end = '\n[End of the task list.]\n';

  static const maxTasks = 40;
  static const _maxText = 200;
  static const maxNotes = 2000;

  int get doneCount =>
      tasks.where((t) => t.status == EditorTaskStatus.done).length;

  bool get isDone => doneCount == tasks.length;

  /// The step to name when only one is shown: the one worked on, or the
  /// next; null when all are done.
  String? get current =>
      (tasks.where((t) => t.status == EditorTaskStatus.doing).firstOrNull ??
              tasks.where((t) => t.status == EditorTaskStatus.todo).firstOrNull)
          ?.text;

  /// The list as it goes before a message.
  String describe() {
    final lines = [
      for (final t in tasks)
        '- [${switch (t.status) {
          EditorTaskStatus.todo => ' ',
          EditorTaskStatus.doing => 'doing',
          EditorTaskStatus.done => 'x',
        }}] ${t.text}',
      if (notes.isNotEmpty) 'Notes: $notes',
    ];
    return '$_start${lines.join('\n')}$_end';
  }

  /// [message] without the list put before it.
  static String strip(String message) {
    if (!message.startsWith(_start)) return message;
    final end = message.indexOf(_end);
    return end < 0 ? message : message.substring(end + _end.length);
  }

  /// The list a tool call gives. Throws [ArgumentError] on one that can't
  /// be read.
  factory EditorTaskList.fromArguments(Map<String, dynamic> args) {
    final raw = args['tasks'];
    if (raw is! List) throw ArgumentError('tasks must be a list.');
    if (raw.length > maxTasks) {
      throw ArgumentError(
        'At most $maxTasks tasks. Put several chapters in one.',
      );
    }
    return EditorTaskList([
      for (final t in raw)
        if (t is Map && '${t['task'] ?? ''}'.trim().isNotEmpty)
          (
            text: _line('${t['task']}', _maxText),
            status:
                EditorTaskStatus.values.asNameMap()[t['status']] ??
                EditorTaskStatus.todo,
          ),
    ], notes: _line('${args['notes'] ?? ''}', maxNotes));
  }

  static String _line(String text, int max) {
    final flat = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return flat.length <= max
        ? flat
        : '${String.fromCharCodes(flat.runes.take(max - 1))}…';
  }

  Map<String, dynamic> toJson() => {
    'tasks': [
      for (final t in tasks) {'task': t.text, 'status': t.status.name},
    ],
    if (notes.isNotEmpty) 'notes': notes,
  };
}
