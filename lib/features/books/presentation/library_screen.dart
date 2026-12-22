import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../glossary/presentation/widgets/glossary_editor_dialog.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../projects/presentation/honorifics_dialog.dart';
import '../../projects/presentation/project_controller.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/utils/platform_files.dart';
import '../../../core/presentation/context_menu.dart';
import '../../../core/presentation/resizable_split.dart';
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
import '../../follow/domain/followed_novel.dart';
import '../../follow/presentation/follow_button.dart';
import '../domain/book_details_service.dart';
import '../domain/book_download.dart';
import '../domain/book_titles.dart';
import '../domain/library_filter.dart';
import '../domain/library_order.dart';
import '../domain/shelves.dart';
import 'book_cover.dart';
import 'book_details_jobs.dart';
import 'book_titles_jobs.dart';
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
  /// What the library is searched for, or null while the search field is
  /// closed. Ctrl+F opens it; Escape or its X closes it. A wide desktop
  /// window keeps the field open ([_searchStaysOpen]): there the X and
  /// Escape only empty it.
  String? _query;
  final _searchFocus = FocusNode();
  final _searchText = TextEditingController();

  @override
  void dispose() {
    LibrarySplit.active = false;
    _searchFocus.dispose();
    _searchText.dispose();
    super.dispose();
  }

  void _openSearch() {
    if (_query == null) setState(() => _query = '');
    _searchFocus.requestFocus();
  }

  void _closeSearch() {
    _searchText.clear();
    _searchFocus.unfocus();
    setState(() => _query = null);
  }

  /// Whether the search field is always in the top bar: on desktop, when
  /// the list's top bar has room for it beside its buttons.
  bool _searchStaysOpen(double width) =>
      width >= searchFieldMinWidth && !isMobilePlatform;

  /// The narrowest window whose library top bar keeps the search field
  /// open on desktop.
  static const searchFieldMinWidth = 500.0;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final split = librarySplits(size);
    LibrarySplit.active = split;
    final pane = ref.watch(libraryPaneProvider);
    if (!split && pane != null) _unsplit(pane);

    final query = _query;
    final staysOpen = _searchStaysOpen(size.width);
    final appBar = AppBar(
      title: query == null && !staysOpen
          ? const Text('Library')
          : SizedBox(
              height: 40,
              child: TextField(
                key: const Key('library-search-field'),
                controller: _searchText,
                focusNode: _searchFocus,
                autofocus: !staysOpen,
                textAlignVertical: TextAlignVertical.center,
                style: Theme.of(context).textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: 'Search the library',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: staysOpen && (query ?? '').isEmpty
                      ? null
                      : IconButton(
                          key: const Key('library-search-close'),
                          icon: const Icon(Icons.close, size: 20),
                          tooltip: staysOpen ? 'Clear search' : 'Close search',
                          onPressed: _closeSearch,
                        ),
                ),
                onChanged: (text) => setState(
                  () => _query = staysOpen && text.isEmpty ? null : text,
                ),
              ),
            ),
      actions: [
        if (query == null && !staysOpen)
          IconButton(
            key: const Key('library-search'),
            icon: const Icon(Icons.search),
            tooltip: isMobilePlatform ? 'Search' : 'Search (Ctrl+F)',
            onPressed: _openSearch,
          ),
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
    if (!split) return _shortcuts(Scaffold(appBar: appBar, body: list));

    return _shortcuts(
      Scaffold(
        body: ResizableSplit(
          lineKey: const ValueKey('library-line'),
          leftWidth:
              ref.watch(libraryListWidthProvider) ??
              defaultLibraryListWidth(size.width),
          minLeft: 320,
          maxLeft: 640,
          minRight: 560,
          onResized: ref.read(libraryListWidthProvider.notifier).set,
          left: Scaffold(appBar: appBar, body: list),
          right: _Pane(pane: pane),
        ),
      ),
    );
  }

  Widget _shortcuts(Widget child) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          _openSearch,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): _openSearch,
      if (_query != null || _searchFocus.hasFocus)
        const SingleActivator(LogicalKeyboardKey.escape): _closeSearch,
    },
    child: Focus(autofocus: true, child: child),
  );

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
    final projects = ref.watch(projectsProvider).value ?? const [];
    final books = ref.watch(allBooksProvider).value ?? const [];
    final byProject = <int?, List<Book>>{};
    for (final book in books) {
      byProject.putIfAbsent(book.projectId, () => []).add(book);
    }
    final query = _query?.trim() ?? '';
    final searching = query.isNotEmpty;
    if (searching) {
      final found = filterLibrary(projects, byProject, query);
      byProject
        ..clear()
        ..addAll(found);
    }
    final sort = ref.watch(librarySortProvider);
    final lastRead = ref.watch(lastReadProvider);
    final shelf = ref.watch(shownShelfProvider);
    final ordered = seriesOnShelf(
      orderSeries(projects, byProject, sort, lastRead),
      shelf,
      ref.watch(seriesByShelfProvider).value ?? const {},
    );
    final last = lastReadBook(books, lastRead);
    final covers = ref.watch(libraryCoversProvider);
    List<Widget> cards(List<Project> series) => covers
        ? _coverGrid(series, byProject, projects.length > 1)
        : [
            for (final project in series)
              if (byProject[project.id]?.isNotEmpty ?? false)
                _SeriesCard(
                  project: project,
                  books: byProject[project.id]!,
                  canDelete: projects.length > 1,
                ),
          ];
    final shelves = ref.watch(shelvesProvider).value ?? const <Shelf>[];
    final byShelf =
        shelf == null &&
        !searching &&
        shelves.isNotEmpty &&
        ref.watch(libraryByShelfProvider);
    final folded = ref.watch(foldedShelvesProvider);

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
                    label: const Text('Library chat'),
                  ),
                  _TranslateTitlesButton(
                    books: [
                      for (final project in ordered) ...?byProject[project.id],
                    ],
                  ),
                ],
              ),
            ),
            const _TitlesError(),
            const WebNovelImportsList(),
            const SizedBox(height: 8),
            if (last != null && !searching) _LastRead(book: last),
            if (searching && byProject.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No book or series matches "$query".',
                  textAlign: TextAlign.center,
                ),
              ),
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
                child: Text('No books yet.', textAlign: TextAlign.center),
              ),
            if (byShelf)
              for (final section in shelfSections(
                [
                  for (final project in ordered)
                    if (byProject[project.id]?.isNotEmpty ?? false) project,
                ],
                shelves,
                ref.watch(seriesByShelfProvider).value ?? const {},
              )) ...[
                _ShelfHeading(
                  key: Key('shelf-section-${section.shelf?.id ?? 0}'),
                  name: section.shelf?.name ?? 'On no shelf',
                  count: section.series.length,
                  folded: folded.contains(section.shelf?.id ?? 0),
                  onTap: () => ref
                      .read(foldedShelvesProvider.notifier)
                      .toggle(section.shelf?.id ?? 0),
                ),
                if (!folded.contains(section.shelf?.id ?? 0))
                  ...cards(section.series),
              ]
            else
              ...cards(ordered),
            if (!searching)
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
              if (!searching && !(byProject[project.id]?.isNotEmpty ?? false))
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

  /// The library as covers: books of one-book series flow together, and
  /// a series of several gets its heading over its own covers.
  List<Widget> _coverGrid(
    List<Project> ordered,
    Map<int?, List<Book>> byProject,
    bool canDelete,
  ) {
    final out = <Widget>[];
    var loose = <Widget>[];
    void flush() {
      if (loose.isEmpty) return;
      out.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: _CoverWrap(children: loose),
        ),
      );
      loose = [];
    }

    for (final project in ordered) {
      final books = byProject[project.id];
      if (books == null || books.isEmpty) continue;
      final card = _SeriesCard(
        project: project,
        books: books,
        canDelete: canDelete,
        covers: true,
      );
      if (books.length == 1) {
        loose.add(card);
      } else {
        flush();
        out.add(card);
      }
    }
    flush();
    return out;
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

