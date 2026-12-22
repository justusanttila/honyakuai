import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/database/app_database.dart';
import '../../books/domain/book_details_service.dart';
import '../../input/domain/syosetu/syosetu_pages.dart';
import '../../input/domain/web_novel_source_refill.dart';

/// How many chapters of a followed [book] came out since the reader last
/// opened it, on any device. 0 for a book that isn't followed.
int newChaptersOf(Book book) {
  final total = book.totalChapters;
  final seen = book.seenChapters;
  if (book.followedAt == null || total == null || seen == null) return 0;
  return total > seen ? total - seen : 0;
}

/// The web novel [book] comes from, or null for a book file.
SyosetuNovelRef? novelOf(Book book) => book.isWebNovel
    ? WebNovelSourceRefill.novelOfBook(book.id, book.sourceUrl)
    : null;

/// One followed novel, with what a check needs to know of it.
class FollowedNovel {
  const FollowedNovel({
    required this.bookId,
    required this.title,
    required this.link,
    this.seen,
  });

  final String bookId;

  /// The title the library shows it under, for the notification.
  final String title;

  /// Its page on its site.
  final String link;

  /// How many chapters the reader knows of; null before any were counted.
  final int? seen;

  SyosetuNovelRef? get novel => SyosetuNovelRef.fromUserInput(link);

  Map<String, dynamic> toJson() => {
    'id': bookId,
    'title': title,
    'link': link,
    'seen': ?seen,
  };

  static FollowedNovel? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final link = json['link'];
    if (id is! String || link is! String) return null;
    return FollowedNovel(
      bookId: id,
      title: '${json['title'] ?? ''}',
      link: link,
      seen: (json['seen'] as num?)?.toInt(),
    );
  }
}

/// What a site said about one followed novel.
class FollowFinding {
  const FollowFinding({
    this.total,
    this.status,
    this.latestAt,
    this.hidden = false,
    this.notified,
  });

  /// Chapters on the site.
  final int? total;

  /// `finished`, `ongoing`, `on hiatus` or `short story`.
  final String? status;
  final DateTime? latestAt;

  /// The site no longer answers for it: its author hid it from search or
  /// deleted it.
  final bool hidden;

  /// The chapter total this device last sent a notification about.
  final int? notified;

  FollowFinding withNotified(int? value) => FollowFinding(
    total: total,
    status: status,
    latestAt: latestAt,
    hidden: hidden,
    notified: value,
  );

  Map<String, dynamic> toJson() => {
    'total': ?total,
    'status': ?status,
    'latest': ?latestAt?.millisecondsSinceEpoch,
    if (hidden) 'hidden': true,
    'notified': ?notified,
  };

  static FollowFinding fromJson(Map<dynamic, dynamic> json) {
    final latest = json['latest'];
    return FollowFinding(
      total: (json['total'] as num?)?.toInt(),
      status: json['status'] as String?,
      latestAt: latest is num
          ? DateTime.fromMillisecondsSinceEpoch(latest.toInt())
          : null,
      hidden: json['hidden'] == true,
      notified: (json['notified'] as num?)?.toInt(),
    );
  }
}

/// The two small files the check for new chapters works from: the followed
/// novels, which only the open app writes, and what was found, which the
/// check writes. The check that runs while the app is closed uses nothing
/// else, so it never opens the library, where a sync or a translation could
/// be writing.
class FollowFiles {
  FollowFiles(this.directory);

  final Directory directory;

  File get _list => File(p.join(directory.path, 'followed_novels.json'));
  File get _found => File(p.join(directory.path, 'followed_found.json'));

  Future<List<FollowedNovel>> novels() async {
    final json = await _read(_list);
    final novels = json is Map ? json['novels'] : null;
    return [
      if (novels is List)
        for (final novel in novels) ?FollowedNovel.fromJson(novel),
    ];
  }

  Future<void> writeNovels(List<FollowedNovel> novels) => _write(_list, {
    'version': 1,
    'novels': [for (final novel in novels) novel.toJson()],
  });

  /// What was found so far, by book id.
  Future<Map<String, FollowFinding>> found() async {
    final json = await _read(_found);
    final books = json is Map ? json['books'] : null;
    return {
      if (books is Map)
        for (final MapEntry(:key, :value) in books.entries)
          if (value is Map) '$key': FollowFinding.fromJson(value),
    };
  }

  Future<void> writeFound(Map<String, FollowFinding> found) => _write(_found, {
    'version': 1,
    'books': {
      for (final MapEntry(:key, :value) in found.entries) key: value.toJson(),
    },
  });

  static Future<Object?> _read(File file) async {
    try {
      return jsonDecode(await file.readAsString());
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Written beside and moved into place, so a reader never sees half.
  static Future<void> _write(File file, Object json) async {
    await file.parent.create(recursive: true);
    final part = File('${file.path}.$pid.part');
    await part.writeAsString(jsonEncode(json), flush: true);
    await part.rename(file.path);
  }
}
