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
    required this.paragraphs,
  }) : details = const {},
       titlesOf = null;

  /// The [details] of the book as far as they are missing: its title and
  /// author, and with [about] the synopsis and tags. The chapters' titles
  /// come with their text.
  const TranslationBatch.bookDetails({required this.number, bool about = true})
    : label = about ? 'Book details' : 'Book title',
      details = about
          ? const {BookDetailsPart.title, BookDetailsPart.about}
          : const {BookDetailsPart.title},
      titlesOf = null,
      parts = const [],
      answerTokens = 0,
      paragraphs = 0;

  /// The titles still missing of the chapters [titlesOf], or of all when
  /// null: those of chapters with nothing left to translate, and those an
  /// answer left out.
  const TranslationBatch.chapterTitles({required this.number, this.titlesOf})
    : label = 'Chapter titles',
      details = const {BookDetailsPart.chapterTitles},
      parts = const [],
      answerTokens = 0,
      paragraphs = 0;

  TranslationBatch._details(TranslationBatch other, this.number)
    : label = other.label,
      details = other.details,
      titlesOf = other.titlesOf,
      parts = const [],
      answerTokens = 0,
      paragraphs = 0;

  /// The batch's place in the run, from 0.
  final int number;

  /// What it holds, to show: "Chapter 12", "Chapters 3–5" or
  /// "Chapter 12, part 2 of 3".
  final String label;
  final List<BatchPart> parts;

  /// How many tokens its translation is expected to take.
  final int answerTokens;

  /// How many paragraphs it translates. Pictures are none.
  final int paragraphs;

  /// What it translates besides text; empty for a batch of text.
  final Set<BookDetailsPart> details;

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
    paragraphs: parts.fold(
      0,
      (sum, part) => sum + part.rows.intersection(rows).length,
    ),
  );

  /// The same batch as the one numbered [number] of a run.
  TranslationBatch withNumber(int number) => isBookDetails
      ? TranslationBatch._details(this, number)
      : TranslationBatch(
          number: number,
          label: label,
          parts: parts,
          answerTokens: answerTokens,
          paragraphs: paragraphs,
        );

  @override
  String toString() => label;
}

/// What a book has besides its text, each translated on its own.
enum BookDetailsPart {
  /// The title and the author's name.
  title,

  /// The synopsis and tags.
  about,

  chapterTitles,
}

/// Stands for the book details where chapters are named by their index.
const bookDetailsIndex = -1;