/// The heading over one shelf's books when the library is grouped by
/// shelf. A tap folds the books away and brings them back.
class _ShelfHeading extends StatelessWidget {
  const _ShelfHeading({
    super.key,
    required this.name,
    required this.count,
    required this.folded,
    required this.onTap,
  });

  final String name;
  final int count;
  final bool folded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      expanded: !folded,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 8, 8),
          child: Row(
            children: [
              Icon(folded ? Icons.chevron_right : Icons.expand_more, size: 20),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                ' · $count',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Translate titles (12)": gives the books shown in their own language a
/// title the reader can read. Not there when every one of [books], those
/// the library lists now, has one.
class _TranslateTitlesButton extends ConsumerWidget {
  const _TranslateTitlesButton({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titles = ref.watch(bookTitlesProvider);
    final target = ref.watch(targetLanguageProvider);
    final missing = [
      for (final book in books)
        if (titleNeedsTranslation(book, target)) book.id,
    ];
    if (titles.busy) {
      return OutlinedButton.icon(
        key: const Key('translate-titles'),
        onPressed: null,
        icon: const SizedBox.square(
          dimension: 16,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        label: Text(
          titles.total == 1
              ? 'Translating a title'
              : 'Translating titles: ${titles.done} of ${titles.total}',
        ),
      );
    }
    if (missing.isEmpty) return const SizedBox.shrink();
    return OutlinedButton.icon(
      key: const Key('translate-titles'),
      onPressed: () => ref.read(aiServiceProvider) == null
          ? Snacks.of(context).warning('Choose a model in Settings first.')
          : unawaited(ref.read(bookTitlesProvider.notifier).translate(missing)),
      icon: const Icon(Icons.translate, size: 18),
      label: Text('Translate titles (${missing.length})'),
    );
  }
}

/// Why the last Translate titles left some books without one.
class _TitlesError extends ConsumerWidget {
  const _TitlesError();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(bookTitlesProvider.select((t) => t.error));
    if (error == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Titles not translated: $error',
              key: const Key('translate-titles-error'),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close, size: 18),
            onPressed: ref.read(bookTitlesProvider.notifier).dismissError,
          ),
        ],
      ),
    );
  }
}

