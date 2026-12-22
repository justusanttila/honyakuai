import 'dart:io';
import 'dart:typed_data';

import 'package:epubx/epubx.dart';

import '../../../core/language/languages.dart';
import '../../../services/app_logger.dart';
import '../../translation/domain/usecases/export_translation_usecase.dart';
import '../../translation_file/domain/translation_file.dart';
import '../../translation_file/domain/translation_file_export.dart';
import '../data/book_image_store.dart';

/// The files a book's translation can be saved as.
enum BookExportFormat {
  epub(
    'EPUB',
    'epub',
    'For an e-reader or another reading app, with the pictures and cover.',
  ),
  epubWithOriginal(
    'EPUB with the original',
    'epub',
    'Each paragraph followed by its original, with the readings over the '
        'words where the book has them.',
  ),
  text('Text', 'txt', 'The words alone, without pictures.'),
  markdown('Markdown', 'md', 'Text that keeps headings, italics and bold.'),
  translationFile(
    'Translation file',
    TranslationFile.extension,
    'The whole book with its original, notes, glossary and pictures, to '
        'open in HonyakuAI on another device or share.',
  );

  const BookExportFormat(this.label, this.extension, this.description);

  final String label;
  final String extension;
  final String description;
}

/// Saves a stored book's translation to a file. It works on any book, open
/// or not, and asks no AI model for anything.
class BookExport {
  BookExport({
    required this.usecase,
    required this.images,
    this.targetLanguage = Languages.english,
  });

  final ExportTranslationUsecase usecase;
  final BookImageStore images;

  /// The language books are translated into, noted in a translation file.
  final String targetLanguage;

  /// Writes [bookId] to [path]: the [chapters], by index, or all of them.
  /// Chapters with nothing translated stay out, except in a translation
  /// file, which always holds the whole book. Returns false when some of
  /// a web novel's pictures could not be downloaded and are missing in it.
  Future<bool> write({
    required String bookId,
    required String path,
    required BookExportFormat format,
    Set<int>? chapters,
  }) async {
    switch (format) {
      case BookExportFormat.text || BookExportFormat.markdown:
        await usecase.exportAsText(
          bookId: bookId,
          outputPath: path,
          chapters: chapters,
          markdown: format == BookExportFormat.markdown,
        );
        return true;
      case BookExportFormat.translationFile:
        await _storeWebPictures(bookId);
        final file = await translationFileOf(
          usecase.repository.db,
          images,
          bookId,
          targetLanguage: targetLanguage,
        );
        await file.write(path);
        return (await images.missingWebRefs(bookId)).isEmpty;
      case BookExportFormat.epub || BookExportFormat.epubWithOriginal:
        return _writeEpub(
          bookId,
          path,
          chapters,
          withOriginal: format == BookExportFormat.epubWithOriginal,
        );
    }
  }

  /// A web novel's pictures not downloaded yet are fetched now, so the
  /// book carries them.
  Future<void> _storeWebPictures(String bookId) async {
    if ((await images.missingWebRefs(bookId)).isEmpty) return;
    try {
      await images.storeFromWeb(bookId);
    } catch (e) {
      AppLogger().w('Could not download the pictures for export: $e');
    }
  }

  Future<bool> _writeEpub(
    String bookId,
    String path,
    Set<int>? chapters, {
    required bool withOriginal,
  }) async {
    final book = await usecase.repository.getBook(bookId);
    if (book == null) throw Exception('Book not found');
    // An EPUB's own file gives its pictures and cover page. Without it, or
    // for a web novel, the pictures kept at import go in instead.
    final source = book.epubPath;
    final file =
        source != null &&
            source.toLowerCase().endsWith('.epub') &&
            await File(source).exists()
        ? File(source)
        : null;
    final sourceBook = file == null
        ? null
        : await EpubReader.readBook(await file.readAsBytes());
    await _storeWebPictures(bookId);
    await usecase.exportAsEpub(
      bookId: bookId,
      outputPath: path,
      sourceBook: sourceBook,
      images: sourceBook == null
          ? await images.allOf(bookId)
          : const <String, Uint8List>{},
      webImages: await images.webOf(bookId),
      cover: await images.coverOf(book),
      chapters: chapters,
      withOriginal: withOriginal,
    );
    return (await images.missingWebRefs(bookId)).isEmpty;
  }
}
