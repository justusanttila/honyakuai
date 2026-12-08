import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/project_provider.dart';
import '../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../projects/presentation/project_controller.dart';
import '../../../core/providers/database_provider.dart';
import '../../reader/presentation/reader_providers.dart';
import '../../settings/presentation/screens/settings_screen.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../../translation/presentation/widgets/find_novel_icon.dart';
import '../../translation/presentation/widgets/novel_search_page.dart';
import '../../translation/presentation/widgets/paused_queue_bar.dart';
import '../../translation/presentation/widgets/syosetu_import_dialog.dart';
import '../../translation/presentation/widgets/translation_queue_panel.dart';
import '../../translation/presentation/widgets/web_novel_imports_list.dart';
import '../domain/book_details_service.dart';
import '../domain/book_download.dart';
import '../domain/library_order.dart';
import '../domain/shelves.dart';
import 'book_cover.dart';
import 'book_navigation.dart';
import 'book_providers.dart';
import 'book_screen.dart';
import 'library_layout.dart';
import 'shelves_ui.dart';

/// The app's home: every series with its books and how far each is
/// translated, ordered by recent reading or by title (see
/// [librarySortProvider]), the book read last at the top, and the ways to
/// add books. A row of shelves ([ShelfBar]) narrows it to one shelf.
///
/// A wide window ([librarySplits]) keeps the list on the left and shows the
/// open book's page, or Find a novel, on the right ([libraryPaneProvider]).
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  @override
  void dispose() {
    LibrarySplit.active = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final split = librarySplits(size);
    LibrarySplit.active = split;
    final pane = ref.watch(libraryPaneProvider);
    if (!split && pane != null) _unsplit(pane);

    final appBar = AppBar(
      title: const Text('Library'),
      actions: [
        const _SortButton(),
        const _QueueButton(),
        IconButton(
          icon: const Icon(Icons.settings_outlined),
          tooltip: 'Settings',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          ),
        ),
      ],
    );
    final list = SafeArea(
      top: false,
      child: Column(
        children: [
          const PausedQueueBar(),
          Expanded(child: _list(context, ref, narrow: size.width < 600)),
        ],
      ),
    );
    if (!split) return Scaffold(appBar: appBar, body: list);

    final listWidth = (size.width * 0.36).clamp(360.0, 460.0);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: listWidth,
            child: Scaffold(appBar: appBar, body: list),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _Pane(pane: pane)),
        ],
      ),
    );
  }

  /// The window got too narrow to show the book beside the list: it opens
  /// as a page of its own, as it would have from a narrow window.
  void _unsplit(LibraryPane pane) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(libraryPaneProvider) != pane) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
      ref.read(libraryPaneProvider.notifier).state = null;
      switch (pane) {
        case BookPane(:final bookId):
          BookRoutes.pushPage(Navigator.of(context), bookId);
        case FindNovelPane():
          showNovelSearch(context);
      }
    });
  }

  Widget _list(BuildContext context, WidgetRef ref, {required bool narrow}) {
    final projects = ref.watch(projectsProvider).valueOrNull ?? const [];
    final books = ref.watch(allBooksProvider).valueOrNull ?? const [];
    final byProject = <int?, List<Book>>{};
    for (final book in books) {
      byProject.putIfAbsent(book.projectId, () => []).add(book);
    }
    final sort = ref.watch(librarySortProvider);
    final lastRead = ref.watch(lastReadProvider);
    final shelf = ref.watch(shownShelfProvider);
    final ordered = seriesOnShelf(
      orderSeries(projects, byProject, sort, lastRead),
      shelf,
      ref.watch(seriesByShelfProvider).valueOrNull ?? const {},
    );
    final last = lastReadBook(books, lastRead);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: EdgeInsets.fromLTRB(narrow ? 8 : 16, 8, narrow ? 8 : 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const Key('library-import'),
                    onPressed: () => showImportDialog(context),
                    icon: const Icon(Icons.download),
                    label: const Text('Import'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('find-novel-button'),
                    onPressed: () => findAndImportNovel(context),
                    icon: const FindNovelIcon(),
                    label: const Text('Find a novel'),
                  ),
                ],
              ),
            ),
            const WebNovelImportsList(),
            const SizedBox(height: 8),
            if (last != null) _LastRead(book: last),
            if (books.isNotEmpty) ...[
              const SizedBox(height: 4),
              const ShelfBar(),
              const SizedBox(height: 4),
            ],
            if (shelf != null &&
                !ordered.any((p) => byProject[p.id]?.isNotEmpty ?? false))
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Nothing on "${shelf.name}" yet. Put a book or '
                  'series on it with Shelves… in its menu.',
                  textAlign: TextAlign.center,
                ),
              ),
            if (books.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No books yet. Import a web novel by its link, '
                  'find one by describing it, or add a book file.',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final project in ordered)
              if (byProject[project.id]?.isNotEmpty ?? false)
                _SeriesCard(
                  project: project,
                  books: byProject[project.id]!,
                  canDelete: projects.length > 1,
                ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _newSeries(context, ref),
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('New series'),
                ),
              ),
            ),
            for (final project in ordered)
              if (!(byProject[project.id]?.isNotEmpty ?? false))
                _SeriesCard(
                  project: project,
                  books: const [],
                  canDelete: projects.length > 1,
                ),
          ],
        ),
      ),
    );
  }

  Future<void> _newSeries(BuildContext context, WidgetRef ref) async {
    final name = await askName(
      context,
      title: 'New series',
      hint: 'The series name',
    );
    if (name != null) await ref.read(projectControllerProvider).create(name);
  }
}

