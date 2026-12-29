import 'package:drift/drift.dart';
import 'package:read_aloud/read_aloud.dart' show WordReadings;

import '../app_database.dart';
import '../tables/common_readings_table.dart';
import '../tables/word_readings_table.dart';

part 'word_readings_dao.g.dart';

/// How words are said aloud, in each series and in every book.
@DriftAccessor(tables: [WordReadingEntries, CommonReadings])
class WordReadingsDao extends DatabaseAccessor<AppDatabase>
    with _$WordReadingsDaoMixin {
  WordReadingsDao(super.db);

  SimpleSelectStatement<$WordReadingEntriesTable, WordReadingData> _of(
    int projectId,
  ) => select(wordReadingEntries)
    ..where((r) => r.projectId.equals(projectId))
    ..orderBy([(r) => OrderingTerm.asc(r.word.lower())]);

  Future<List<WordReadingData>> ofSeries(int projectId) => _of(projectId).get();

  Stream<List<WordReadingData>> watchSeries(int projectId) =>
      _of(projectId).watch();

  /// Saves what the AI said of some words of the series. What the user wrote
  /// meanwhile stays.
  Future<void> learn(int projectId, Map<String, String> symbols) =>
      transaction(() async {
        final known = await _byKey(projectId);
        for (final MapEntry(key: word, value: symbols) in symbols.entries) {
          final before = known[WordReadings.keyOf(word)];
          if (before?.respelling != null) continue;
          await _save(projectId, before, word, symbols, null);
        }
      });

  /// Saves how the user wants [word] said.
  Future<void> correct(
    int projectId,
    String word, {
    required String symbols,
    required String respelling,
  }) => transaction(() async {
    final before = (await _byKey(projectId))[WordReadings.keyOf(word)];
    await _save(projectId, before, word, symbols, respelling);
  });

  Future<void> remove(int id) =>
      (delete(wordReadingEntries)..where((r) => r.id.equals(id))).go();

  SimpleSelectStatement<$CommonReadingsTable, CommonReadingData> get _common =>
      select(commonReadings)
        ..orderBy([(r) => OrderingTerm.asc(r.word.lower())]);

  /// Those for every book.
  Future<List<CommonReadingData>> common() => _common.get();

  Stream<List<CommonReadingData>> watchCommon() => _common.watch();

  Future<void> correctCommon(String word, String respelling) =>
      transaction(() async {
        final key = WordReadings.keyOf(word);
        final before = (await common())
            .where((reading) => WordReadings.keyOf(reading.word) == key)
            .firstOrNull;
        if (before == null) {
          await into(commonReadings).insert(
            CommonReadingsCompanion.insert(
              word: word,
              respelling: respelling,
              updatedAt: DateTime.now(),
            ),
          );
          return;
        }
        await (update(
          commonReadings,
        )..where((r) => r.id.equals(before.id))).write(
          CommonReadingsCompanion(
            respelling: Value(respelling),
            updatedAt: Value(DateTime.now()),
          ),
        );
      });

  Future<void> removeCommon(int id) =>
      (delete(commonReadings)..where((r) => r.id.equals(id))).go();

  /// Gives series [into] the readings of [from] that it lacks.
  Future<void> copy({required int from, required int into}) =>
      transaction(() async {
        final known = await _byKey(into);
        for (final reading in await ofSeries(from)) {
          if (known.containsKey(WordReadings.keyOf(reading.word))) continue;
          await _save(
            into,
            null,
            reading.word,
            reading.symbols,
            reading.respelling,
          );
        }
      });

  Future<Map<String, WordReadingData>> _byKey(int projectId) async => {
    for (final reading in await ofSeries(projectId))
      WordReadings.keyOf(reading.word): reading,
  };

  Future<void> _save(
    int projectId,
    WordReadingData? before,
    String word,
    String symbols,
    String? respelling,
  ) async {
    if (before == null) {
      await into(wordReadingEntries).insert(
        WordReadingEntriesCompanion.insert(
          projectId: projectId,
          word: word,
          symbols: symbols,
          respelling: Value(respelling),
          updatedAt: DateTime.now(),
        ),
      );
      return;
    }
    await (update(
      wordReadingEntries,
    )..where((r) => r.id.equals(before.id))).write(
      WordReadingEntriesCompanion(
        symbols: Value(symbols),
        respelling: Value(respelling),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
