import 'dart:convert';

/// What an edit did to one line of the original: its translation, and
/// whether it goes on with the paragraph above.
class RowChange {
  const RowChange({
    required this.id,
    required this.before,
    required this.after,
    this.joinedBefore = false,
    this.joinedAfter = false,
  });

  /// The paragraph row.
  final int id;
  final String before;
  final String after;
  final bool joinedBefore;
  final bool joinedAfter;

  Map<String, dynamic> toJson() => {
    'id': id,
    'before': before,
    'after': after,
    if (joinedBefore) 'joinedBefore': true,
    if (joinedAfter) 'joinedAfter': true,
  };

  factory RowChange.fromJson(Map<String, dynamic> json) => RowChange(
    id: json['id'] as int,
    before: json['before'] as String? ?? '',
    after: json['after'] as String? ?? '',
    joinedBefore: json['joinedBefore'] == true,
    joinedAfter: json['joinedAfter'] == true,
  );
}

/// One applied change to a chapter's translation, kept so it can be undone.
class TranslationEdit {
  const TranslationEdit({
    required this.chapterIndex,
    required this.rows,
    required this.description,
    this.moves = const {},
    this.id,
    this.turnId,
  });

  /// Its place in the stored history; null when it changed nothing.
  final int? id;
  final int chapterIndex;
  final List<RowChange> rows;
  final String description;

  /// Where notes went when translations moved along the paragraphs, from
  /// row to row, so an undo can take them back.
  final Map<int, int> moves;

  /// The chat turn that made the edit, so a whole turn can be undone.
  final String? turnId;

  /// What the history stores of it.
  String encodeChanges() => jsonEncode({
    'chapter': chapterIndex,
    'rows': [for (final row in rows) row.toJson()],
    if (moves.isNotEmpty)
      'moves': [
        for (final MapEntry(:key, :value) in moves.entries) [key, value],
      ],
  });

  /// The edit stored as [changes], or null when it can't be read.
  static TranslationEdit? decode({
    required int id,
    required String description,
    required String changes,
    String? turnId,
  }) {
    try {
      final json = jsonDecode(changes) as Map<String, dynamic>;
      return TranslationEdit(
        id: id,
        chapterIndex: json['chapter'] as int,
        rows: [
          for (final row in json['rows'] as List)
            RowChange.fromJson(row as Map<String, dynamic>),
        ],
        moves: {
          for (final move in json['moves'] as List? ?? const [])
            (move as List)[0] as int: move[1] as int,
        },
        description: description,
        turnId: turnId,
      );
    } on Object {
      return null;
    }
  }
}
