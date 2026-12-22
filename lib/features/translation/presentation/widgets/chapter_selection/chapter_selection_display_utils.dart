import '../../../../../core/database/daos/paragraphs_dao.dart';

/// A row of the chapter list.
class ChapterListItem {
  const ChapterListItem(this.chapter);

  final ChapterCounts chapter;

  /// The chapter's index in the book.
  int get chapterIndex => chapter.chapterIndex;

  String get label => chapter.shownTitle;
}

/// The rows for a book's [chapters].
List<ChapterListItem> chapterListItems(List<ChapterCounts> chapters) => [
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

/// Splits [items] into pages of [pageSize] rows.
List<ChapterListPage> chapterListPages(
  List<ChapterListItem> items, {
  int pageSize = chapterListPageSize,
}) {
  final pages = <ChapterListPage>[];
  for (var start = 0; start < items.length; start += pageSize) {
    final end = (start + pageSize).clamp(0, items.length);
    pages.add(
      ChapterListPage(
        start: start,
        end: end,
        firstChapter: start + 1,
        lastChapter: end,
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
      if (!translated.contains(items[i].chapterIndex)) return p;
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
  final ordered = [for (final item in items) item.chapterIndex];
  final last = to == null ? ordered.length : to.clamp(0, ordered.length);
  return {
    for (var i = from < 1 ? 0 : from - 1; i < last; i++)
      if (!translated.contains(ordered[i])) ordered[i],
  };
}

/// Each row's chapter number, counted from 1 in the list's order (the order
/// range selection counts in) with [offset] added (a web novel imported
/// from a later chapter).
List<String> chapterNumbersOf(List<ChapterListItem> items, int offset) => [
  for (var i = 0; i < items.length; i++) '${offset + i + 1}',
];

/// The titles of the book's chapters in the list's order, the order
/// "Select from chapter" counts in.
List<String> orderedChapterTitles(List<ChapterListItem> items) => [
  for (final item in items) item.label,
];

/// "First title – last title" for the rows of [page], or the one title
/// when the page holds a single chapter; empty for a page of no chapters.
String pageTitleRange(List<ChapterListItem> items, ChapterListPage page) {
  final titles = orderedChapterTitles(items.sublist(page.start, page.end));
  if (titles.isEmpty) return '';
  if (titles.length == 1) return titles.first;
  return '${titles.first} – ${titles.last}';
}
