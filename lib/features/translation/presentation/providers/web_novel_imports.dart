import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';

import '../../../../core/language/book_language_detection.dart';
import '../../../../core/language/languages.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/background_work.dart';
import '../../../../services/work_notices.dart';
import '../../../books/presentation/book_titles_jobs.dart';
import '../../../books/data/book_image_store.dart';
import '../../../books/presentation/book_providers.dart';
import '../../../input/domain/syosetu/chapter_numbers.dart';
import '../../../input/domain/syosetu/syosetu_importer.dart';
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';
import '../widgets/syosetu_import_dialog.dart' show syosetuImportDirectory;
import 'chapter_status_provider.dart';

/// Where a web novel import is.
enum WebNovelImportStage {
  /// Reading the table of contents and fetching episodes.
  downloading,

  /// Added to its project.
  done,

  /// Stopped by the user. Downloaded chapters are kept.
  stopped,

  failed,
}

/// One web novel import, which runs on whether or not its dialog is open.
class WebNovelImport {
  const WebNovelImport({
    required this.id,
    required this.label,
    this.name,
    this.loadsMore = false,
    this.stage = WebNovelImportStage.downloading,
    this.progress,
    this.result,
    this.error,
    this.bookId,
    this.otherProject,
  });

  final int id;

  /// The link or file it was started from, until the novel's title is
  /// known.
  final String label;

  /// The book's title when it is known before the download (loading more
  /// chapters of a book).
  final String? name;

  /// Loads more chapters of a book imported before.
  final bool loadsMore;
  final WebNovelImportStage stage;
  final SyosetuImportProgress? progress;
  final SyosetuImportResult? result;

  final String? error;

  /// The book it made or extended, once added.
  final String? bookId;

  /// The series the book already belonged to, when that is not the one
  /// the import was asked to add it to.
  final String? otherProject;

  String get title => name ?? result?.title ?? label;

  /// The book this import makes or extends, as soon as it can be told.
  String? get targetBookId {
    if (bookId != null) return bookId;
    final key =
        result?.novel.fileKey ?? SyosetuNovelRef.fromUserInput(label)?.fileKey;
    return key == null ? null : webNovelBookId(key);
  }

  /// Where a running import is, in a few words: "12 of 40 chapters".
  String get shortProgress {
    final p = progress;
    if (p == null) return 'starting';
    return switch (p.phase) {
      'index' => 'reading the contents',
      'episodes' when p.total > 0 => '${p.done} of ${p.total} chapters',
      'pictures' when p.total > 0 => 'pictures ${p.done} of ${p.total}',
      'writing' => 'saving',
      _ => p.fraction == null ? 'working' : '${(p.fraction! * 100).round()}%',
    };
  }

  bool get running => stage == WebNovelImportStage.downloading;

  WebNovelImport copyWith({
    WebNovelImportStage? stage,
    SyosetuImportProgress? progress,
    SyosetuImportResult? result,
    String? error,
    String? bookId,
    String? otherProject,
  }) => WebNovelImport(
    id: id,
    label: label,
    name: name,
    loadsMore: loadsMore,
    stage: stage ?? this.stage,
    progress: progress ?? this.progress,
    result: result ?? this.result,
    error: error ?? this.error,
    bookId: bookId ?? this.bookId,
    otherProject: otherProject ?? this.otherProject,
  );
}

/// Starts one import of a novel.
typedef WebNovelImportStart =
    Future<SyosetuImportResult> Function(
      SyosetuImporter importer,
      SyosetuCancelToken cancel,
      void Function(SyosetuImportProgress) onProgress,
    );

/// Makes the importer an import uses; tests replace it.
final syosetuImporterFactoryProvider =
    Provider<Future<SyosetuImporter> Function()>(
      (ref) =>
          () async => SyosetuImporter(
            fetch: dioSyosetuFetch(),
            workDir: await syosetuImportDirectory(),
          ),
    );

/// The web novel imports of this session, newest last. They run apart from
/// any dialog, so the app can be used (and translate) meanwhile.
final webNovelImportsProvider =
    StateNotifierProvider<WebNovelImports, List<WebNovelImport>>(
      (ref) => WebNovelImports(ref),
    );

class WebNovelImports extends StateNotifier<List<WebNovelImport>> {
  WebNovelImports(this._ref) : super(const []);

  final Ref _ref;
  final _cancels = <int, SyosetuCancelToken>{};
  final _ends = <int, Completer<WebNovelImport?>>{};
  var _nextId = 1;

  /// The running imports the app started itself.
  final _quiet = <int>{};

