import 'dart:async';
import 'dart:io';

import 'package:epubx/epubx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/translation_providers.dart';

import '../../input/domain/input_style_registry.dart';
import '../../translation/data/repositories/translation_repository.dart';
import '../data/book_image_store.dart';

final bookStructureProvider = Provider<BookStructure>(
  (ref) => BookStructure(
    repository: ref.watch(translationRepositoryProvider),
    images: ref.watch(bookImageStoreProvider),
  ),
);

/// Reads a book's file once and stores everything the app needs from it:
/// its chapters with their text, and an EPUB's pictures. From then on the book is read, translated, reviewed and
/// exported from the database, so the file may move or go, and a book
/// arriving from another device needs no file at all.
class BookStructure {
  BookStructure({required this.repository, required this.images});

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
          const Duration(seconds: 30),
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
      epub = await EpubReader.readBook(await file.readAsBytes());
      metadata['title'] = epub.Title ?? 'Unknown Title';
      metadata['author'] = epub.Author ?? 'Unknown Author';
    }

    await repository.saveChaptersBulk(
      bookId: bookId,
      chapters: chapters,
      bookMetadata: metadata,
    );
    if (epub != null) await images.storeFromBook(bookId, epub);
  }

  /// [storeFromFile] for a book that has no chapters stored yet; a stored
  /// book is left as it is. Returns whether it stored anything.
  Future<bool> storeIfMissing({
    required String bookId,
    required String path,
  }) async {
    if (await repository.db.paragraphsDao.bookHasChapters(bookId)) {
      return false;
    }
    await storeFromFile(bookId: bookId, path: path);
    return true;
  }
}
