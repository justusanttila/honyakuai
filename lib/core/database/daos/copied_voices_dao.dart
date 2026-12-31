import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/copied_voices_table.dart';

part 'copied_voices_dao.g.dart';

/// The voices copied from recordings, on any of the user's devices.
@DriftAccessor(tables: [CopiedVoices])
class CopiedVoicesDao extends DatabaseAccessor<AppDatabase>
    with _$CopiedVoicesDaoMixin {
  CopiedVoicesDao(super.db);

  /// The ids and names of those for [model], without what was heard.
  Stream<List<({String id, String name})>> watch(String model) {
    final query = selectOnly(copiedVoices)
      ..addColumns([copiedVoices.voice, copiedVoices.name])
      ..where(copiedVoices.model.equals(model))
      ..orderBy([OrderingTerm.asc(copiedVoices.id)]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          (
            id: row.read(copiedVoices.voice)!,
            name: row.read(copiedVoices.name)!,
          ),
      ],
    );
  }

  /// What was heard of [voice], or null when it isn't there any more.
  Future<Uint8List?> heardOf(String voice) => (select(
    copiedVoices,
  )..where((v) => v.voice.equals(voice))).map((v) => v.heard).getSingleOrNull();

  Future<void> add(
    String voice, {
    required String model,
    required String name,
    required Uint8List heard,
  }) => into(copiedVoices).insert(
    CopiedVoicesCompanion.insert(
      voice: voice,
      model: model,
      name: name,
      heard: heard,
      addedAt: DateTime.now(),
    ),
  );

  Future<void> remove(String voice) =>
      (delete(copiedVoices)..where((v) => v.voice.equals(voice))).go();
}