  WebNovelImport? byId(int id) =>
      state.where((job) => job.id == id).firstOrNull;

  /// Starts an import and returns its id. The novel is added to series
  /// [projectId], or to a new series of its own when that is null. A novel
  /// imported before stays in its series either way.
  /// [name] is the book's title when it is known already, and [loadsMore]
  /// marks loading more chapters of a book imported before. With [readAsIs]
  /// the novel is read untranslated. [englishTitle] becomes the book's
  /// title when it has none and the app translates into English. A [quiet]
  /// import, one the app started itself, leaves the list when it ends and
  /// sends no notification.
  ///
  /// Two imports of one novel at once would each add the same chapters. So
  /// while one runs, its id is returned instead. Only one that is being
  /// stopped, or a [quiet] one, which loads no more than a few, is followed
  /// by the new one.
  int start(
    String label,
    WebNovelImportStart run, {
    int? projectId,
    String? name,
    bool loadsMore = false,
    bool readAsIs = false,
    String? englishTitle,
    bool quiet = false,
  }) {
    final target = WebNovelImport(id: 0, label: label).targetBookId;
    final going = target == null
        ? null
        : state
              .where((job) => job.running && job.targetBookId == target)
              .lastOrNull;
    final follows =
        going != null &&
        ((_cancels[going.id]?.isCancelled ?? false) ||
            !quiet && _quiet.contains(going.id));
    if (going != null && !follows) {
      return going.id;
    }
    final id = _nextId++;
    if (quiet) _quiet.add(id);
    final cancel = SyosetuCancelToken();
    _cancels[id] = cancel;
    _ends[id] = Completer();
    state = [
      ...state,
      WebNovelImport(id: id, label: label, name: name, loadsMore: loadsMore),
    ];
    unawaited(
      _run(
        id,
        cancel,
        run,
        projectId,
        readAsIs: readAsIs,
        englishTitle: englishTitle,
        quiet: quiet,
        after: going == null ? null : ended(going.id),
      ),
    );
    return id;
  }

  /// Import [id] as it ended, also a quiet one, which has left the list by
  /// then. Null when it isn't running.
  Future<WebNovelImport?> ended(int id) async => _ends[id]?.future;

  /// Stops a download. Episodes fetched so far are kept for the next try.
  void cancel(int id) => _cancels[id]?.cancel();

