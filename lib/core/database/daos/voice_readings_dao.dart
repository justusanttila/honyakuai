import 'package:drift/drift.dart';
import 'package:read_aloud/read_aloud.dart' show WordReadings;

import '../app_database.dart';
import '../tables/voice_readings_table.dart';

part 'voice_readings_dao.g.dart';

/// How words are said by the voices that have words of their own.
@DriftAccessor(tables: [VoiceReadings])
class VoiceReadingsDao extends DatabaseAccessor<AppDatabase>
    with _$VoiceReadingsDaoMixin {
  VoiceReadingsDao(super.db);

  /// Those of [voice] for the series [projectId], or for every book when it
  /// is null.
  SimpleSelectStatement<$VoiceReadingsTable, VoiceReadingData> _of(
    String voice,
    int? projectId,
  ) => select(voiceReadings)
    ..where(
      (r) =>
          r.voice.equals(voice) &
          (projectId == null
              ? r.everywhere.equals(true)
              : r.everywhere.equals(false) & r.projectId.equals(projectId)),
    )
    ..orderBy([(r) => OrderingTerm.asc(r.word.lower())]);

  Future<List<VoiceReadingData>> of(String voice, int? projectId) =>
      _of(voice, projectId).get();

  Stream<List<VoiceReadingData>> watch(String voice, int? projectId) =>
      _of(voice, projectId).watch();

  /// Saves how [voice] is to say [word] in the series [projectId], or in every
  /// book when it is null.
  Future<void> save(
    String voice,
    int? projectId,
    String word,
    String respelling,
  ) => transaction(() async {
    final key = WordReadings.keyOf(word);
    final before = (await of(
      voice,
      projectId,
    )).where((saved) => WordReadings.keyOf(saved.word) == key).firstOrNull;
    if (before == null) {
      await into(voiceReadings).insert(
        VoiceReadingsCompanion.insert(
          voice: voice,
          projectId: Value(projectId),
          everywhere: projectId == null,
          word: word,
          respelling: respelling,
          updatedAt: DateTime.now(),
        ),
      );
      return;
    }
    await (update(voiceReadings)..where((r) => r.id.equals(before.id))).write(
      VoiceReadingsCompanion(
        respelling: Value(respelling),
        updatedAt: Value(DateTime.now()),
      ),
    );
  });

  Future<void> remove(int id) =>
      (delete(voiceReadings)..where((r) => r.id.equals(id))).go();

  /// Gives series [into] the words of [from] that it lacks.
  Future<void> copy({required int from, required int into}) =>
      transaction(() async {
        final saved = await (select(
          voiceReadings,
        )..where((r) => r.projectId.isIn([from, into]))).get();
        String keyOf(VoiceReadingData r) =>
            '${r.voice}/${WordReadings.keyOf(r.word)}';
        final known = {
          for (final r in saved)
            if (r.projectId == into) keyOf(r),
        };
        for (final r in saved) {
          if (r.projectId == from && known.add(keyOf(r))) {
            await save(r.voice, into, r.word, r.respelling);
          }
        }
      });
}