/// The right side of the split library: the open book's page, Find a
/// novel, or a word on what goes there.
class _Pane extends ConsumerWidget {
  const _Pane({required this.pane});

  final LibraryPane? pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(allBooksProvider).valueOrNull;
    final pane = this.pane;
    return switch (pane) {
      BookPane(:final bookId)
          when books == null || books.any((b) => b.id == bookId) =>
        BookScreen(key: ValueKey('pane-$bookId'), bookId: bookId, inPane: true),
      FindNovelPane() => const NovelSearchPage(key: Key('pane-find-novel')),
      _ => const _EmptyPane(),
    };
  }
}

class _EmptyPane extends StatelessWidget {
  const _EmptyPane();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      key: const Key('library-empty-pane'),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 48,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              'Choose a book to see it here.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The book opened last, to go back to it in one tap.
class _LastRead extends ConsumerWidget {
  const _LastRead({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).valueOrNull?[book.id];
    final position = ref.watch(readerPositionProvider(book.id));
    final translated = counts?.translated ?? 0;
    final canRead = book.readAsIs ? (counts?.stored ?? 0) > 0 : translated > 0;
    return Card(
      key: const Key('library-last-read'),
      color: theme.colorScheme.secondaryContainer,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => BookRoutes.openPage(context, book.id),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              BookCover(book: book, width: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      position == null ? 'Opened last' : 'Reading',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      book.shownTitle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FilledButton.icon(
                          onPressed: book.downloadState != null
                              // Only in the cloud: its page downloads it.
                              ? () => BookRoutes.openPage(context, book.id)
                              : canRead
                              ? () => BookRoutes.openReader(context, book.id)
                              : null,
                          icon: const Icon(
                            Icons.chrome_reader_mode_outlined,
                            size: 18,
                          ),
                          label: Text(
                            position == null
                                ? 'Start reading'
                                : 'Continue reading',
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One series: its name, its glossary, and its books.
class _SeriesCard extends ConsumerWidget {
  const _SeriesCard({
    required this.project,
    required this.books,
    required this.canDelete,
  });

  final Project project;
  final List<Book> books;
  final bool canDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final runningProject = ref.watch(
      activeRunProvider.select((run) => run?.projectId),
    );
    final controller = ref.read(projectControllerProvider);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    // Books in reading order within the series: the order they were added.
    final sorted = [...books]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final menu = PopupMenuButton<String>(
      tooltip: 'Series options',
      onSelected: (action) async {
        switch (action) {
          case 'shelves':
            await showShelvesDialog(
              context,
              ref,
              projectId: project.id,
              title: seriesShownName(project, sorted),
            );
          case 'glossary':
            await controller.select(project.id);
            if (!context.mounted) return;
            await showDialog<void>(
              context: context,
              builder: (_) => const GlossaryEditorDialog(),
            );
          case 'title':
            // A series of one book is that book: renaming it renames the
            // book, and the series follows.
            final book = sorted.single;
            await editBookTitle(context, ref, book);
            final updated = await ref
                .read(databaseProvider)
                .booksDao
                .getBook(book.id);
            if (updated != null) {
              await controller.rename(project.id, updated.shownTitle);
            }
          case 'rename':
            final name = await askName(
              context,
              title: 'Rename series',
              initial: project.name,
            );
            if (name != null) {
              await controller.rename(project.id, name);
            }
          case 'delete':
            final ok = await confirmDelete(
              context,
              title: 'Delete "${project.name}"?',
              message:
                  'This deletes the series\' glossary and the '
                  'stored translations of its ${books.length} '
                  'book(s). The book files themselves stay.',
            );
            if (ok) await controller.deleteProject(project.id);
          case 'split':
            final ok = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Give each book its own series?'),
                content: Text(
                  'Each of the ${books.length} books gets a series of its '
                  'own, named after it, with a copy of this series\' '
                  'glossary. Use this when the series holds different '
                  'stories rather than volumes of one.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('Split'),
                  ),
                ],
              ),
            );
            if (ok == true) await controller.splitSeries(project.id);
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          key: Key('series-shelves'),
          value: 'shelves',
          child: Text('Shelves…'),
        ),
        const PopupMenuItem(value: 'glossary', child: Text('Glossary…')),
        if (sorted.length == 1)
          const PopupMenuItem(value: 'title', child: Text('Edit title…'))
        else
          const PopupMenuItem(value: 'rename', child: Text('Rename series…')),
        if (books.length > 1)
          PopupMenuItem(
            value: 'split',
            enabled: project.id != runningProject,
            child: const Text('Give each book its own series…'),
          ),
        PopupMenuItem(
          value: 'delete',
          enabled: canDelete && project.id != runningProject,
          child: const Text('Delete series…'),
        ),
      ],
    );
    // A series of one book is that book: no heading of its own.
    if (sorted.length == 1) {
      return Card(
        key: ValueKey('series-${project.id}'),
        margin: EdgeInsets.symmetric(vertical: 6, horizontal: narrow ? 0 : 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _BookRow(book: sorted.single, trailing: menu),
        ),
      );
    }
    return Card(
      key: ValueKey('series-${project.id}'),
      margin: EdgeInsets.symmetric(vertical: 6, horizontal: narrow ? 0 : 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 12),
                Icon(
                  Icons.collections_bookmark_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    project.name,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                menu,
              ],
            ),
            if (sorted.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'No books in this series yet.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            for (final book in sorted) _BookRow(book: book),
          ],
        ),
      ),
    );
  }
}

