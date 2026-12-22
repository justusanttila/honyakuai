import '../../../../../core/database/daos/paragraphs_dao.dart';

/// A row of the chapter list: a chapter, or the book's own details.
class ChapterListItem {
  const ChapterListItem(ChapterCounts this.chapter);
  const ChapterListItem.bookDetails() : chapter = null;

  /// Null for the book's details.
  final ChapterCounts? chapter;

  bool get isMetadata => chapter == null;

  /// The chapter's index in the book; null for the book's details.
  int? get chapterIndex => chapter?.chapterIndex;

  String get label =>
      chapter?.shownTitle ?? 'Book Metadata (titles, synopsis, tags)';
}

/// The rows for a book's [chapters]: its details first, then each chapter.
List<ChapterListItem> chapterListItems(List<ChapterCounts> chapters) => [
  if (chapters.isNotEmpty) const ChapterListItem.bookDetails(),
  for (final chapter in chapters) ChapterListItem(chapter),
];

/// Rows per page of the chapter list.
const chapterListPageSize = 50;

/// One page of the chapter list: rows [start] to [end] (exclusive), and
/// the chapters they hold, counted from 1 in the book's order.
class ChapterListPage {
  const ChapterListPage({
    required this.start,
    required this.end,
    required this.firstChapter,
    required this.lastChapter,
  });

  final int start;
  final int end;
  final int firstChapter;
  final int lastChapter;
}

/// Splits [items] into pages of [pageSize] rows. The metadata row, when
/// there is one, counts as a row but holds no chapter.
List<ChapterListPage> chapterListPages(
  List<ChapterListItem> items, {
  int pageSize = chapterListPageSize,
}) {
  final pages = <ChapterListPage>[];
  var counted = 0;
  for (var start = 0; start < items.length; start += pageSize) {
    final end = (start + pageSize).clamp(0, items.length);
    final first = counted + 1;
    counted += items.sublist(start, end).where((i) => !i.isMetadata).length;
    pages.add(
      ChapterListPage(
        start: start,
        end: end,
        firstChapter: first > counted ? counted : first,
        lastChapter: counted,
      ),
    );
  }
  return pages;
}

/// The page holding the first row with a chapter not in [translated], or
/// the last page when every chapter is translated.
int firstUntranslatedPage(
  List<ChapterListPage> pages,
  List<ChapterListItem> items,
  Set<int> translated,
) {
  for (final (p, page) in pages.indexed) {
    for (var i = page.start; i < page.end; i++) {
      final chapter = items[i].chapterIndex;
      if (chapter != null && !translated.contains(chapter)) return p;
    }
  }
  return pages.isEmpty ? 0 : pages.length - 1;
}

/// The untranslated chapters from the [from]th to the [to]th chapter of the
/// book, both included (counted from 1 in the book's order); a null [to]
/// runs to the last chapter.
Set<int> untranslatedChaptersBetween(
  List<ChapterListItem> items,
  Set<int> translated,
  int from,
  int? to,
) {
  final ordered = [for (final item in items) ?item.chapterIndex];
  final last = to == null ? ordered.length : to.clamp(0, ordered.length);
  return {
    for (var i = from < 1 ? 0 : from - 1; i < last; i++)
      if (!translated.contains(ordered[i])) ordered[i],
  };
}

/// Each row's chapter number, counted from 1 in the list's order (the order
/// range selection counts in) with [offset] added (a web novel imported
/// from a later chapter). Null for the metadata row.
List<String?> chapterNumbersOf(List<ChapterListItem> items, int offset) {
  var counted = offset;
  return [for (final item in items) item.isMetadata ? null : '${++counted}'];
}

/// The titles of the book's chapters in the list's order, the order
/// "Select from chapter" counts in.
List<String> orderedChapterTitles(List<ChapterListItem> items) => [
  for (final item in items)
    if (!item.isMetadata) item.label,
];

/// "First title – last title" for the rows of [page], or the one title
/// when the page holds a single chapter; empty for a page of no chapters.
String pageTitleRange(List<ChapterListItem> items, ChapterListPage page) {
  final titles = orderedChapterTitles(items.sublist(page.start, page.end));
  if (titles.isEmpty) return '';
  if (titles.length == 1) return titles.first;
  return '${titles.first} – ${titles.last}';
}