/// The right side of the split library: the open book's page, Find a
/// novel, or a word on what goes there.
class _Pane extends ConsumerWidget {
  const _Pane({required this.pane});

  final LibraryPane? pane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(allBooksProvider).value;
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

/// The book read last (or opened last, before any is read), to go back to
/// it in one tap.
class _LastRead extends ConsumerWidget {
  const _LastRead({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).value?[book.id];
    final position = ref.watch(readerPositionProvider(book.id));
    final lastRead = ref.watch(lastReadProvider);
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
                      lastRead.containsKey(book.id) ? 'Reading' : 'Opened last',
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
    this.covers = false,
  });

  final Project project;
  final List<Book> books;
  final bool canDelete;

  /// Shows the books as covers ([_BookTile]) rather than rows.
  final bool covers;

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
    Future<void> onSelected(String action) async {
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
        case 'honorifics':
          await chooseHonorifics(context, ref, project);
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
                'own, with a copy of this glossary.',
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
    }

    List<PopupMenuEntry<String>> items() => [
      const PopupMenuItem(
        key: Key('series-shelves'),
        value: 'shelves',
        child: Text('Shelves…'),
      ),
      const PopupMenuItem(value: 'glossary', child: Text('Glossary…')),
      if (haveHonorifics(books))
        PopupMenuItem(
          key: const Key('series-honorifics'),
          value: 'honorifics',
          enabled: project.id != runningProject,
          child: const Text('Honorifics…'),
        ),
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
    ];

