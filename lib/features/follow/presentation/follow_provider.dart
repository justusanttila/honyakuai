import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../services/app_logger.dart';
import '../../../services/chapter_notices.dart';
import '../../books/domain/book_details_service.dart';
import '../../books/presentation/book_providers.dart';
import '../../input/domain/syosetu/syosetu_importer.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import '../domain/follow_background.dart';
import '../domain/follow_check.dart';
import '../domain/followed_novel.dart';

/// Where the followed novels and what was found are written; tests give
/// their own folder.
final followFilesProvider = Provider<Future<FollowFiles> Function()>(
  (ref) =>
      () async => FollowFiles(await getApplicationSupportDirectory()),
);

final followCheckProvider = Provider<FollowCheck>((ref) => FollowCheck());

final followBackgroundProvider = Provider<FollowBackground>(
  (ref) => const FollowBackground(),
);

/// What tapping Follow came to.
enum FollowOutcome {
  following,

  /// The author hides the novel from search, so its site can't be asked.
  hidden,
}

/// The followed books whose site no longer answers for them.
class FollowState {
  const FollowState({this.hidden = const {}});

  final Set<String> hidden;
}

/// Keeps followed novels checked while the app is open: a few seconds after
/// it starts, every six hours, and when it comes back after that long. New
/// chapters are counted in the library, and loaded where nothing speaks
/// against it. Watched from the app itself, so it runs without any screen.
final followProvider = StateNotifierProvider<Follower, FollowState>(
  Follower.new,
);