  /// Stops every running download and waits until each has ended, keeping
  /// the episodes fetched so far: signing out does this before the
  /// account's library closes.
  Future<void> stopAll() async {
    for (final cancel in _cancels.values) {
      cancel.cancel();
    }
    for (var i = 0; i < 100 && _cancels.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Removes a finished import from the list.
  void dismiss(int id) {
    final job = byId(id);
    if (job == null || job.running) return;
    state = [
      for (final j in state)
        if (j.id != id) j,
    ];
  }

  /// Removes every import that has ended, however it went. Running ones
  /// stay.
  void clearFinished() => state = [
    for (final job in state)
      if (job.running) job,
  ];

  void _update(int id, WebNovelImport Function(WebNovelImport) change) {
    if (!mounted) return;
    state = [for (final j in state) j.id == id ? change(j) : j];
  }

  /// Keeps the app's background notice up with every running import.
  void _holdBackgroundWork(int id) {
    final job = byId(id);
    final fraction = job?.progress?.fraction;
    BackgroundWork.instance.hold(
      _workKey(id),
      fraction == null
          ? 'Importing a web novel'
          : 'Importing a web novel: ${(fraction * 100).round()}%',
    );
  }

  final _workKeys = <int, Object>{};
  Object _workKey(int id) => _workKeys.putIfAbsent(id, Object.new);

  Future<void> _run(
    int id,
    SyosetuCancelToken cancel,
    WebNovelImportStart run,
    int? projectId, {
    bool readAsIs = false,
    String? englishTitle,
    bool quiet = false,
    Future<void>? after,
  }) async {
    _holdBackgroundWork(id);
    final arrivals = _Arrivals();

    // Chapters go in as they come, even while the book is being translated:
    // a run translates the batches it was started with, and the new ones
    // come after them, so they can be read, chosen or queued at once.
    Future<void> store(SyosetuImportResult result) async {
      await _store(result, arrivals);
      if (arrivals.bookAdded) return;
      arrivals.otherProject = await _addBook(
        result,
        projectId,
        readAsIs: readAsIs,
        englishTitle: englishTitle,
      );
      arrivals.bookAdded = true;
    }

    // What an import that ends early had downloaded and not stored yet.
    Future<bool> storeRest() async {
      final latest = arrivals.latest;
      if (latest == null) return false;
      try {
        await store(latest);
        await arrivals.importer?.clearPages(latest.novel);
      } catch (e) {
        AppLogger().w('Could not store the last chapters downloaded: $e');
      }
      return arrivals.stored > 0;
    }

    try {
      await after;
      final importer = await _ref.read(syosetuImporterFactoryProvider)();
      arrivals.importer = importer;
      importer
        ..held = _held
        ..onChapter = (soFar) async {
          arrivals.take(soFar);
          _update(id, (j) => j.copyWith(result: soFar.withoutText()));
          await store(soFar);
        };
      final result = await run(importer, cancel, (progress) {
        _update(id, (j) => j.copyWith(progress: progress));
        _holdBackgroundWork(id);
      });
      _update(id, (j) => j.copyWith(result: result.withoutText()));

      final bookId = webNovelBookId(result.novel.fileKey);
      await store(result);
      await importer.clearPages(result.novel);
      if (arrivals.stored > 0) await _settleLanguage(bookId);
      await _storePictures(id, bookId, cancel);
      _update(
        id,
        (j) => j.copyWith(
          stage: WebNovelImportStage.done,
          bookId: bookId,
          otherProject: arrivals.otherProject,
        ),
      );
      if (quiet) return;
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.syosetuImport,
          title: result.title,
          message: result.keptEpisodes > 0
              ? '${result.addedEpisodes} more chapters loaded from '
                    '${result.novel.siteName}.'
              : '${result.episodeCount} chapters imported from '
                    '${result.novel.siteName}.',
        ),
      );
    } on SyosetuImportCancelled {
      final kept = await storeRest();
      _update(
        id,
        (j) => j.copyWith(
          stage: WebNovelImportStage.stopped,
          error: arrivals.bookGone
              ? 'Import stopped, because the book was deleted.'
              : kept
              ? 'Import stopped. The chapters loaded so far are in the book, '
                    'and loading more goes on after them.'
              : 'Import stopped before any chapter was loaded.',
        ),
      );
    } catch (e, st) {
      AppLogger().w('Syosetu import failed', error: e, stackTrace: st);
      await storeRest();
      _update(
        id,
        (j) => j.copyWith(stage: WebNovelImportStage.failed, error: '$e'),
      );
      if (quiet) return;
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.syosetuImport,
          title: 'Import stopped',
          message:
              'Open HonyakuAI to run it again. Downloaded chapters '
              'are kept.',
        ),
      );
    } finally {
      if (arrivals.stored > 0 && mounted) {
        _ref.read(bookStructureRevisionProvider.notifier).state++;
      }
      _cancels.remove(id);
      _quiet.remove(id);
      BackgroundWork.instance.release(_workKey(id));
      _workKeys.remove(id);
      _ends.remove(id)?.complete(mounted ? byId(id) : null);
      if (quiet && mounted) dismiss(id);
    }
  }

  /// Puts the novel in its series and looks up what its page shows, once
  /// its first chapters are stored. Returns the series it already belonged
  /// to, when that is another one than asked for.
  Future<String?> _addBook(
    SyosetuImportResult result,
    int? projectId, {
    required bool readAsIs,
    String? englishTitle,
  }) async {
    final bookId = webNovelBookId(result.novel.fileKey);
    String? otherProject;
    try {
      await _ref
          .read(projectControllerProvider)
          .addNovel(
            projectId,
            bookId: bookId,
            title: result.title,
            readAsIs: readAsIs,
          );
    } on BookInOtherProjectException catch (e) {
      otherProject = e.projectName;
    }
    if (!readAsIs) await _keepTitle(bookId, englishTitle);
    await _recordDetails(bookId, result);
    return otherProject;
  }

  /// Looks at the book's language again when the first chapter, a few lines
  /// of greeting perhaps, didn't make it clear.
  Future<void> _settleLanguage(String bookId) async {
    final db = _ref.read(databaseProvider);
    final book = await db.booksDao.getBook(bookId);
    if (book == null || Languages.isKnown(book.language)) return;
    final prefs = _ref.read(sharedPreferencesProvider);
    await prefs.remove(BookLanguageDetection.prefsKey(bookId));
    await BookLanguageDetection.ensure(db, prefs, bookId);
  }

  /// Gives a novel imported from the library chat the English title its
  /// card had, so it is never in the library under a title the reader can't
  /// read. A title it has already stays.
  Future<void> _keepTitle(String bookId, String? title) async {
    if (title == null || title.trim().isEmpty) return;
    if (Languages.baseOf(_ref.read(targetLanguageProvider)) !=
        Languages.english) {
      return;
    }
    final books = _ref.read(databaseProvider).booksDao;
    final book = await books.getBook(bookId);
    if (book == null || (book.translatedTitle ?? '').trim().isNotEmpty) return;
    await books.setTranslatedTitle(bookId, title.trim());
  }

  /// Notes how many chapters the novel has, then looks up its synopsis
  /// and tags in the background.
  Future<void> _recordDetails(String bookId, SyosetuImportResult result) async {
    final details = _ref.read(bookDetailsServiceProvider);
    try {
      await details.recordImport(bookId, result.listedEpisodes);
    } catch (e) {
      AppLogger().w('Could not store the chapter total: $e');
    }
    unawaited(
      details
          .refresh(bookId)
          .then<void>(
            (_) {},
            onError: (Object e) =>
                AppLogger().w('Could not look up the novel\'s details: $e'),
          )
          // After its synopsis is there, so the title fits the story.
          .then((_) {
            if (result.keptEpisodes == 0 && mounted) {
              _ref.read(bookTitlesProvider.notifier).onBookAdded(bookId);
            }
          }),
    );
  }

  /// Downloads the novel's pictures that are not stored yet, so it reads
  /// and exports with them offline. Stopping the import stops this too;
  /// the book stays added, and missing pictures come with the next update.
  Future<void> _storePictures(
    int id,
    String bookId,
    SyosetuCancelToken cancel,
  ) async {
    try {
      final outcome = await _ref
          .read(bookImageStoreProvider)
          .storeFromWeb(
            bookId,
            cancelled: () => cancel.isCancelled,
            onProgress: (done, total) {
              _update(
                id,
                (j) => j.copyWith(
                  progress: SyosetuImportProgress(
                    'pictures',
                    done,
                    total,
                    'Downloading pictures: $done of $total',
                  ),
                ),
              );
              _holdBackgroundWork(id);
            },
          );
      if (outcome.failed > 0) {
        AppLogger().w(
          '${outcome.failed} of ${outcome.missing} pictures of $bookId '
          'could not be downloaded',
        );
      }
    } catch (e) {
      AppLogger().w('Could not download the pictures of $bookId: $e');
    }
  }

  /// What the library has of [bookId]. A novel whose chapters are only in
  /// the cloud would get them a second time.
  Future<HeldChapters?> _held(String bookId) async {
    final db = _ref.read(databaseProvider);
    final book = await db.booksDao.getBook(bookId);
    if (book?.downloadState != null) {
      throw SyosetuImportException(
        'This novel is in your library, but only in the cloud. Open its page '
        'to download it here first.',
      );
    }
    return HeldChapters.of(db, bookId);
  }

  /// Stores the chapters waiting in [arrivals], after the ones the book has.
  /// Those stay as they are, with their translation. The book may be deleted
  /// between two chapters: the import then stops rather than bring it back.
  Future<void> _store(SyosetuImportResult result, _Arrivals arrivals) async {
    if (arrivals.waiting.isEmpty) return;
    final bookId = webNovelBookId(result.novel.fileKey);
    if (arrivals.stored > 0 &&
        await _ref.read(databaseProvider).booksDao.getBook(bookId) == null) {
      arrivals.bookGone = true;
      arrivals.waiting.clear();
      throw SyosetuImportCancelled();
    }
    final held = await _held(bookId);
    final parsed = await result
        .withText([...arrivals.waiting])
        .parsed(from: held == null ? 0 : held.lastIndex + 1);
    final repository = _ref.read(translationRepositoryProvider);
    if (arrivals.stored > 0) {
      await repository.addChapters(bookId: bookId, chapters: parsed.chapters);
    } else {
      await repository.saveChaptersBulk(
        bookId: bookId,
        chapters: parsed.chapters,
        bookMetadata: {
          'title': parsed.title,
          'author': parsed.author,
          'sourceUrl': ?parsed.sourceUrl,
        },
      );
    }
    arrivals.wereStored();
  }
}

/// The chapters of one import between their download and the library.
class _Arrivals {
  SyosetuImporter? importer;

  /// The import as far as it has come.
  SyosetuImportResult? latest;

  /// Downloaded, and not stored yet.
  final waiting = <(int, SyosetuEpisode)>[];

  /// How many this import has stored.
  var stored = 0;

  /// Whether the book has its series and details.
  var bookAdded = false;
  String? otherProject;

  /// Whether the book was deleted while its chapters were loading.
  var bookGone = false;

  void take(SyosetuImportResult soFar) {
    latest = soFar;
    waiting.addAll(soFar.episodes);
  }

  void wereStored() {
    stored += waiting.length;
    waiting.clear();
  }
}
