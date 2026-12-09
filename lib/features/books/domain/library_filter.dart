import '../../../core/database/app_database.dart';

/// The books of [byProject] that a library search for [query] keeps: every
/// book of a series whose name holds it, and elsewhere the books whose
/// title, original or translated, holds it. Case doesn't matter. Series
/// left with no book drop out.
Map<int?, List<Book>> filterLibrary(
  List<Project> projects,
  Map<int?, List<Book>> byProject,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return byProject;
  bool holds(String? text) => text?.toLowerCase().contains(q) ?? false;
  final named = {
    for (final project in projects)
      if (holds(project.name)) project.id,
  };
  final kept = <int?, List<Book>>{};
  byProject.forEach((projectId, books) {
    final matching = named.contains(projectId)
        ? books
        : [
            for (final book in books)
              if (holds(book.title) || holds(book.translatedTitle)) book,
          ];
    if (matching.isNotEmpty) kept[projectId] = matching;
  });
  return kept;
}
