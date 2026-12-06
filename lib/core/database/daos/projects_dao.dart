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

  Future<int> createProject(String name) => into(projects).insert(
    ProjectsCompanion.insert(name: name, createdAt: DateTime.now()),
  );

  Future<void> renameProject(int id, String name) =>
      (update(projects)..where((p) => p.id.equals(id))).write(
        ProjectsCompanion(name: Value(name)),
      );

  /// Makes sure there is a project to work in and that no book or glossary
  /// entry is left outside one. Returns the first project's id.
  Future<int> ensureProject() async {
    final existing = await getProjects();
    final id = existing.isEmpty
        ? await createProject(firstProjectName)
        : existing.first.id;
    await (update(books)..where((b) => b.projectId.isNull())).write(
      BooksCompanion(projectId: Value(id)),
    );
    await (update(glossaryEntries)
          ..where((g) => g.projectId.isNull() & g.isSystem.equals(false)))
        .write(GlossaryEntriesCompanion(projectId: Value(id)));
    return id;
  }

  /// Removes the project row and its glossary. The caller deletes the
  /// project's books first.
  Future<void> deleteProject(int id) async {
    await customStatement('DELETE FROM shelf_series WHERE project_id = ?', [
      id,
    ]);
    await (delete(glossaryEntries)..where((g) => g.projectId.equals(id))).go();
    await (delete(projects)..where((p) => p.id.equals(id))).go();
  }
}
