import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../services/app_logger.dart';
import '../data/book_image_store.dart';
import '../domain/book_details_service.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// The cover picture a book shows, read from its stored pictures. Keyed by
/// the book's id and its cover path, so choosing another cover reloads it.
final bookCoverProvider = FutureProvider.autoDispose
    .family<Uint8List?, (String, String?)>((ref, key) async {
      final (bookId, path) = key;
      if (path == null || path.isEmpty) return null;
      final store = ref.watch(bookImageStoreProvider);
      final book = await store.db.booksDao.getBook(bookId);
      if (book == null) return null;
      return (await store.coverOf(book))?.picture.bytes;
    });

/// A book's cover: the picture chosen for it (or its EPUB's own), else
/// the cover its site gave, else a plain book shape with its title.
class BookCover extends ConsumerWidget {
  const BookCover({super.key, required this.book, this.width = 88, this.onTap});

  final Book book;
  final double width;

  /// Opens the cover choices, when given.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final height = width * 1.42;
    final placeholder = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.all(8),
      child: Center(
        child: width >= 64
            ? Text(
                book.shownTitle,
                maxLines: 5,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              )
            : Icon(
                Icons.menu_book,
                color: theme.colorScheme.onPrimaryContainer,
              ),
      ),
    );
    final path = book.coverPicture;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Widget cover;
    if (path != null && path.isNotEmpty) {
      final bytes = ref.watch(bookCoverProvider((book.id, path))).value;
      cover = bytes == null
          ? placeholder
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(
                bytes,
                key: ValueKey(path),
                width: width,
                height: height,
                fit: BoxFit.cover,
                cacheWidth: (width * dpr).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
            );
    } else if (path == null && (book.coverUrl ?? '').isNotEmpty) {
      cover = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.network(
          book.coverUrl!,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => placeholder,
        ),
      );
    } else {
      cover = placeholder;
    }
    if (onTap == null) return cover;
    return Tooltip(
      message: 'Set cover',
      child: InkWell(
        key: const Key('book-cover'),
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: cover,
      ),
    );
  }
}

/// The cover [book]'s site has for it, for a web novel without one of its own,
/// or null. It is the picture [BookCover] shows, so it is mostly in memory.
Future<Uint8List?> siteCoverOf(Book book) {
  final url = book.coverUrl ?? '';
  if (book.coverPicture != null || url.isEmpty) return Future.value();
  final done = Completer<Uint8List?>();
  final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) async {
      stream.removeListener(listener);
      if (done.isCompleted) return info.dispose();
      try {
        final png = await info.image.toByteData(format: ImageByteFormat.png);
        done.complete(png?.buffer.asUint8List());
      } catch (_) {
        done.complete(null);
      } finally {
        info.dispose();
      }
    },
    onError: (_, _) {
      if (!done.isCompleted) done.complete(null);
    },
  );
  stream.addListener(listener);
  return done.future;
}

/// Whether [book] shows a cover now.
bool hasShownCover(Book book) {
  final path = book.coverPicture;
  if (path != null) return path.isNotEmpty;
  return (book.coverUrl ?? '').isNotEmpty;
}

