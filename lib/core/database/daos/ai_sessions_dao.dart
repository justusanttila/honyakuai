import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/ai_sessions_table.dart';

part 'ai_sessions_dao.g.dart';

/// A stored conversation as a list shows it. [messages] is there only when
/// its state names no first question.
typedef StoredSession = ({
  int id,
  DateTime updatedAt,
  bool active,
  String? title,
  String? question,
  bool waits,
  String? messages,
});

@DriftAccessor(tables: [AiSessions])
class AiSessionsDao extends DatabaseAccessor<AppDatabase>
    with _$AiSessionsDaoMixin {
  AiSessionsDao(super.db);

  Future<AiSessionRow?> activeSession(String bookId, String kind) {
    return (select(aiSessions)
          ..where(
            (s) =>
                s.bookId.equals(bookId) &
                s.kind.equals(kind) &
                s.active.equals(true),
          )
          ..orderBy([(s) => OrderingTerm.desc(s.id)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// The active session of [kind] for [bookId] as it changes: its state
  /// column and how many characters its messages take; null while there is
  /// none. The messages themselves stay unread, so a long conversation
  /// costs little to watch.
  Stream<({String state, int messageChars})?> watchActiveState(
    String bookId,
    String kind,
  ) {
    final chars = aiSessions.messages.length;
    final query = selectOnly(aiSessions)
      ..addColumns([aiSessions.state, chars])
      ..where(
        aiSessions.bookId.equals(bookId) &
            aiSessions.kind.equals(kind) &
            aiSessions.active.equals(true),
      )
      ..orderBy([OrderingTerm.desc(aiSessions.id)])
      ..limit(1);
    return query
        .watch()
        .map(
          (rows) => rows.isEmpty
              ? null
              : (
                  state: rows.first.read(aiSessions.state) ?? '{}',
                  messageChars: rows.first.read(chars) ?? 0,
                ),
        )
        .distinct();
  }

  Future<AiSessionRow?> session(int id) =>
      (select(aiSessions)..where((s) => s.id.equals(id))).getSingleOrNull();

  /// The newest [limit] conversations of [kind] for [bookId], the one used
  /// last first, as a list shows them. The conversations themselves stay in
  /// the database, but for those stored before a chat kept its first
  /// question in its state: their messages come along to find it in.
  Stream<List<StoredSession>> watchSessions(
    String bookId,
    String kind, {
    required int limit,
  }) =>
      customSelect(
        'SELECT id, updated_at, active, '
        "json_extract(info, '\$.title') AS title, "
        "json_extract(info, '\$.question') AS question, "
        "COALESCE(json_array_length(info, '\$.chat.waiting'), 0) > 0 AS waits, "
        "CASE WHEN json_extract(info, '\$.question') IS NULL THEN messages END "
        'AS messages '
        "FROM (SELECT *, CASE WHEN json_valid(state) THEN state ELSE '{}' END "
        'AS info FROM ai_sessions WHERE book_id = ? AND kind = ? '
        'ORDER BY updated_at DESC, id DESC LIMIT ?) '
        'ORDER BY updated_at DESC, id DESC',
        variables: [
          Variable.withString(bookId),
          Variable.withString(kind),
          Variable.withInt(limit),
        ],
        readsFrom: {aiSessions},
      ).watch().map(
        (rows) => [
          for (final row in rows)
            (
              id: row.read<int>('id'),
              updatedAt: row.read<DateTime>('updated_at'),
              active: row.read<bool>('active'),
              title: row.readNullable<String>('title'),
              question: row.readNullable<String>('question'),
              waits: row.read<bool>('waits'),
              messages: row.readNullable<String>('messages'),
            ),
        ],
      );

  /// Closes any active session of [kind] for [bookId] and starts a new one.
  /// With [keep], only that many of them stay, the ones used last.
  Future<int> startSession(
    String bookId,
    String kind, {
    String messages = '[]',
    String state = '{}',
    int? keep,
  }) {
    return transaction(() async {
      await closeSessions(bookId, kind);
      final id = await into(aiSessions).insert(
        AiSessionsCompanion.insert(
          bookId: bookId,
          kind: kind,
          messages: Value(messages),
          state: Value(state),
          updatedAt: DateTime.now(),
        ),
      );
      if (keep != null) {
        await customUpdate(
          'DELETE FROM ai_sessions WHERE book_id = ?1 AND kind = ?2 '
          'AND id NOT IN (SELECT id FROM ai_sessions '
          'WHERE book_id = ?1 AND kind = ?2 '
          'ORDER BY updated_at DESC, id DESC LIMIT ?3)',
          variables: [
            Variable.withString(bookId),
            Variable.withString(kind),
            Variable.withInt(keep),
          ],
          updates: {aiSessions},
          updateKind: UpdateKind.delete,
        );
      }
      return id;
    });
  }

  /// Makes the stored conversation [id] the active one of its kind.
  Future<void> activate(String bookId, String kind, int id) =>
      transaction(() async {
        await closeSessions(bookId, kind);
        await (update(aiSessions)..where((s) => s.id.equals(id))).write(
          const AiSessionsCompanion(active: Value(true)),
        );
      });

  /// Names conversation [id] in its state, leaving the rest of it as it is.
  Future<void> setTitle(int id, String title) => customUpdate(
    "UPDATE ai_sessions SET state = json_set(state, '\$.title', ?) "
    'WHERE id = ? AND json_valid(state)',
    variables: [Variable.withString(title), Variable.withInt(id)],
    updates: {aiSessions},
    updateKind: UpdateKind.update,
  );

  Future<void> deleteSession(int id) =>
      (delete(aiSessions)..where((s) => s.id.equals(id))).go();

  Future<void> saveSession(int id, {required String messages, String? state}) {
    return (update(aiSessions)..where((s) => s.id.equals(id))).write(
      AiSessionsCompanion(
        messages: Value(messages),
        state: state == null ? const Value.absent() : Value(state),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> closeSessions(String bookId, String kind) {
    return (update(aiSessions)
          ..where((s) => s.bookId.equals(bookId) & s.kind.equals(kind)))
        .write(const AiSessionsCompanion(active: Value(false)));
  }

  /// Deletes the conversations of [kind] for [bookId]: a finished one of the
  /// translator's is of no use to anyone, and takes megabytes.
  Future<void> deleteSessions(String bookId, String kind) => (delete(
    aiSessions,
  )..where((s) => s.bookId.equals(bookId) & s.kind.equals(kind))).go();
}
