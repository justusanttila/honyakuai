import '../../../../core/database/app_database.dart';
import '../../../../core/utils/book_id.dart';
import 'syosetu_pages.dart';

/// A Narou chapter's number from its page (`…/n9669bk/12/`), or null
/// (Kakuyomu's pages name episodes by id).
int? episodeNumberOf(String? url) {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || uri.host.contains('kakuyomu')) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length < 2) return null;
  return int.tryParse(segments.last);
}

/// The number a web novel's chapter at [index] has on its site when nothing
/// says otherwise: the one in its page's address, or its place in the book.
int impliedSiteNumber(int index, String? url) =>
    episodeNumberOf(url) ?? index + 1;

/// The number [chapter] has on its site. A novel imported from a later
/// chapter starts above 1.
int siteNumberOf(Chapter chapter) =>
    chapter.siteNumber ??
    impliedSiteNumber(chapter.chapterIndex, chapter.sourceUrl);

/// The novel book [bookId] was imported from: its page on the site
/// ([sourceUrl]), or its id. Null for a book file.
SyosetuNovelRef? novelOfBook(String bookId, String? sourceUrl) {
  if (sourceUrl != null) {
    final novel = SyosetuNovelRef.fromUserInput(sourceUrl);
    if (novel != null) return novel;
  }
  return isWebNovelId(bookId)
      ? SyosetuNovelRef.fromUserInput(bookId.substring(bookId.indexOf('-') + 1))
      : null;
}

/// What the library has of a web novel, for an import to go on after.
class HeldChapters {
  const HeldChapters({
    required this.count,
    required this.first,
    required this.last,
    required this.lastIndex,
    this.lastUrl,
    this.listed,
  });

  final int count;

  /// The site's numbers of the first and the last chapter.
  final int first;
  final int last;

  /// The last chapter's place in the book, from 0.
  final int lastIndex;

  /// The last chapter's page. Kakuyomu numbers chapters by their place in
  /// the contents, which moves when the author puts one in between; the
  /// page doesn't.
  final String? lastUrl;

  /// How many chapters the site had when last asked.
  final int? listed;

  /// What [db] has of [bookId]; null when it has none of its chapters.
  static Future<HeldChapters?> of(AppDatabase db, String bookId) async {
    final ends = await db.chaptersDao.endsOf(bookId);
    if (ends == null) return null;
    return HeldChapters(
      count: ends.count,
      first: siteNumberOf(ends.first),
      last: siteNumberOf(ends.last),
      lastIndex: ends.last.chapterIndex,
      lastUrl: ends.last.sourceUrl,
      listed: (await db.booksDao.getBook(bookId))?.totalChapters,
    );
  }
}
