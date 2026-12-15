import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../database/app_database.dart';
import '../utils/book_id.dart';
import 'database_provider.dart';
import 'settings_provider.dart';

/// The open project. Null only for the moment before the app has looked
/// its projects up.
final currentProjectIdProvider = StateProvider<int?>((ref) => null);

final projectsProvider = StreamProvider<List<Project>>(
  (ref) => ref.watch(databaseProvider).projectsDao.watchProjects(),
);

/// The books of a project, oldest first.
final projectBooksProvider = StreamProvider.family<List<Book>, int>(
  (ref, projectId) =>
      ref.watch(databaseProvider).booksDao.watchProjectBooks(projectId),
);

/// The open book's id, or null when no book is open.
final currentBookIdProvider = Provider<String?>((ref) {
  final path = ref.watch(epubPathProvider);
  return path == null ? null : bookIdForPath(path);
});

/// The open book as stored, or null when none is open or it has not been
/// stored yet.
final currentBookProvider = StreamProvider<Book?>((ref) {
  final id = ref.watch(currentBookIdProvider);
  if (id == null) return Stream.value(null);
  return ref.watch(databaseProvider).booksDao.watchBook(id);
});
