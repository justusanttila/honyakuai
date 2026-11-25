import '../../../../../services/app_logger.dart';
import '../../../../translation/data/models/translation_batch.dart';

class ChapterSelectionDisplayItem {
  final bool isBatchLevel;
  final bool isMetadata;
  final String label;
  final TranslationBatch? batch;
  final List<TranslationBatch> batches;
  final List<int> chapterIndices;

  ChapterSelectionDisplayItem({
    required this.isBatchLevel,
    this.isMetadata = false,
    required this.label,
    this.batch,
    this.batches = const [],
    required this.chapterIndices,
  });
}

/// Parse chapter index from chapter ID.
/// Handles formats: ch_000, front_000, ch_000_part_1, chapter_X, page_X.
int? parseChapterIndex(String chapterId) {
  try {
    final cleanId = chapterId.split('_part_').first;
    final match = RegExp(r'(?:ch_|front_|chapter_|page_)?(\d+)').firstMatch(cleanId);
    if (match != null && match.group(1) != null) {
      return int.parse(match.group(1)!);
    }

    return int.tryParse(cleanId);
  } catch (e) {
    AppLogger().w('Failed to parse chapter index from ID: $chapterId');
    return null;
  }
}

List<ChapterSelectionDisplayItem> groupItemsForDisplay(
  List<TranslationBatch> batches,
) {
  final items = <ChapterSelectionDisplayItem>[];

  final chapterToBatches = <int, List<TranslationBatch>>{};
  final batchToChapters = <TranslationBatch, List<int>>{};

  for (final batch in batches) {
    final chapterIndices = <int>[];
    for (final chapter in batch.chapters) {
      final index = parseChapterIndex(chapter.id);
      if (index != null) {
        chapterIndices.add(index);
        chapterToBatches.putIfAbsent(index, () => []).add(batch);
      }
    }
    batchToChapters[batch] = chapterIndices.toSet().toList();
  }

  final processedChapters = <int>{};
  final processedBatches = <TranslationBatch>{};

  for (final batch in batches) {
    if (batch.batchType == 'metadata') {
      items.add(ChapterSelectionDisplayItem(
        isBatchLevel: false,
        isMetadata: true,
        label: batch.label,
        batch: batch,
        chapterIndices: const [],
      ));
      processedBatches.add(batch);
    }
  }

  for (final batch in batches) {
    if (processedBatches.contains(batch)) continue;

    final chapterIndices = batchToChapters[batch] ?? [];

    if (chapterIndices.length > 1) {
      items.add(ChapterSelectionDisplayItem(
        isBatchLevel: true,
        label: batch.label,
        batch: batch,
        chapterIndices: chapterIndices,
      ));
      processedBatches.add(batch);
      processedChapters.addAll(chapterIndices);
    } else if (chapterIndices.length == 1) {
      final chapterIndex = chapterIndices.first;

      if (processedChapters.contains(chapterIndex)) continue;

      final batchesForChapter = chapterToBatches[chapterIndex] ?? [];

      if (batchesForChapter.length > 1) {
        final firstChapter = batch.chapters.firstWhere(
          (ch) => parseChapterIndex(ch.id) == chapterIndex,
        );

        items.add(ChapterSelectionDisplayItem(
          isBatchLevel: false,
          label: firstChapter.title,
          chapterIndices: [chapterIndex],
          batches: batchesForChapter,
        ));

        processedChapters.add(chapterIndex);
        processedBatches.addAll(batchesForChapter);
      } else {
        final chapter = batch.chapters.first;
        items.add(ChapterSelectionDisplayItem(
          isBatchLevel: false,
          label: chapter.title,
          chapterIndices: [chapterIndex],
          batches: [batch],
        ));

        processedChapters.add(chapterIndex);
        processedBatches.add(batch);
      }
    }
  }

  return items;
}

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
  List<ChapterSelectionDisplayItem> items, {
  int pageSize = chapterListPageSize,
}) {
  final pages = <ChapterListPage>[];
  var counted = 0;
  for (var start = 0; start < items.length; start += pageSize) {
    final end = (start + pageSize).clamp(0, items.length);
    final first = counted + 1;
    for (var i = start; i < end; i++) {
      if (!items[i].isMetadata) counted += items[i].chapterIndices.length;
    }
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
  List<ChapterSelectionDisplayItem> items,
  Set<int> translated,
) {
  for (var p = 0; p < pages.length; p++) {
    for (var i = pages[p].start; i < pages[p].end; i++) {
      final item = items[i];
      if (item.isMetadata) continue;
      if (item.chapterIndices.any((c) => !translated.contains(c))) return p;
    }
  }
  return pages.isEmpty ? 0 : pages.length - 1;
}

/// The untranslated chapters from the [from]th chapter of the book on
/// (counted from 1 in the book's order), for skipping ones already read.
Set<int> untranslatedChaptersFrom(
  List<ChapterSelectionDisplayItem> items,
  Set<int> translated,
  int from,
) => untranslatedChaptersBetween(items, translated, from, null);

/// The untranslated chapters from the [from]th to the [to]th chapter of the
/// book, both included (counted from 1 in the book's order); a null [to]
/// runs to the last chapter.
Set<int> untranslatedChaptersBetween(
  List<ChapterSelectionDisplayItem> items,
  Set<int> translated,
  int from,
  int? to,
) {
  final ordered = <int>[
    for (final item in items)
      if (!item.isMetadata) ...item.chapterIndices,
  ];
  final last = to == null ? ordered.length : to.clamp(0, ordered.length);
  final result = <int>{};
  for (var i = from - 1; i < last; i++) {
    if (i < 0) continue;
    if (!translated.contains(ordered[i])) result.add(ordered[i]);
  }
  return result;
}

/// Each row's place in the book: the first and last chapter it holds,
/// counted from 1 in the list's order (the order range selection counts
/// in). Null for the metadata row.
List<({int first, int last})?> chapterNumbersOf(
  List<ChapterSelectionDisplayItem> items,
) {
  var counted = 0;
  return [
    for (final item in items)
      if (item.isMetadata || item.chapterIndices.isEmpty)
        null
      else
        (first: counted + 1, last: counted += item.chapterIndices.length),
  ];
}

/// "12" or "12–15": the number shown at the start of a chapter row, with
/// [offset] added (a web novel imported from a later chapter).
String? chapterNumberLabel(({int first, int last})? numbers, int offset) {
  if (numbers == null) return null;
  final first = numbers.first + offset;
  final last = numbers.last + offset;
  return first == last ? '$first' : '$first–$last';
}

/// The titles of the book's chapters in the list's order, the order
/// "Select from chapter" counts in.
List<String> orderedChapterTitles(List<ChapterSelectionDisplayItem> items) => [
  for (final item in items)
    if (!item.isMetadata) ..._titlesOf(item),
];

List<String> _titlesOf(ChapterSelectionDisplayItem item) {
  if (item.isBatchLevel && item.batch != null) {
    final byIndex = {
      for (final c in item.batch!.chapters) parseChapterIndex(c.id): c.title,
    };
    return [for (final i in item.chapterIndices) byIndex[i] ?? item.label];
  }
  return [for (final _ in item.chapterIndices) item.label];
}

/// "First title – last title" for the rows of [page], or the one title
/// when the page holds a single chapter; empty for a page of no chapters.
String pageTitleRange(
  List<ChapterSelectionDisplayItem> items,
  ChapterListPage page,
) {
  final titles = orderedChapterTitles(items.sublist(page.start, page.end));
  if (titles.isEmpty) return '';
  if (titles.length == 1) return titles.first;
  return '${titles.first} – ${titles.last}';
}
