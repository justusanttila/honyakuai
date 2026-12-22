import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';

/// Every shelf, in the library's order.
final shelvesProvider = StreamProvider<List<Shelf>>(
  (ref) => ref.watch(databaseProvider).shelvesDao.watchShelves(),
);

/// The series on each shelf, by shelf id.
final seriesByShelfProvider = StreamProvider<Map<int, Set<int>>>(
  (ref) => ref.watch(databaseProvider).shelvesDao.watchSeriesByShelf(),
);

/// Shelf names offered when making a shelf, before the user has any.
const suggestedShelfNames = ['Reading', 'To read', 'Finished'];

/// The shelf the library shows, or null for everything. Kept in prefs as
/// `library_shelf`.
class LibraryShelfNotifier extends StateNotifier<int?> {
  LibraryShelfNotifier(this._prefs) : super(_prefs.getInt(key));

  final SharedPreferences _prefs;

  static const key = 'library_shelf';

  void show(int? shelfId) {
    state = shelfId;
    if (shelfId == null) {
      _prefs.remove(key);
    } else {
      _prefs.setInt(key, shelfId);
    }
  }
}

final libraryShelfProvider = StateNotifierProvider<LibraryShelfNotifier, int?>(
  (ref) => LibraryShelfNotifier(ref.watch(sharedPreferencesProvider)),
);

/// The shelf the library shows, when it still exists.
final shownShelfProvider = Provider<Shelf?>((ref) {
  final id = ref.watch(libraryShelfProvider);
  if (id == null) return null;
  final shelves = ref.watch(shelvesProvider).value ?? const [];
  return shelves.where((s) => s.id == id).firstOrNull;
});

/// The series of [series] that [shelf] holds, in the same order; all of them
/// when [shelf] is null.
List<Project> seriesOnShelf(
  List<Project> series,
  Shelf? shelf,
  Map<int, Set<int>> byShelf,
) {
  if (shelf == null) return series;
  final on = byShelf[shelf.id] ?? const <int>{};
  return [
    for (final s in series)
      if (on.contains(s.id)) s,
  ];
}

/// One section of a library grouped by shelf: the series on [shelf], or
/// those on no shelf when it is null.
typedef ShelfSection = ({Shelf? shelf, List<Project> series});

/// [series] under their shelves, in the shelves' order, those on no shelf
/// last. A series on two shelves is in both sections; a shelf with none of
/// [series] has no section.
List<ShelfSection> shelfSections(
  List<Project> series,
  List<Shelf> shelves,
  Map<int, Set<int>> byShelf,
) {
  final shelved = {for (final shelf in shelves) ...?byShelf[shelf.id]};
  return [
    for (final shelf in shelves)
      (shelf: shelf, series: seriesOnShelf(series, shelf, byShelf)),
    (
      shelf: null,
      series: [
        for (final s in series)
          if (!shelved.contains(s.id)) s,
      ],
    ),
  ].where((section) => section.series.isNotEmpty).toList();
}

/// The shelves folded shut in a library grouped by shelf, by id; 0 stands
/// for the books on no shelf. Kept in prefs as `library_folded_shelves`.
class FoldedShelvesNotifier extends StateNotifier<Set<int>> {
  FoldedShelvesNotifier(this._prefs)
    : super({
        for (final id in _prefs.getStringList(key) ?? const <String>[])
          ?int.tryParse(id),
      });

  final SharedPreferences _prefs;

  static const key = 'library_folded_shelves';

  void toggle(int id) {
    state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
    _prefs.setStringList(key, [for (final id in state) '$id']);
  }
}

final foldedShelvesProvider =
    StateNotifierProvider<FoldedShelvesNotifier, Set<int>>(
      (ref) => FoldedShelvesNotifier(ref.watch(sharedPreferencesProvider)),
    );