class Follower extends StateNotifier<FollowState> {
  Follower(this._ref) : super(const FollowState()) {
    _ref.listen(allBooksProvider, (_, books) {
      final list = books.value;
      if (list != null) unawaited(_listFollowed(list));
    }, fireImmediately: true);
    _start = Timer(startDelay, () => unawaited(check()));
    _timer = Timer.periodic(interval, (_) => unawaited(check()));
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final last = _lastCheck;
        if (last != null && DateTime.now().difference(last) >= interval) {
          unawaited(check());
        }
      },
    );
  }

  final Ref _ref;
  late final Timer _start;
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  DateTime? _lastCheck;
  Future<void>? _checking;
  String? _listed;

  static const interval = Duration(hours: 6);
  static const startDelay = Duration(seconds: 8);

  /// Loaded chapters waiting for a translation from which new ones no
  /// longer load by themselves: there is enough to go on with.
  static const enoughWaiting = 10;

  /// The books that had every chapter of their site loaded once while
  /// followed. Only these load new ones by themselves: a novel imported
  /// halfway would get all the rest instead.
  static const caughtUpKey = 'follow_caught_up';

  @override
  void dispose() {
    _start.cancel();
    _timer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  AppDatabase get _db => _ref.read(databaseProvider);

  /// Follows or stops following [bookId]. A novel its author hides from
  /// search is not followed, since nothing would ever come of it.
  Future<FollowOutcome> setFollowed(String bookId, bool follow) async {
    final books = _db.booksDao;
    if (!follow) {
      await books.setFollowed(bookId, false);
      await _setCaughtUp(bookId, false);
      await _listFollowed(await books.getAllBooks());
      return FollowOutcome.following;
    }
    final book = await books.getBook(bookId);
    final novel = book == null ? null : novelOf(book);
    if (book == null || novel == null) return FollowOutcome.hidden;
    final answer = (await _ref.read(followCheckProvider).ask([
      FollowedNovel(
        bookId: bookId,
        title: book.shownTitle,
        link: novel.toString(),
      ),
    ]))[bookId];
    if (answer?.hidden ?? false) return FollowOutcome.hidden;
    if (answer != null) await _saveFinding(book, answer);
    final total = answer?.total ?? book.totalChapters;
    await books.setFollowed(bookId, true, seen: total);
    await _setCaughtUp(
      bookId,
      total != null && await _loadedUpTo(book) >= total,
    );
    await _listFollowed(await books.getAllBooks());
    unawaited(ChapterNotices.instance.askPermission());
    return FollowOutcome.following;
  }

  /// Asks the sites now. A check already going is waited for instead.
  Future<void> check() =>
      _checking ??= _check().whenComplete(() => _checking = null);

  Future<void> _check() async {
    try {
      final books = await _followed();
      if (books.isEmpty || !mounted) return;
      final files = await _ref.read(followFilesProvider)();
      await _listFollowed(books);
      _lastCheck = DateTime.now();
      final found = await runFollowCheck(
        files,
        _ref.read(followCheckProvider),
        notify: (novel, count) =>
            ChapterNotices.instance.show(novel.bookId, novel.title, count),
      );
      if (!mounted) return;
      // Another account's library may have opened meanwhile: books are
      // read again, by id.
      final hidden = <String>{};
      for (final MapEntry(key: id, value: finding) in found.entries) {
        if (finding.hidden) hidden.add(id);
        final book = await _db.booksDao.getBook(id);
        if (!mounted) return;
        if (book?.followedAt == null) continue;
        // Before the new total is stored: whether it was all loaded.
        if (book!.totalChapters case final before?
            when before > 0 && await _loadedUpTo(book) >= before) {
          await _setCaughtUp(id, true);
        }
        await _saveFinding(book, finding);
        await _loadNew(id);
        if (!mounted) return;
      }
      state = FollowState(hidden: hidden);
    } catch (e, st) {
      AppLogger().w(
        'Checking followed novels failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<List<Book>> _followed() async => [
    for (final book in await _db.booksDao.getAllBooks())
      if (book.followedAt != null) book,
  ];

  /// Writes the list the check works from when it changed, and has the
  /// phone check while the app is closed as long as something is on it.
  Future<void> _listFollowed(List<Book> books) async {
    final novels = [
      for (final book in books)
        if (book.followedAt != null)
          if (novelOf(book) case final novel?)
            FollowedNovel(
              bookId: book.id,
              title: book.shownTitle,
              link: novel.toString(),
              seen: book.seenChapters,
            ),
    ];
    final listed = jsonEncode(novels);
    if (listed == _listed) return;
    final first = _listed == null;
    final wasEmpty = _listed == '[]';
    _listed = listed;
    try {
      final files = await _ref.read(followFilesProvider)();
      await files.writeNovels(novels);
      if (mounted && (first || wasEmpty || novels.isEmpty)) {
        await _ref.read(followBackgroundProvider).schedule(novels.isNotEmpty);
      }
    } on Object catch (e) {
      _listed = null;
      AppLogger().w('Could not list the followed novels', error: e);
    }
  }

  Future<void> _saveFinding(Book book, FollowFinding finding) async {
    final total = finding.total;
    if (total != null && book.followedAt != null) {
      final seen = book.seenChapters;
      // Chapters the author took down don't hide the next new ones.
      if (seen == null || seen > total) {
        await _db.booksDao.markChaptersSeen(book.id, chapters: total);
      }
    }
    if (finding.hidden) return;
    if ((total == null || total == book.totalChapters) &&
        (finding.status == null || finding.status == book.storyStatus) &&
        (finding.latestAt == null ||
            finding.latestAt!.isAtSameMomentAs(
              book.latestChapterAt ?? DateTime(0),
            ))) {
      return;
    }
    await _db.booksDao.saveDetails(
      book.id,
      totalChapters: total,
      storyStatus: finding.status,
      latestChapterAt: finding.latestAt,
    );
  }

  /// The number of the last chapter loaded: more than are stored when the
  /// novel was imported from a later chapter.
  Future<int> _loadedUpTo(Book book) async {
    final stored =
        (await _db.paragraphsDao.watchChapterCounts().first)[book.id]?.stored ??
        0;
    final range = await webNovelChapterRange(book.epubPath);
    return range == null || range.last < stored ? stored : range.last;
  }

  /// Loads [bookId]'s new chapters, so they are ready to translate. Not for
  /// a book that is only in the cloud, whose novel isn't on this device,
  /// that never had all its chapters, or with enough waiting already.
  Future<void> _loadNew(String bookId) async {
    final book = await _db.booksDao.getBook(bookId);
    if (book == null || book.downloadState != null) return;
    final total = book.totalChapters;
    final novel = novelOf(book);
    if (total == null || novel == null || !_caughtUp.contains(bookId)) return;
    if (await webNovelChapterRange(book.epubPath) == null) return;
    if (await _loadedUpTo(book) >= total) return;
    final counts = (await _db.paragraphsDao.watchChapterCounts().first)[bookId];
    if (counts == null) return;
    if (!book.readAsIs && counts.stored - counts.translated >= enoughWaiting) {
      return;
    }
    if (!mounted) return;
    final imports = _ref.read(webNovelImportsProvider);
    if (imports.any((j) => j.running && j.targetBookId == bookId)) return;
    _ref
        .read(webNovelImportsProvider.notifier)
        .start(
          novel.toString(),
          (importer, cancel, onProgress) => importer.importFromInput(
            novel.toString(),
            cancel: cancel,
            onProgress: onProgress,
          ),
          projectId: book.projectId,
          name: book.shownTitle,
          loadsMore: true,
          readAsIs: book.readAsIs,
          quiet: true,
        );
  }

  Set<String> get _caughtUp =>
      (_ref.read(sharedPreferencesProvider).getStringList(caughtUpKey) ??
              const [])
          .toSet();

  Future<void> _setCaughtUp(String bookId, bool caughtUp) async {
    final ids = _caughtUp;
    if (caughtUp ? !ids.add(bookId) : !ids.remove(bookId)) return;
    await _ref
        .read(sharedPreferencesProvider)
        .setStringList(caughtUpKey, ids.toList());
  }
}
