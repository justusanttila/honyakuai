/// A part of a batch: some paragraphs of one chapter.
class BatchPart {
  const BatchPart({
    required this.chapterId,
    required this.chapterIndex,
    required this.rows,
    this.again = false,
  });

  final int chapterId;
  final int chapterIndex;

  /// The first row of each paragraph to translate.
  final Set<int> rows;

  /// Whether they are translated anew: otherwise a paragraph that has got
  /// its translation meanwhile (from another device) is left as it is.
  final bool again;
}

/// What one request of a run asks the AI for. Batches exist only while a
/// run is on: the book itself is stored as paragraphs.
class TranslationBatch {
  const TranslationBatch({
    required this.number,
    required this.label,
    required this.parts,
    required this.answerTokens,
  }) : titlesOf = null;

  /// The book's title and author, and the titles of [titlesOf], as far as
  /// they are missing. With [titlesOf] null, every chapter's title, and the
  /// synopsis and tags.
  const TranslationBatch.bookDetails({required this.number, this.titlesOf})
    : label = titlesOf == null ? 'Book details' : 'Titles',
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

  /// The chapters whose titles book details take, by index; null for all.
  final Set<int>? titlesOf;

  bool get isBookDetails => parts.isEmpty;

  /// The chapters it holds; the book details as [bookDetailsIndex].
  Set<int> get chapterIndices => isBookDetails
      ? const {bookDetailsIndex}
      : {for (final part in parts) part.chapterIndex};

  /// The batch with only the paragraphs whose first row is in [rows].
  TranslationBatch only(Set<int> rows) => TranslationBatch(
    number: number,
    label: label,
    parts: [
      for (final part in parts)
        if (part.rows.intersection(rows) case final left when left.isNotEmpty)
          BatchPart(
            chapterId: part.chapterId,
            chapterIndex: part.chapterIndex,
            rows: left,
            again: part.again,
          ),
    ],
    answerTokens: answerTokens,
  );

  /// The same batch as the one numbered [number] of a run.
  TranslationBatch withNumber(int number) => isBookDetails
      ? TranslationBatch.bookDetails(number: number, titlesOf: titlesOf)
      : TranslationBatch(
          number: number,
          label: label,
          parts: parts,
          answerTokens: answerTokens,
        );

  @override
  String toString() => label;
}

/// Stands for the book details where chapters are named by their index.
const bookDetailsIndex = -1;