/// A book in the library: its cover, title and how far it is translated.
class _BookRow extends ConsumerWidget {
  const _BookRow({required this.book, this.trailing});

  final Book book;

  /// The series menu, for a series of this one book.
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).valueOrNull?[book.id];
    final running =
        ref.watch(activeRunProvider.select((run) => run?.bookId)) == book.id;
    final translated = counts?.translated ?? 0;
    final stored = counts?.stored;
    final total = book.totalChapters ?? stored;
    final inCloud = book.downloadState != null;
    final asIs = book.readAsIs;
    final parts = <String>[
      if (inCloud)
        book.downloadState == BookDownload.downloading
            ? 'Downloading…'
            : 'In the cloud: opening it downloads it'
      else ...[
        if (asIs) 'Read as is',
        if (asIs && total != null) '$total chapters',
        if (!asIs && total != null) '$translated of $total translated',
        if (stored != null && book.totalChapters != null && stored < total!)
          '$stored loaded',
        if (counts == null && total == null) 'Not opened yet',
      ],
    ];
    // The book shown beside the list in a split library.
    final selected =
        LibrarySplit.active &&
        ref.watch(libraryPaneProvider) == BookPane(book.id);
    return InkWell(
      key: ValueKey('library-book-${book.id}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => BookRoutes.openPage(context, book.id),
      child: Ink(
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
              : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 8, trailing == null ? 12 : 0, 8),
          child: Row(
            children: [
              BookCover(book: book, width: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(book.shownTitle, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (inCloud) ...[
                          Icon(
                            Icons.cloud_outlined,
                            key: ValueKey('library-book-cloud-${book.id}'),
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (running) ...[
                          const SizedBox.square(
                            dimension: 12,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            parts.join(' · '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (!inCloud && !asIs && total != null && total > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          minHeight: 3,
                          value: (translated / total).clamp(0.0, 1.0),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks how the library is ordered: recently read or by title.
class _SortButton extends ConsumerWidget {
  const _SortButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(librarySortProvider);
    return PopupMenuButton<LibrarySort>(
      key: const Key('library-sort'),
      tooltip: 'Sort: ${sort.label}',
      icon: const Icon(Icons.sort),
      initialValue: sort,
      onSelected: ref.read(librarySortProvider.notifier).set,
      itemBuilder: (context) => [
        for (final option in LibrarySort.values)
          CheckedPopupMenuItem(
            key: Key('library-sort-${option.name}'),
            value: option,
            checked: option == sort,
            child: Text(option.label),
          ),
      ],
    );
  }
}

/// Opens the translation queue; shows how many books wait in it.
class _QueueButton extends ConsumerWidget {
  const _QueueButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(
      translationQueueProvider.select((q) => q.waiting.length),
    );
    return IconButton(
      tooltip: 'Translation queue',
      isSelected: ref.watch(queueDockedProvider),
      icon: Badge(
        isLabelVisible: waiting > 0,
        label: Text('$waiting'),
        child: const Icon(Icons.queue_outlined),
      ),
      onPressed: () => showTranslationQueue(context),
    );
  }
}

/// Asks for a name, such as a series'.
Future<String?> askName(
  BuildContext context, {
  required String title,
  String? initial,
  String? hint,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (context) =>
        _NameDialog(title: title, initial: initial, hint: hint),
  );
  final trimmed = name?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, this.initial, this.hint});

  final String title;
  final String? initial;
  final String? hint;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('project-name-field'),
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Name',
          hintText: widget.hint,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
