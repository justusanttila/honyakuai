import 'package:conversation_ui/conversation_ui.dart' show SearchPattern;

import '../../../core/database/app_database.dart';
import '../../paragraphs/data/paragraph_search.dart';
import '../domain/reader_book_builder.dart';
import '../domain/reader_document.dart';

/// Counts what a search finds in chapters of a book, straight from the
/// database, so that their text is never all in memory.
class ReaderSearchSource {
  const ReaderSearchSource(this.db);

  final AppDatabase db;

  /// How many matches of [query] the text of each of [chapters] has, by
  /// their place in the list. Titles are not looked at.
  Future<List<int>> count(
    List<ReaderChapter> chapters,
    String query, {
    required bool original,
  }) async {
    final pattern = SearchPattern.of(query);
    if (pattern == null) return [for (final _ in chapters) 0];
    final ids = [for (final c in chapters) chapterIdOfKey(c.key)];
    final found = await db.shownParagraphs(
      ids.nonNulls.toList(),
      like: likeOf(query),
      original: original,
    );
    return [
      for (final id in ids)
        [
          for (final paragraph in found[id] ?? const [])
            for (final text in readerTexts(paragraph))
              pattern.allMatches(text).length,
        ].fold(0, (a, b) => a + b),
    ];
  }

  /// What lets every paragraph through that [SearchPattern.of] finds
  /// [query] in; null when only looking at all of them would.
  static ({String close, String scattered})? likeOf(String query) {
    final words = query.trim();
    // The Markdown's own marks may be shown or not, depending on what is
    // around them.
    if (words.contains(RegExp(r'[*=^#\[\](){}|]'))) return null;
    // Quote marks and dashes match others of their kind, and a space any
    // stretch of them.
    final open = words.replaceAll(RegExp('[\'’‘ʼ"“”„«»‐‑–—-]'), '_');
    final parts = open.split(RegExp(r'\s+'));
    String inner(String pattern) => pattern.substring(1, pattern.length - 1);
    return (
      close:
          '%${parts.map((p) => inner(LikePattern.containing(p))).join('%')}%',
      scattered:
          '%${parts.map((p) => inner(LikePattern.scattered(p))).join('%')}%',
    );
  }
}