/// Asks how to set [book]'s cover: a picture file, one of the book's own
/// pictures, the file's or site's cover again, or none.
Future<void> showCoverSheet(
  BuildContext context,
  WidgetRef ref,
  Book book,
) async {
  final store = ref.read(bookImageStoreProvider);
  final pictures = await store.picturesOf(book.id);
  if (!context.mounted) return;
  final isEpub =
      !book.isWebNovel &&
      (book.imagesStoredAt != null ||
          (book.epubPath ?? '').toLowerCase().endsWith('.epub'));
  final canReset =
      book.coverPicture != null &&
      (isEpub || (book.isWebNovel && (book.coverUrl ?? '').isNotEmpty));
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const Key('cover-pick-file'),
            leading: const Icon(Icons.image_outlined),
            title: const Text('Choose a picture file…'),
            onTap: () => Navigator.of(context).pop('file'),
          ),
          if (pictures.isNotEmpty)
            ListTile(
              key: const Key('cover-pick-stored'),
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from the book\'s pictures…'),
              subtitle: Text(
                pictures.length == 1
                    ? '1 picture'
                    : '${pictures.length} pictures',
              ),
              onTap: () => Navigator.of(context).pop('stored'),
            ),
          if (canReset)
            ListTile(
              key: const Key('cover-reset'),
              leading: const Icon(Icons.restore),
              title: Text(
                isEpub ? 'Use the book file\'s cover' : 'Use the site\'s cover',
              ),
              onTap: () => Navigator.of(context).pop('reset'),
            ),
          if (hasShownCover(book))
            ListTile(
              key: const Key('cover-remove'),
              leading: const Icon(Icons.hide_image_outlined),
              title: const Text('Remove cover'),
              onTap: () => Navigator.of(context).pop('remove'),
            ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  final snacks = Snacks.of(context);
  try {
    switch (choice) {
      case 'file':
        final bytes = await _pickPictureFile();
        if (bytes == null) return;
        await store.setCoverFromBytes(book.id, bytes);
      case 'stored':
        final path = await showDialog<String>(
          context: context,
          builder: (context) => _PicturePicker(
            pictures: pictures,
            current: book.coverPicture,
            store: store,
          ),
        );
        if (path == null) return;
        await store.setCover(book.id, path);
      case 'reset':
        await store.resetCover(book.id);
      case 'remove':
        await store.clearCover(book.id);
    }
  } on NotAPictureException catch (e) {
    snacks.warning('$e');
  } catch (e) {
    AppLogger().w('Could not set the cover of ${book.id}: $e');
    snacks.error('Could not set the cover: $e');
  }
}

Future<List<int>?> _pickPictureFile() async {
  final file = await FilePicker.pickFile(
    type: FileType.image,
    dialogTitle: 'Choose a cover picture',
  );
  if (file == null) return null;
  return file.xFile.readAsBytes();
}

/// A grid of the book's pictures to choose the cover from.
class _PicturePicker extends StatelessWidget {
  const _PicturePicker({
    required this.pictures,
    required this.current,
    required this.store,
  });

  final List<BookImage> pictures;
  final String? current;
  final BookImageStore store;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return AlertDialog(
      title: const Text('Choose the cover'),
      contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      content: SizedBox(
        width: size.width < 600 ? size.width : 560,
        height: size.height * 0.6,
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 130,
            childAspectRatio: 1 / 1.42,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: pictures.length,
          itemBuilder: (context, i) => _PictureTile(
            key: ValueKey(pictures[i].path),
            row: pictures[i],
            store: store,
            selected: pictures[i].path == current,
            onTap: () => Navigator.of(context).pop(pictures[i].path),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _PictureTile extends StatefulWidget {
  const _PictureTile({
    super.key,
    required this.row,
    required this.store,
    required this.selected,
    required this.onTap,
  });

  final BookImage row;
  final BookImageStore store;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_PictureTile> createState() => _PictureTileState();
}

class _PictureTileState extends State<_PictureTile> {
  late final Future<Uint8List?> _bytes = widget.store.bytesOf(widget.row);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
          border: widget.selected
              ? Border.all(color: theme.colorScheme.primary, width: 3)
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: FutureBuilder<Uint8List?>(
          future: _bytes,
          builder: (context, snapshot) {
            final bytes = snapshot.data;
            if (bytes == null) {
              return Center(
                child: snapshot.connectionState == ConnectionState.done
                    ? const Icon(Icons.broken_image_outlined)
                    : const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
              );
            }
            return Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: (130 * dpr).round(),
              errorBuilder: (_, _, _) =>
                  const Center(child: Icon(Icons.broken_image_outlined)),
            );
          },
        ),
      ),
    );
  }
}
