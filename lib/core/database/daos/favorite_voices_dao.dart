import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/favorite_voices_table.dart';

part 'favorite_voices_dao.g.dart';

/// The voices that come first in the lists.
@DriftAccessor(tables: [FavoriteVoices])
class FavoriteVoicesDao extends DatabaseAccessor<AppDatabase>
    with _$FavoriteVoicesDaoMixin {
  FavoriteVoicesDao(super.db);

  Stream<Set<String>> watchAll() => select(
    favoriteVoices,
  ).watch().map((rows) => {for (final row in rows) row.voice});

  Future<void> add(String voice) => into(favoriteVoices).insert(
    FavoriteVoicesCompanion.insert(voice: voice, addedAt: DateTime.now()),
    onConflict: DoNothing(),
  );

  Future<void> remove(String voice) =>
      (delete(favoriteVoices)..where((f) => f.voice.equals(voice))).go();
}
