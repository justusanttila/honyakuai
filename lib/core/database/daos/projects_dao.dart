import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables/books_table.dart';
import '../tables/glossary_table.dart';
import '../tables/projects_table.dart';

part 'projects_dao.g.dart';

@DriftAccessor(tables: [Projects, Books, GlossaryEntries])
class ProjectsDao extends DatabaseAccessor<AppDatabase>
    with _$ProjectsDaoMixin {
  ProjectsDao(super.db);

  /// What the project made for a new install, or for the books from before
  /// projects existed, is called.
  static const firstProjectName = 'My books';

  Future<List<Project>> getProjects() =>
      (select(projects)..orderBy([(p) => OrderingTerm.asc(p.id)])).get();

  Stream<List<Project>> watchProjects() =>
      (select(projects)..orderBy([(p) => OrderingTerm.asc(p.id)])).watch();

  Future<Project?> getProject(int id) =>
      (select(projects)..where((p) => p.id.equals(id))).getSingleOrNull();

  Future<int> createProject(String name) => into(
    projects,
  ).insert(ProjectsCompanion.insert(name: name, createdAt: DateTime.now()));

  Future<void> renameProject(int id, String name) => (update(
    projects,
  )..where((p) => p.id.equals(id))).write(ProjectsCompanion(name: Value(name)));

  /// Sets what the series' translations do with honorifics (`Honorifics`
  /// by name); null goes by the choice in Settings.
  Future<void> setHonorifics(int id, String? honorifics) =>
      (update(projects)..where((p) => p.id.equals(id))).write(
        ProjectsCompanion(honorifics: Value(honorifics)),
      );

  /// Makes sure there is a project to work in and that no book or glossary
  /// entry is left outside one. Returns the first project's id.
  ///
  /// The books from before projects existed go into the first one together;
  /// later, a book left outside gets one of its own ([adoptLeftBooks]).
  Future<int> ensureProject() async {
    final existing = await getProjects();
    final id = existing.isEmpty
        ? await createProject(firstProjectName)
        : existing.first.id;
    if (existing.isEmpty) {
      await (update(books)..where((b) => b.projectId.isNull())).write(
        BooksCompanion(projectId: Value(id)),
      );
    } else {
      await adoptLeftBooks();
    }
    await (update(glossaryEntries)
          ..where((g) => g.projectId.isNull() & g.isSystem.equals(false)))
        .write(GlossaryEntriesCompanion(projectId: Value(id)));
    return id;
  }

  /// Gives every book without a series one of its own, named after it. A
  /// book is left without one when its series was deleted on another
  /// device while this one kept the book; the library lists books by
  /// series, so it would not show at all.
  Future<void> adoptLeftBooks() => transaction(() async {
    final left = await (select(
      books,
    )..where((b) => b.projectId.isNull())).get();
    for (final book in left) {
      final english = book.translatedTitle?.trim() ?? '';
      final id = await createProject(english.isEmpty ? book.title : english);
      await (update(books)..where((b) => b.id.equals(book.id))).write(
        BooksCompanion(projectId: Value(id)),
      );
    }
  });

  /// Removes the project row, its glossary and how its names are said. The caller deletes the
  /// project's books first.
  Future<void> deleteProject(int id) async {
    await customStatement('DELETE FROM shelf_series WHERE project_id = ?', [
      id,
    ]);
    await customStatement('DELETE FROM word_readings WHERE project_id = ?', [
      id,
    ]);
    await customStatement('DELETE FROM voice_readings WHERE project_id = ?', [
      id,
    ]);
    await (delete(glossaryEntries)..where((g) => g.projectId.equals(id))).go();
    await (delete(projects)..where((p) => p.id.equals(id))).go();
  }
}
