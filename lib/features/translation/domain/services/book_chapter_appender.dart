import '../../../epub/domain/services/epub_batch_builder.dart';
import '../../../input/domain/book_input_parser.dart';
import '../../data/repositories/translation_repository.dart';
import '../session/batch_sizing.dart';

/// What [appendNewChapters] did to a book.
sealed class AppendChaptersOutcome {
  const AppendChaptersOutcome();
}

/// The book has no stored chapters yet; opening it reads the whole file.
class BookNotLoadedYet extends AppendChaptersOutcome {
  const BookNotLoadedYet();
}

/// The book was extended with [added] chapters (0 when the file had none
/// beyond what the book already has).
class ChaptersAppended extends AppendChaptersOutcome {
  final int added;
  final int total;
  const ChaptersAppended({required this.added, required this.total});
}

/// The file's first chapters are not the chapters the book has, so new
/// ones can't be added after them without mixing up the translation.
class ChaptersDoNotMatch extends AppendChaptersOutcome {
  /// Number of the first chapter (from 1) that differs.
  final int firstDifference;
  const ChaptersDoNotMatch(this.firstDifference);
}

/// Adds the chapters of [parsed] that come after a book's stored chapters,
/// with their batches after the book's last batch. Stored chapters,
/// batches and translations are left as they are, so the book keeps its
/// progress, review state and reader position.
///
/// The book's chapters must be the first chapters of [parsed], in order
/// and with the same titles; otherwise nothing changes. When the book's
/// title batch was already translated, it is set back to untranslated so
/// the next run translates the new chapters' titles (see
/// `translateMetadataBatchImpl`, which then keeps the titles it has).
Future<AppendChaptersOutcome> appendNewChapters({
  required TranslationRepository repository,
  required String bookId,
  required BookParseResult parsed,
  required BatchMeasure measure,
  bool oneChapterPerContentBatch = true,
}) async {
  final stored = await repository.getChaptersByBook(bookId);
  if (stored.isEmpty) return const BookNotLoadedYet();
  stored.sort((a, b) => a.chapterIndex.compareTo(b.chapterIndex));

  final chapters = parsed.chapters;
  for (var i = 0; i < stored.length; i++) {
    if (i >= chapters.length ||
        stored[i].chapterIndex != i ||
        stored[i].title.trim() != chapters[i].title.trim()) {
      return ChaptersDoNotMatch(i + 1);
    }
  }
  if (chapters.length == stored.length) {
    return ChaptersAppended(added: 0, total: stored.length);
  }

  final added = chapters.sublist(stored.length);
  final chapterIdMap = await repository.saveChaptersBulk(
    bookId: bookId,
    chapters: added,
    bookMetadata: {'title': parsed.title, 'author': parsed.author},
  );
  final batches = await EpubBatchBuilder().buildTranslationBatches(
    allPages: added,
    oneChapterPerContentBatch: oneChapterPerContentBatch,
    measure: measure,
  );
  await repository.appendBatches(
    bookId: bookId,
    batches: batches,
    chapterIdMap: chapterIdMap,
  );

  final metadata = await repository.getBatchByBookAndIndex(bookId, 0);
  if (metadata != null &&
      metadata.batchType == 'metadata' &&
      metadata.isTranslated) {
    await repository.resetMetadataBatch(bookId);
  }

  return ChaptersAppended(added: added.length, total: chapters.length);
}
