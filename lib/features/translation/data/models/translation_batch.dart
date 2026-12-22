/// A part of a batch: some paragraphs of one chapter.
class BatchPart {
  const BatchPart({
    required this.chapterId,
    required this.chapterIndex,
    required this.rows,
  });

  final int chapterId;
  final int chapterIndex;

  /// The first row of each paragraph to translate.
  final Set<int> rows;
}

/// What one request of a run asks the AI for. Batches exist only while a
/// run is on: the book itself is stored as paragraphs.
class TranslationBatch {
  const TranslationBatch({
    required this.number,
    required this.label,
    required this.parts,
    required this.answerTokens,
  });

  /// The book's title, author, chapter titles, synopsis and tags.
  const TranslationBatch.bookDetails({required this.number})
    : label = 'Book details',
      parts = const [],
      answerTokens = 0;

  /// The batch's place in the run, from 0.
  final int number;

  /// What it holds, to show: "Chapter 12", "Chapters 3–5" or
  /// "Chapter 12, part 2 of 3".
  final String label;
  final List<BatchPart> parts;

  /// How many tokens its translation is expected to take.
  final int answerTokens;

  bool get isBookDetails => parts.isEmpty;

  /// The chapters it holds; the book details as [bookDetailsIndex].
  Set<int> get chapterIndices => isBookDetails
      ? const {bookDetailsIndex}
      : {for (final part in parts) part.chapterIndex};

  @override
  String toString() => label;
}

/// Stands for the book details where chapters are named by their index.
const bookDetailsIndex = -1;
