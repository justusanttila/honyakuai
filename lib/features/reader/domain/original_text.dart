import '../../paragraphs/domain/chapter_text.dart';

/// [chapter] with the original in place of each translation, so the reader
/// can show a book read as is (see `books.read_as_is`) the way it shows a
/// translation, and Explain finds the same paragraphs by the same numbers.
ChapterText originalText(ChapterText chapter) => chapter.withParagraphs([
  for (final p in chapter.paragraphs) p.withTranslation(p.source),
]);
