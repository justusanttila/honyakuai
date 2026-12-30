import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/utils/book_id.dart';
import '../../../services/app_logger.dart';
import '../../../services/work_notices.dart';
import '../../account/account_providers.dart';
import '../../account/domain/library_sync.dart';
import '../../books/domain/book_details_service.dart';
import '../../books/presentation/book_providers.dart';
import '../../follow/domain/followed_novel.dart';
import '../../input/domain/syosetu/chapter_numbers.dart';
import '../../translation/presentation/providers/translation_queue_provider.dart';
import '../../translation/presentation/providers/translation_state_provider.dart';
import '../../translation/presentation/providers/web_novel_imports.dart';
import 'reader_providers.dart';

/// Whether opening the last translated chapter of a book gets the next one
/// ready: loaded from its site when it isn't here yet, and translated. Off
/// until the user turns it on, as it uses the AI without asking. Each device
/// has its own choice.
final readsOnProvider = StateNotifierProvider<ReadsOnNotifier, bool>(
  (ref) => ReadsOnNotifier(ref.watch(sharedPreferencesProvider)),
);

class ReadsOnNotifier extends StateNotifier<bool> {
  ReadsOnNotifier(this._prefs) : super(_prefs.getBool(key) ?? false);

  static const key = 'reader_gets_next_chapter';
  final SharedPreferences _prefs;

  void set(bool value) {
    state = value;
    _prefs.setBool(key, value);
  }
}

/// The switch for [readsOnProvider], in Settings and in the reader's own
/// settings.
class ReadsOnSwitch extends ConsumerWidget {
  const ReadsOnSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SwitchListTile(
    key: const Key('reads-on'),
    contentPadding: EdgeInsets.zero,
    title: const Text('Get the next chapter ready'),
    subtitle: const Text(
      'Opening the last translated chapter loads the next one from its site '
      'and translates it, without asking.',
    ),
    value: ref.watch(readsOnProvider),
    onChanged: ref.read(readsOnProvider.notifier).set,
  );
}

/// What is known of the chapter after the last one a book has here.
enum ChapterOnSite {
  /// The novel's site had it when last asked.
  listed,

  /// The story goes on, so there may be one by now.
  possible,
}

/// Whether a book's site has a chapter after the last one here. Null for a
/// book file, for a story read to its end, and while a book's own chapters
/// are still coming from the cloud.
final chapterOnSiteProvider = FutureProvider.autoDispose
    .family<ChapterOnSite?, String>((ref, bookId) async {
      if (!isWebNovelId(bookId)) return null;
      // Only what the answer rests on, not each time the book is touched.
      ref.watch(
        bookProvider(bookId).select(
          (book) => (
            book.value?.sourceUrl,
            book.value?.totalChapters,
            book.value?.storyStatus,
            book.value?.downloadState,
          ),
        ),
      );
      ref.watch(
        readerBookProvider(bookId).select((book) => book.value?.lastIndex),
      );
      final db = ref.watch(databaseProvider);
      final book = await db.booksDao.getBook(bookId);
      if (book == null || novelOf(book) == null || book.downloadState != null) {
        return null;
      }
      final held = await HeldChapters.of(db, bookId);
      if (held == null) return null;
      if ((held.listed ?? 0) > held.last) return ChapterOnSite.listed;
      return switch (book.storyStatus) {
        'finished' || 'short story' => null,
        _ => ChapterOnSite.possible,
      };
    });

/// The chapter after the last one a book has here, on its way from the
/// novel's site.
class AwaitedChapter {
  const AwaitedChapter({
    required this.after,
    this.error,
    this.isThereNone = false,
  });

  /// The place in the book of the last chapter it had, from 0.
  final int after;

  /// Why it could not be loaded; null while it loads.
  final String? error;

  /// Whether the user had the site asked and it has no such chapter yet.
  final bool isThereNone;

  bool get isLoading => error == null && !isThereNone;
}

/// The chapters being loaded for the reader, by book. A novel whose site
/// isn't known to have another chapter is looked up without being here.
final nextChaptersProvider =
    StateNotifierProvider<NextChapters, Map<String, AwaitedChapter>>(
      NextChapters.new,
    );

/// Gets the chapter after the one being read ready, one at a time. It goes on
/// when the reader is closed meanwhile.
class NextChapters extends StateNotifier<Map<String, AwaitedChapter>> {
  NextChapters(this._ref) : super(const {});