    final menu = PopupMenuButton<String>(
      tooltip: 'Series options',
      onSelected: onSelected,
      itemBuilder: (_) => items(),
    );

    // A right click opens the same menu where the mouse is.
    Future<void> menuAt(Offset at) async {
      final action = await showMenuAt(context, at, items());
      if (action != null) await onSelected(action);
    }

    // A series of one book is that book: no heading of its own.
    if (covers && sorted.length == 1) {
      return _BookTile(
        book: sorted.single,
        seriesItems: items,
        onSeriesAction: onSelected,
      );
    }
    if (sorted.length == 1) {
      return Card(
        key: ValueKey('series-${project.id}'),
        margin: EdgeInsets.symmetric(vertical: 6, horizontal: narrow ? 0 : 4),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _BookRow(
            book: sorted.single,
            trailing: menu,
            seriesItems: items,
            onSeriesAction: onSelected,
          ),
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
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onSecondaryTapUp: (details) => menuAt(details.globalPosition),
              child: Row(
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
            if (covers)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: _CoverWrap(
                  children: [for (final book in sorted) _BookTile(book: book)],
                ),
              )
            else
              for (final book in sorted) _BookRow(book: book),
          ],
        ),
      ),
    );
  }
}

/// A book in the library: its cover, title and how far it is translated.
class _BookRow extends ConsumerWidget {
  const _BookRow({
    required this.book,
    this.trailing,
    this.seriesItems,
    this.onSeriesAction,
  });

  final Book book;

  /// For a series of this one book, its menu's lines, which a right click
  /// on the row offers after the book's own.
  final List<PopupMenuEntry<String>> Function()? seriesItems;
  final Future<void> Function(String action)? onSeriesAction;

  Future<void> _menu(BuildContext context, Offset at) =>
      _bookMenu(context, at, book, seriesItems, onSeriesAction);

  /// The series menu, for a series of this one book.
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).value?[book.id];
    final running =
        ref.watch(activeRunProvider.select((run) => run?.bookId)) == book.id;
    final translated = counts?.translated ?? 0;
    final stored = counts?.stored;
    final total = book.totalChapters ?? stored;
    final inCloud = book.downloadState != null;
    final details = ref.watch(bookDetailsJobProvider(book.id));
    final detailsBusy = details?.busy ?? false;
    final asIs = book.readAsIs;
    final parts = <String>[
      if (inCloud)
        book.downloadState == BookDownload.downloading
            ? 'Downloading…'
            : 'In the cloud: opening it downloads it'
      else ...[
        if (detailsBusy)
          details!.stage == BookDetailsStage.waiting
              ? 'Details wait to be translated'
              : 'Translating the details',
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
      onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            book.shownTitle,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        if (newChaptersOf(book) > 0) ...[
                          const SizedBox(width: 8),
                          NewChaptersBadge(book: book),
                        ],
                      ],
                    ),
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
                        if (running || detailsBusy) ...[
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

/// Covers in rows that fill the width: three or more a row, as many as
/// fit at about 120 px each, all the same width.
class _CoverWrap extends StatelessWidget {
  const _CoverWrap({required this.children});

  final List<Widget> children;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxWidth;
        final columns = math.max(3, ((room + _gap) / (120 + _gap)).floor());
        final width = ((room - _gap * (columns - 1)) / columns).floorToDouble();
        return _CoverWidth(
          width: width,
          child: Wrap(spacing: _gap, runSpacing: 16, children: children),
        );
      },
    );
  }
}

class _CoverWidth extends InheritedWidget {
  const _CoverWidth({required this.width, required super.child});

  final double width;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CoverWidth>()?.width ?? 120;

  @override
  bool updateShouldNotify(_CoverWidth old) => old.width != width;
}

