import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:epubx/epubx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/settings_provider.dart';
import '../../../core/providers/translation_providers.dart';
import '../../../core/utils/book_id.dart';
import '../../epub/domain/services/epub_file.dart';
import '../../input/domain/input_style_registry.dart';
import '../../input/domain/scene_gap_backfill.dart';
import '../../input/domain/syosetu_html_parser.dart';
import '../../input/domain/web_novel_source_refill.dart';
import '../../translation/data/repositories/translation_repository.dart';
import '../data/book_image_store.dart';
import '../data/own_book_files.dart';
import 'book_details_service.dart';

final bookStructureProvider = Provider<BookStructure>(
  (ref) => BookStructure(
    repository: ref.watch(translationRepositoryProvider),
    images: ref.watch(bookImageStoreProvider),
    ownFiles: ref.watch(ownBookFilesProvider),
    onStored: (bookId) {
      // The open book is known by its id from here on.
      final open = ref.read(epubPathProvider);
      if (open == null || bookIdForPath(open) != bookId) return;
      ref.read(epubPathProvider.notifier).state = missingFilePath(bookId);
      ref.read(epubPathValidProvider.notifier).state = true;
    },
  ),
);

final ownBookFilesProvider = Provider((ref) => const OwnBookFiles());

/// Reads a book's file once and stores everything the app needs from it:
/// its chapters with their text, and the pictures of an EPUB or a PDF. From then on the
/// book is read, translated, reviewed and exported from the database alone:
/// it no longer names a file (`books.epub_path`), and a copy the app had of
/// it is deleted, so there is one original of every book.
class BookStructure {
  BookStructure({
    required this.repository,
    required this.images,
    this.ownFiles = const OwnBookFiles(),
    this.onStored,
  });

  final OwnBookFiles ownFiles;

  /// Called with a book's id once it no longer needs its file.
  final void Function(String bookId)? onStored;

  final TranslationRepository repository;
  final BookImageStore images;

  /// Parses the file at [path] and stores [bookId]'s chapters (and
  /// pictures). Throws when the file is missing or of a kind the app can't
  /// read.
  Future<void> storeFromFile({
    required String bookId,
    required String path,
  }) async {
    final file = File(path);
    if (!await file.exists()) {
      throw Exception(
        'Input file not found: $path. Please ensure the file exists or '
        'load a different book.',
      );
    }
    final parser = InputStyleRegistry.findForFile(path);
    if (parser == null) {
      throw Exception(
        'Unsupported file format: $path. Please select a supported input '
        'format.',
      );
    }

    final parseResult = await parser
        .parse(path)
        .timeout(
          // A long PDF full of pictures takes a while on a phone.
          const Duration(minutes: 3),
          onTimeout: () => throw TimeoutException('File parsing timed out'),
        );

    final chapters = parseResult.chapters;
    final metadata = <String, String>{
      'title': parseResult.title,
      'author': parseResult.author,
      if (parseResult.sourceUrl != null) 'sourceUrl': parseResult.sourceUrl!,
    };

    EpubBook? epub;
    if (parser.id == 'epub') {
      epub = await readEpub(await file.readAsBytes());
      metadata['title'] = epub.Title ?? 'Unknown Title';
      metadata['author'] = epub.Author ?? 'Unknown Author';
    }

    await repository.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: metadata,
    );
    if (epub != null) await images.storeFromBook(bookId, epub);
    if (parseResult.pictures.isNotEmpty) {
      await images.storePictures(
        bookId,
        parseResult.pictures,
        cover: parseResult.cover,
      );
    }
    await _done(bookId, path);
  }

  /// Stores what is still only in the file of book [bookId], and lets go of
  /// the file. For a book never opened that is everything; one stored by an
  /// older version may lack its pictures, its pages on the site, or the
  /// breaks between its scenes. Throws when the file is needed and can't be
  /// read; the book then keeps it for another try.
  Future<void> takeFromFile(String bookId) async {
    final db = repository.db;
    final book = await db.booksDao.getBook(bookId);
    final path = book?.epubPath;
    if (book == null || path == null) return;
    final file = await ownFiles.find(path);
    if (!await db.paragraphsDao.bookHasChapters(bookId)) {
      return storeFromFile(bookId: bookId, path: file ?? path);
    }
    if (file != null) {
      final isEpub = file.toLowerCase().endsWith('.epub');
      if (book.isWebNovel) {
        await _takeFromNovel(bookId, file);
      } else if (isEpub && book.imagesStoredAt == null) {
        await images.storeFromEpub(bookId, file);
      } else if (isEpub && book.coverPicture == null) {
        await images.ensureCover(bookId, epub: file);
      }
    }
    await _done(bookId, file ?? path);
  }

  Future<void> _takeFromNovel(String bookId, String file) async {
    final db = repository.db;
    final parsed = await Isolate.run(() => SyosetuHtmlParser().parse(file));
    final titles = {
      for (final c in await db.chaptersDao.getChaptersByBook(bookId))
        c.chapterIndex: c.title.trim(),
    };
    // Only where the file has the chapter the book has in that place.
    final chapters = [
      for (final (i, c) in parsed.chapters.indexed)
        if (titles[TranslationRepository.chapterIndexOf(c.id) ?? i] ==
            c.title.trim())
          c,
    ];
    await repository.fillSourceUrls(
      bookId: bookId,
      bookUrl: parsed.sourceUrl,
      chapters: chapters,
    );
    await WebNovelSourceRefill.fillFrom(db, bookId, parsed.chapters);
    await SceneGapBackfill.run(db, bookId, chapters);
  }

  Future<void> _done(String bookId, String path) async {
    await repository.db.booksDao.clearPath(bookId);
    onStored?.call(bookId);
    await ownFiles.removeUnused(repository.db, stored: path);
  }
}
