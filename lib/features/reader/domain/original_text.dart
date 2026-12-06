import '../../review/domain/batch_document.dart';
import '../../translation/domain/services/html_processor.dart';
import '../../translation/domain/services/markdown_converter.dart';
import '../../translation/domain/services/paragraph_joins.dart';
import 'reader_book_builder.dart';

/// A stored batch's original text as a [BatchDocument] whose "translation"
/// is the original itself, so the reader can show a book read as is (see
/// `books.read_as_is`) the way it shows a translation, and Explain finds
/// the same paragraphs by the same numbers.
///
/// Pages are made the way a batch is made ready for translation (one line
/// per paragraph, broken lines joined by hand kept joined), without the
/// changes made only for the model. Picture-only and empty pages are kept
/// as the original, as in a translated batch.
BatchDocument originalDocument(int batchIndex, String originalText) {
  final html = splitStoredPages(originalText);
  final pages = [
    for (final page in html)
      ParagraphJoins.apply(
        MarkdownConverter.htmlToMarkdown(page.replaceAll('\r', '')),
        manual: ParagraphJoins.read(page),
      ),
  ];
  return BatchDocument(
    batchIndex: batchIndex,
    sourcePages: pages,
    translatedPages: [
      for (var i = 0; i < pages.length; i++)
        HtmlProcessor.isImageOnlyContent(html[i]) || pages[i].trim().isEmpty
            ? null
            : pages[i],
    ],
  );
}
