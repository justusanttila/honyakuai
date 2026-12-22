import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/ai_sessions_table.dart';

part 'ai_sessions_dao.g.dart';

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

  /// Closes any active session of [kind] for [bookId] and starts a new one.
  Future<int> startSession(
    String bookId,
    String kind, {
    String messages = '[]',
    String state = '{}',
  }) {
    return transaction(() async {
      await (update(aiSessions)
            ..where((s) => s.bookId.equals(bookId) & s.kind.equals(kind)))
          .write(const AiSessionsCompanion(active: Value(false)));
      return into(aiSessions).insert(
        AiSessionsCompanion.insert(
          bookId: bookId,
          kind: kind,
          messages: Value(messages),
          state: Value(state),
          updatedAt: DateTime.now(),
        ),
      );
    });
  }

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
  Future<void> deleteSessions(String bookId, String kind) =>
      (delete(
        aiSessions,
      )..where((s) => s.bookId.equals(bookId) & s.kind.equals(kind))).go();
}
