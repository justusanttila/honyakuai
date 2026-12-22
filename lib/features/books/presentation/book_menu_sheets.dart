import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/language/languages.dart';
import '../../../core/providers/project_provider.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../domain/book_details_service.dart';
import 'book_cover.dart';
import 'book_language_dialog.dart';
import 'book_providers.dart';
import 'shelves_ui.dart';

/// Edit details… in a book's menu: its title, cover, language, series and
/// shelves in one place, each with what it is now. The sheet stays open
/// while they are changed. True when the user wants to move the book to
/// another series, which closes and opens the book again.
Future<bool> showBookDetailsSheet(BuildContext context, String bookId) async =>
    await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _BookDetailsSheet(bookId: bookId),
    ) ??
    false;

class _BookDetailsSheet extends ConsumerWidget {
  const _BookDetailsSheet({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(bookId)).value;
    if (book == null) return const SizedBox.shrink();
    final running = ref.watch(
      activeRunProvider.select((run) => run?.bookId == bookId),
    );
    final projects = ref.watch(projectsProvider).value ?? const <Project>[];
    final series = projects.where((p) => p.id == book.projectId).firstOrNull;
    final alone = isOnlyBookOfSeries(ref, book);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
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
          if (!alone || projects.length > 1)
            ListTile(
              key: const Key('book-move'),
              leading: const Icon(Icons.collections_bookmark_outlined),
              title: const Text('Series'),
              // The only book of a series shows as itself everywhere, so
              // its series' name would mean nothing.
              subtitle: Text(
                alone ? 'On its own' : series?.name ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              enabled: !running,
              onTap: () => Navigator.of(context).pop(true),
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
        ],
      ),
    );
  }
}

/// Whether [book] is the only one of its series, which then shows as the
/// book itself.
bool isOnlyBookOfSeries(WidgetRef ref, Book book) =>
    (ref.watch(allBooksProvider).value ?? const <Book>[])
        .where((b) => b.projectId == book.projectId)
        .length <=
    1;

/// What Storage… can do with a book's files.
enum BookStorageAction { locate, removeDownload, delete }

/// Storage… in a book's menu: where its file is, and what takes space.
Future<BookStorageAction?> showBookStorageSheet(
  BuildContext context, {
  required bool canRemoveDownload,
}) => showModalBottomSheet<BookStorageAction>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) {
    void choose(BookStorageAction action) => Navigator.of(context).pop(action);
    final error = Theme.of(context).colorScheme.error;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            key: const Key('book-locate'),
            leading: const Icon(Icons.folder_open),
            title: const Text('Locate file…'),
            subtitle: const Text('When the book\'s file was moved'),
            onTap: () => choose(BookStorageAction.locate),
          ),
          if (canRemoveDownload)
            ListTile(
              key: const Key('book-remove-download'),
              leading: const Icon(Icons.cloud_outlined),
              title: const Text('Remove download…'),
              subtitle: const Text('Frees this device; the cloud keeps it'),
              onTap: () => choose(BookStorageAction.removeDownload),
            ),
          ListTile(
            key: const Key('book-delete'),
            leading: Icon(Icons.delete_outline, color: error),
            title: Text('Delete book data…', style: TextStyle(color: error)),
            onTap: () => choose(BookStorageAction.delete),
          ),
        ],
      ),
    );
  },
);
