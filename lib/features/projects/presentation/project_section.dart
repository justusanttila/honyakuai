import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/utils/platform_files.dart';
import '../../input/domain/input_style_registry.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../translation/presentation/widgets/syosetu_import_dialog.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../domain/project_library.dart';
import 'book_title_dialog.dart';
import 'project_controller.dart';

/// Whether a book's file is where the app last saw it.
final bookFileExistsProvider = FutureProvider.autoDispose.family<bool, String?>(
  (ref, path) => ProjectLibrary.fileExists(path),
);

/// The Syosetu novel a book was imported from, or `null`.
final syosetuNovelOfBookProvider = FutureProvider.autoDispose
    .family<SyosetuNovelRef?, String?>((ref, path) => syosetuNovelOfFile(path));

/// The open project and its books.
///
/// A project is one series with its own glossary. Picking a book opens it
/// on both tabs, so every book of the project can be translated further,
/// reviewed and edited. Projects and books can't be switched while a
/// translation runs, because the run writes to the open project's glossary.
class ProjectSection extends ConsumerWidget {
  const ProjectSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider).valueOrNull ?? const [];
    final currentId = ref.watch(currentProjectIdProvider);
    final busy = ref.watch(isTranslatingProvider);
    final books = currentId == null
        ? const <Book>[]
        : ref.watch(projectBooksProvider(currentId)).valueOrNull ?? const [];
    final openBookId = ref.watch(currentBookIdProvider);
    final current = projects.where((p) => p.id == currentId).firstOrNull;
    final controller = ref.read(projectControllerProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.folder_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButton<int>(
                key: const Key('project-dropdown'),
                isExpanded: true,
                value: current?.id,
                hint: const Text('Project'),
                items: [
                  for (final project in projects)
                    DropdownMenuItem(
                      value: project.id,
                      child: Text(
                        project.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (id) {
                        if (id != null && id != currentId) {
                          controller.select(id);
                        }
                      },
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Project options',
              enabled: !busy,
              onSelected: (action) async {
                switch (action) {
                  case 'new':
                    final name = await _askName(
                      context,
                      title: 'New project',
                      hint: 'The series name',
                    );
                    if (name != null) await controller.create(name);
                  case 'rename':
                    if (current == null) return;
                    final name = await _askName(
                      context,
                      title: 'Rename project',
                      initial: current.name,
                    );
                    if (name != null) {
                      await controller.rename(current.id, name);
                    }
                  case 'delete':
                    if (current == null) return;
                    final ok = await _confirm(
                      context,
                      title: 'Delete "${current.name}"?',
                      message:
                          'This deletes the project\'s glossary and the '
                          'stored translations of its ${books.length} '
                          'book(s). The book files themselves stay.',
                    );
                    if (ok) await controller.deleteProject(current.id);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'new', child: Text('New project…')),
                PopupMenuItem(
                  value: 'rename',
                  enabled: current != null,
                  child: const Text('Rename…'),
                ),
                PopupMenuItem(
                  value: 'delete',
                  enabled: current != null && projects.length > 1,
                  child: const Text('Delete project…'),
                ),
              ],
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 36, bottom: 4),
          child: Text(
            'Each project has its own glossary, shared by its books.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        if (books.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No books in this project yet. Add the first one below.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final book in books)
            _BookTile(
              book: book,
              open: book.id == openBookId,
              busy: busy,
              otherProjects: [
                for (final p in projects)
                  if (p.id != currentId) p,
              ],
            ),
      ],
    );
  }
}

class _BookTile extends ConsumerWidget {
  const _BookTile({
    required this.book,
    required this.open,
    required this.busy,
    required this.otherProjects,
  });

  final Book book;
  final bool open;
  final bool busy;
  final List<Project> otherProjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(projectControllerProvider);
    final exists =
        book.epubPath != null &&
        (ref.watch(bookFileExistsProvider(book.epubPath)).valueOrNull ?? true);
    final translated = book.translatedTitle ?? '';
    final hasTranslated = translated.isNotEmpty;
    final theme = Theme.of(context);
    final novel = book.inputStyle == 'syosetu_html' && exists
        ? ref.watch(syosetuNovelOfBookProvider(book.epubPath)).valueOrNull
        : null;

    return ListTile(
      dense: true,
      selected: open,
      selectedTileColor: theme.colorScheme.secondaryContainer.withValues(
        alpha: 0.5,
      ),
      leading: Icon(open ? Icons.menu_book : Icons.book_outlined),
      // The whole title wraps: web novel titles are often a sentence long.
      title: Text(
        hasTranslated ? translated : book.title,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasTranslated && translated != book.title) Text(book.title),
          Text(
            exists
                ? book.epubPath!
                : book.epubPath == null
                ? 'File not located. The translation can still be reviewed.'
                : 'File not found: ${book.epubPath}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: exists ? null : TextStyle(color: theme.colorScheme.error),
          ),
        ],
      ),
      onTap: busy || open ? null : () => controller.openBook(book),
      trailing: PopupMenuButton<Object>(
        tooltip: 'Book options',
        enabled: !busy,
        onSelected: (action) async {
          if (action is Project) {
            await controller.moveBook(book, action.id);
          } else if (action == 'title') {
            await editBookTitle(context, ref, book);
          } else if (action == 'locate') {
            await _locate(context, ref);
          } else if (action == 'more' && novel != null) {
            if (!open) await controller.openBook(book);
            if (!context.mounted) return;
            await showSyosetuImportDialog(
              context,
              initialInput: novel.toString(),
            );
          } else if (action == 'delete') {
            final ok = await _confirm(
              context,
              title: 'Delete "${book.title}"?',
              message:
                  'This deletes the stored text, translation and chat of '
                  'this book. The project\'s glossary and the file itself '
                  'stay.',
            );
            if (!ok) return;
            await controller.deleteBook(book);
            ref.invalidate(translatedChaptersProvider(book.id));
            ref.invalidate(translatedBatchesProvider(book.id));
          }
        },
        itemBuilder: (context) => [
          if (novel != null)
            const PopupMenuItem(
              value: 'more',
              child: Text('Load more episodes…'),
            ),
          const PopupMenuItem(value: 'title', child: Text('Edit title…')),
          const PopupMenuItem(value: 'locate', child: Text('Locate file…')),
          for (final project in otherProjects)
            PopupMenuItem(
              value: project,
              child: Text('Move to "${project.name}"'),
            ),
          const PopupMenuItem(
            value: 'delete',
            child: Text('Delete book data…'),
          ),
        ],
      ),
    );
  }

  Future<void> _locate(BuildContext context, WidgetRef ref) async {
    final String? path;
    try {
      path = await pickFileWithExtensions([
        for (final parser in InputStyleRegistry.all)
          for (final e in parser.supportedExtensions) e.replaceAll('.', ''),
      ], keepIn: 'books');
    } on WrongFileTypeException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    if (path == null) return;
    try {
      await ref.read(projectControllerProvider).locate(book, path);
      ref.invalidate(bookFileExistsProvider);
    } on ArgumentError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${e.message}')));
      }
    }
  }
}

Future<String?> _askName(
  BuildContext context, {
  required String title,
  String? initial,
  String? hint,
}) async {
  final controller = TextEditingController(text: initial);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const Key('project-name-field'),
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(labelText: 'Name', hintText: hint),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete', style: TextStyle(color: Colors.red)),
        ),
      ],
    ),
  );
  return ok ?? false;
}