/// What a right click on a book offers: open, read or translate it, then
/// the series menu of a one-book series ([seriesItems]).
Future<void> _bookMenu(
  BuildContext context,
  Offset at,
  Book book,
  List<PopupMenuEntry<String>> Function()? seriesItems,
  Future<void> Function(String action)? onSeriesAction,
) async {
  final action = await showMenuAt<String>(context, at, [
    const PopupMenuItem(value: 'book:open', child: Text('Open')),
    const PopupMenuItem(value: 'book:read', child: Text('Read')),
    const PopupMenuItem(value: 'book:translate', child: Text('Translate')),
    if (seriesItems != null) ...[const PopupMenuDivider(), ...seriesItems()],
  ]);
  if (action == null || !context.mounted) return;
  switch (action) {
    case 'book:open':
      await BookRoutes.openPage(context, book.id);
    case 'book:read':
      await BookRoutes.openReader(context, book.id);
    case 'book:translate':
      await BookRoutes.openWork(context, book.id);
    default:
      await onSeriesAction?.call(action);
  }
}

/// A book in the library's cover grid: its cover, a thin bar for how far
/// it is translated, and its title. A right click, or a long press on a
/// phone, opens the book's menu.
class _BookTile extends ConsumerWidget {
  const _BookTile({required this.book, this.seriesItems, this.onSeriesAction});

  final Book book;
  final List<PopupMenuEntry<String>> Function()? seriesItems;
  final Future<void> Function(String action)? onSeriesAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final counts = ref.watch(chapterCountsProvider).value?[book.id];
    final total = book.totalChapters ?? counts?.stored;
    final translated = counts?.translated ?? 0;
    final selected =
        LibrarySplit.active &&
        ref.watch(libraryPaneProvider) == BookPane(book.id);
    void menuAt(Offset at) =>
        _bookMenu(context, at, book, seriesItems, onSeriesAction);
    final width = _CoverWidth.of(context);
    return SizedBox(
      width: width,
      child: InkWell(
        key: ValueKey('library-book-${book.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => BookRoutes.openPage(context, book.id),
        onSecondaryTapUp: (details) => menuAt(details.globalPosition),
        onLongPress: () {
          final box = context.findRenderObject()! as RenderBox;
          menuAt(box.localToGlobal(box.size.center(Offset.zero)));
        },
        child: Ink(
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
                : null,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  BookCover(book: book, width: width - 8),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: NewChaptersBadge(book: book),
                  ),
                ],
              ),
              if (!book.readAsIs &&
                  book.downloadState == null &&
                  total != null &&
                  total > 0) ...[
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: (translated / total).clamp(0.0, 1.0),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                book.shownTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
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
    final covers = ref.watch(libraryCoversProvider);
    final byShelf = ref.watch(libraryByShelfProvider);
    // A sort, or one of the switches ('shelves', 'covers').
    return PopupMenuButton<Object>(
      key: const Key('library-sort'),
      tooltip: 'Sort: ${sort.label}',
      icon: const Icon(Icons.sort),
      onSelected: (option) => switch (option) {
        final LibrarySort sort =>
          ref.read(librarySortProvider.notifier).set(sort),
        'shelves' => ref.read(libraryByShelfProvider.notifier).set(!byShelf),
        _ => ref.read(libraryCoversProvider.notifier).set(!covers),
      },
      itemBuilder: (context) => [
        for (final option in LibrarySort.values)
          CheckedPopupMenuItem(
            key: Key('library-sort-${option.name}'),
            value: option,
            checked: option == sort,
            child: Text(option.label),
          ),
        const PopupMenuDivider(),
        CheckedPopupMenuItem(
          key: const Key('library-by-shelf'),
          value: 'shelves',
          checked: byShelf,
          child: const Text('Group by shelf'),
        ),
        CheckedPopupMenuItem(
          key: const Key('library-covers'),
          value: 'covers',
          checked: covers,
          child: const Text('Show covers'),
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