  final Ref _ref;

  /// What was begun since the reader opened, so that a chapter that failed or
  /// was stopped isn't begun again and again by itself.
  final _translated = <(String, int)>{};
  final _loadedAfter = <(String, int)>{};
  final _loading = <String>{};

  /// The books whose next chapter the user asked for: they are told how that
  /// goes, whatever comes of it.
  final _asked = <String>{};

  /// The books with a chapter about to be translated, before that shows.
  final _starting = <String>{};

  AppDatabase get _db => _ref.read(databaseProvider);

  /// The reader opened on [bookId]: what failed before may be tried again.
  void readerOpened(String bookId) {
    if (_loading.contains(bookId)) return;
    _translated.removeWhere((tried) => tried.$1 == bookId);
    _loadedAfter.removeWhere((tried) => tried.$1 == bookId);
    _show(bookId, null);
  }

  void _show(String bookId, AwaitedChapter? chapter) {
    if (!mounted || (chapter == null && !state.containsKey(bookId))) return;
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != bookId) key: value,
      bookId: ?chapter,
    };
  }

  /// Translates the chapter at [chapterIndex] of [bookId], title and all,
  /// unless that is under way. When the user [asked] for it, its end is
  /// announced like that of any other translation.
  Future<void> translate(
    String bookId,
    int chapterIndex, {
    bool asked = false,
  }) async {
    if (!_translated.add((bookId, chapterIndex))) return;
    _starting.add(bookId);
    try {
      if (_isUnderWay(bookId, chapterIndex)) return;
      await _afterSync();
      if (!mounted || _isUnderWay(bookId, chapterIndex)) return;
      // Another device's translation may have come with the sync.
      final counts = await _db.paragraphsDao.countsOf(bookId);
      if (!mounted ||
          !counts.any(
            (c) => c.chapterIndex == chapterIndex && !c.isTranslated,
          )) {
        return;
      }
      final (started: _, :problem) = await _ref
          .read(translationQueueProvider.notifier)
          .translateNow(
            bookId: bookId,
            chapterIndices: [chapterIndex],
            first: true,
            automatic: !asked,
          );
      if (problem != null) {
        AppLogger().w('Next chapter: $problem');
        _sayFailed('The next chapter was not translated', problem);
      }
    } catch (e, st) {
      AppLogger().w(
        'Could not translate the next chapter',
        error: e,
        stackTrace: st,
      );
    } finally {
      _starting.remove(bookId);
    }
  }

  /// Tells a user who left the app that they have to do something. A failed
  /// run has its own notification.
  void _sayFailed(String title, String message) => unawaited(
    WorkNotices.instance.show(
      id: WorkNotices.translation,
      title: title,
      message: message,
    ),
  );

  /// Whether a chapter of [bookId] is on its way: being loaded from its site,
  /// or translated or queued for that. Without [chapterIndex] any chapter
  /// counts.
  bool isComing(String bookId, int? chapterIndex) =>
      _loading.contains(bookId) ||
      _starting.contains(bookId) ||
      _isUnderWay(bookId, chapterIndex);

  bool _isUnderWay(String bookId, int? chapterIndex) {
    final run = _ref.read(activeRunProvider);
    if (run?.bookId == bookId &&
        (chapterIndex == null ||
            (run!.pendingChapters?.contains(chapterIndex) ?? false))) {
      return true;
    }
    return _ref
        .read(translationQueueProvider)
        .items
        .any(
          (item) =>
              item.bookId == bookId &&
              !item.isFinished &&
              (chapterIndex == null ||
                  (item.chapterIndices?.contains(chapterIndex) ?? true)),
        );
  }

  /// The user wants the chapter after the one at [after], the last one here:
  /// loads and translates it as [load] does, also when that failed or found
  /// nothing before, and shows how it goes from the start.
  Future<void> request(String bookId, {required int after}) {
    _asked.add(bookId);
    _loadedAfter.removeWhere((tried) => tried.$1 == bookId);
    _show(bookId, AwaitedChapter(after: after));
    return load(bookId);
  }

  /// Loads the chapter after the last one of [bookId] from the novel's site,
  /// and has it translated unless the book is read as is. A book file, or a
  /// novel with nothing more on its site, stays as it is.
  Future<void> load(String bookId) async {
    if (!_loading.add(bookId)) return;
    var again = false;
    int? arrived;
    try {
      final book = await _db.booksDao.getBook(bookId);
      final novel = book == null ? null : novelOf(book);
      if (book == null || novel == null || !isWebNovelId(bookId)) return;
      if (book.downloadState != null) return;
      final before = await HeldChapters.of(_db, bookId);
      if (before == null || !_loadedAfter.add((bookId, before.lastIndex))) {
        return;
      }
      // Otherwise the site may have one by now, but only it can tell.
      final known = (before.listed ?? 0) > before.last;
      // Looked at anew each time, as the user may ask while it is looked for.
      bool shows() => known || _asked.contains(bookId);
      if (!shows() && book.storyStatus == 'finished') return;
      _show(bookId, shows() ? AwaitedChapter(after: before.lastIndex) : null);

      void failed(String error) {
        AppLogger().w('Could not load the next chapter of $bookId: $error');
        _show(
          bookId,
          shows()
              ? AwaitedChapter(after: before.lastIndex, error: error)
              : null,
        );
        if (shows()) {
          _sayFailed('The next chapter was not loaded', error);
        }
      }

      try {
        await _afterSync();
        if (!mounted) return;
        // The sync brought it, or the reader's own Load more does.
        if ((await HeldChapters.of(_db, bookId))?.lastIndex !=
            before.lastIndex) {
          return;
        }
        if (!mounted) return;
        final imports = _ref.read(webNovelImportsProvider.notifier);
        final running = _ref
            .read(webNovelImportsProvider)
            .where((job) => job.running && job.targetBookId == bookId)
            .firstOrNull;
        if (running != null) {
          await imports.ended(running.id);
          final now = await HeldChapters.of(_db, bookId);
          if (now?.lastIndex == before.lastIndex) _show(bookId, null);
          return;
        }
        final link = novel.toString();
        final job = await imports.ended(
          imports.start(
            link,
            (importer, cancel, onProgress) => importer.importFromInput(
              link,
              maxNewEpisodes: 1,
              cancel: cancel,
              onProgress: onProgress,
            ),
            projectId: book.projectId,
            name: book.shownTitle,
            loadsMore: true,
            readAsIs: book.readAsIs,
            quiet: true,
          ),
        );
        if (!mounted) return;
        final now = await HeldChapters.of(_db, bookId);
        if (now == null || now.lastIndex == before.lastIndex) {
          if (job?.stage == WebNovelImportStage.failed) {
            failed(job?.error ?? 'The site did not answer.');
          } else if (job?.result?.missingEpisodes.isNotEmpty ?? false) {
            failed('The site did not give the chapter.');
          } else {
            _show(
              bookId,
              _asked.contains(bookId)
                  ? AwaitedChapter(after: before.lastIndex, isThereNone: true)
                  : null,
            );
          }
          return;
        }
        // One with nothing to read, the author's drawing say, has no page in
        // the reader: the one after it is the next.
        final last = (await _db.paragraphsDao.watchListing(bookId).first).last;
        if (!last.hasText && !(book.readAsIs && last.hasPicture)) {
          again = true;
        } else if (!book.readAsIs) {
          arrived = last.chapterIndex;
        }
      } catch (e) {
        failed('$e');
      }
    } catch (e, st) {
      AppLogger().w(
        'Could not look for the next chapter',
        error: e,
        stackTrace: st,
      );
    } finally {
      _loading.remove(bookId);
    }
    if (!mounted) return;
    if (again) return load(bookId);
    final asked = _asked.remove(bookId);
    if (state[bookId]?.isLoading ?? false) _show(bookId, null);
    if (arrived != null) await translate(bookId, arrived, asked: asked);
  }

  /// How long a sync round may hold the next chapter up.
  static const _syncWait = Duration(minutes: 1);

  /// How old the last sync may be to go by what it brought.
  static const _syncIsFresh = Duration(seconds: 30);

  /// Waits for what the account's other devices did: a chapter one of them
  /// has loaded or translated already comes by sync, and isn't made twice.
  Future<void> _afterSync() async {
    final LibrarySync? sync;
    try {
      sync = await _ref.read(librarySyncProvider.future);
    } catch (_) {
      return;
    }
    if (sync == null || sync.account == null) return;
    final last = sync.lastSynced;
    if (sync.status == LibrarySyncStatus.synced &&
        last != null &&
        DateTime.now().difference(last) < _syncIsFresh) {
      return;
    }
    await sync.syncNow().timeout(_syncWait, onTimeout: () {});
  }
}
