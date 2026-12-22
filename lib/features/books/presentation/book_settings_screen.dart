import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/languages.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/project_provider.dart';
import '../../../core/utils/platform_files.dart';
import '../../account/account_providers.dart';
import '../../input/domain/input_style_registry.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../projects/presentation/honorifics_dialog.dart';
import '../../projects/presentation/project_controller.dart';
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../../summaries/presentation/summaries_tile.dart';
import '../domain/book_details_service.dart';
import 'book_cover.dart';
import 'book_language_dialog.dart';
import 'book_navigation.dart';
import 'book_providers.dart';
import 'book_screen.dart';
import 'library_layout.dart';
import 'shelves_ui.dart';

/// Book settings, from a book's menu: what is changed rarely, each with
/// what it is now, and at the bottom the book's file and deleting it.
class BookSettingsScreen extends ConsumerWidget {
  const BookSettingsScreen({
    super.key,
    required this.bookId,
    this.inPane = false,
  });

  final String bookId;

  /// Whether the book's page shows beside the list of a split library.
  final bool inPane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId)).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Book settings')),
      body: book == null
          ? const SizedBox.shrink()
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SafeArea(
                  top: false,
                  child: _settings(context, ref, book),
                ),
              ),
            ),
    );
  }

  Widget _settings(BuildContext context, WidgetRef ref, Book book) {
    // A book being translated keeps what its run goes by.
    final running = ref.watch(
      activeRunProvider.select((run) => run?.bookId == bookId),
    );
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final series = projects.where((p) => p.id == book.projectId).firstOrNull;
    final alone = _isOnlyBookOfSeries(ref, book);
    final syncs = ref.watch(librarySyncProvider).value?.account != null;
    final error = Theme.of(context).colorScheme.error;
    return ListView(
      children: [
        ListTile(
          key: const Key('book-title'),
          leading: const Icon(Icons.title),
          title: const Text('Title'),
          subtitle: Text(
            book.shownTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => editBookTitle(context, ref, book),
        ),
        ListTile(
          key: const Key('book-set-cover'),
          leading: const Icon(Icons.image_outlined),
          title: const Text('Cover'),
          onTap: () => showCoverSheet(context, ref, book),
        ),
        ListTile(
          key: const Key('book-language'),
          leading: const Icon(Icons.translate),
          title: const Text('Language'),
          subtitle: Text(Languages.nameOf(book.language)),
          enabled: !running,
          onTap: () => chooseBookLanguage(context, ref, book),
        ),
        if (series != null && haveHonorifics([book]))
          ListTile(
            key: const Key('book-honorifics'),
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Honorifics'),
            subtitle: Text(
              alone
                  ? honorificsSummary(series)
                  : '${honorificsSummary(series)}, for the whole series',
            ),
            enabled: !running,
            onTap: () => chooseHonorifics(context, ref, series),
          ),
        if (!alone || projects.length > 1)
          ListTile(
            key: const Key('book-move'),
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: const Text('Series'),
            // The only book of a series shows as itself everywhere, so its
            // series' name would mean nothing.
            subtitle: Text(
              alone ? 'On its own' : series?.name ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            enabled: !running,
            onTap: () => _move(context, ref, book, projects, alone: alone),
          ),
        if (series != null)
          ListTile(
            key: const Key('book-shelves'),
            leading: const Icon(Icons.shelves),
            title: const Text('Shelves'),
            subtitle: alone ? null : const Text('For the whole series'),
            onTap: () => showShelvesDialog(
              context,
              ref,
              projectId: series.id,
              title: alone ? book.shownTitle : series.name,
            ),
          ),
        SwitchListTile(
          key: const Key('book-read-as-is'),
          secondary: const Icon(Icons.chrome_reader_mode_outlined),
          title: const Text('Read without translating'),
          subtitle: const Text('The reader shows the original text'),
          value: book.readAsIs,
          onChanged: running
              ? null
              : (on) => ref
                    .read(databaseProvider)
                    .booksDao
                    .setReadAsIs(book.id, on),
        ),
        if (!book.readAsIs) SummariesTile(bookId: book.id),
        // Here until the library's chat has a place of its own for it.
        ListTile(
          key: const Key('book-add-to-search'),
          leading: const Icon(Icons.travel_explore),
          title: const Text('Add to search chat'),
          subtitle: const Text('Ask about it, or find novels like it'),
          onTap: () => searchFromBook(
            context,
            ref,
            book,
            book.isWebNovel
                ? ref.read(syosetuNovelOfBookProvider(book.epubPath)).value
                : null,
          ),
        ),
        const Divider(),
        ListTile(
          key: const Key('book-locate'),
          leading: const Icon(Icons.folder_open),
          title: const Text('Locate file…'),
          subtitle: const Text('When the book\'s file was moved'),
          enabled: !running,
          onTap: () => _locate(context, ref, book),
        ),
        if (syncs && book.downloadState == null)
          ListTile(
            key: const Key('book-remove-download'),
            leading: const Icon(Icons.cloud_outlined),
            title: const Text('Remove download…'),
            subtitle: const Text('Frees this device; the cloud keeps it'),
            enabled: !running,
            onTap: () => _removeDownload(context, ref, book),
          ),
        ListTile(
          key: const Key('book-delete'),
          leading: Icon(Icons.delete_outline, color: running ? null : error),
          title: Text(
            'Delete book data…',
            style: running ? null : TextStyle(color: error),
          ),
          enabled: !running,
          onTap: () => _delete(context, ref, book, syncs: syncs),
        ),
      ],
    );
  }

  Future<void> _move(
    BuildContext context,
    WidgetRef ref,
    Book book,
    List<Project> projects, {
    required bool alone,
  }) async {
    final controller = ref.read(projectControllerProvider);
    final target = await _pickSeries(context, [
      for (final p in projects)
        if (p.id != book.projectId) p,
      // The only book of its series has a series of its own already.
    ], newSeries: !alone);
    if (target == null) return;
    if (target is Project) {
      await controller.moveBook(book, target.id);
    } else {
      await controller.moveToNewSeries(book, book.shownTitle);
    }
    // Moving closes the book; open it again in its new series.
    if (context.mounted) await BookRoutes.openPage(context, book.id);
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Book book, {
    required bool syncs,
  }) async {
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final ok = await confirmDelete(
      context,
      title: 'Delete "${book.shownTitle}"?',
      message: syncs
          ? 'Its text, translation and chat go from all your devices '
                'and the cloud. To free space here only, use Remove '
                'download.'
          : 'Its text, translation and chat are deleted. The series\' '
                'glossary stays.',
    );
    if (!ok) return;
    await container.read(projectControllerProvider).deleteBook(book);
    container.invalidate(translatedChaptersProvider(book.id));
    if (!context.mounted) return;
    // Off this page, and off the book's own under it.
    navigator.pop();
    if (inPane) {
      container.read(libraryPaneProvider.notifier).state = null;
    } else {
      navigator.maybePop();
    }
  }

  /// Asks which series to move the book to: another series, or (with
  /// [newSeries]) a new one of its own. Long names wrap.
  static Future<Object?> _pickSeries(
    BuildContext context,
    List<Project> series, {
    required bool newSeries,
  }) => showDialog<Object>(
    context: context,
    builder: (context) => SimpleDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 8, 4, 0),
      contentPadding: const EdgeInsets.only(bottom: 8),
      title: Row(
        children: [
          const Expanded(child: Text('Move to')),
          IconButton(
            key: const Key('move-close'),
            tooltip: 'Cancel',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      children: [
        if (newSeries)
          ListTile(
            key: const Key('move-new-series'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.add),
            title: const Text('A new series of its own'),
            subtitle: const Text('With a copy of this series\' glossary'),
            onTap: () => Navigator.of(context).pop('new'),
          ),
        for (final project in series)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: const Icon(Icons.collections_bookmark_outlined),
            title: Text(project.name),
            onTap: () => Navigator.of(context).pop(project),
          ),
      ],
    ),
  );

  /// Frees this device of the book, keeping it in the cloud.
  static Future<void> _removeDownload(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove "${book.shownTitle}" from this device?'),
        content: const Text(
          'It stays in the cloud. Opening it downloads it again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('book-remove-download-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove download'),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !context.mounted) return;
    final snacks = Snacks.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final sync = await container.read(librarySyncProvider.future);
    if (sync == null) return;
    try {
      await sync.removeDownload(book.id);
      container.invalidate(translatedChaptersProvider(book.id));
      container.read(bookStructureRevisionProvider.notifier).state++;
      snacks.info('Removed from this device. It stays in the cloud.');
    } catch (e) {
      snacks.warning('Could not remove the download: it has to sync first. $e');
    }
  }

  static Future<void> _locate(
    BuildContext context,
    WidgetRef ref,
    Book book,
  ) async {
    final snacks = Snacks.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final String? path;
    try {
      path = await pickFileWithExtensions([
        for (final parser in InputStyleRegistry.all)
          for (final e in parser.supportedExtensions) e.replaceAll('.', ''),
      ], keepIn: 'books');
    } on WrongFileTypeException catch (e) {
      snacks.warning('$e');
      return;
    }
    if (path == null) return;
    try {
      await container.read(projectControllerProvider).locate(book, path);
      container.invalidate(bookFileExistsProvider);
    } on ArgumentError catch (e) {
      snacks.error('${e.message}');
    }
  }
}

/// Whether [book] is the only one of its series, which then shows as the
/// book itself.
bool _isOnlyBookOfSeries(WidgetRef ref, Book book) =>
    (ref.watch(allBooksProvider).value ?? const <Book>[])
        .where((b) => b.projectId == book.projectId)
        .length <=
    1;
