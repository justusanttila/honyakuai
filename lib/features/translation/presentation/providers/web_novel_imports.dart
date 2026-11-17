import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../services/app_logger.dart';
import '../../../../services/background_work.dart';
import '../../../../services/work_notices.dart';
import '../../../books/presentation/book_providers.dart';
import '../../../input/domain/syosetu/syosetu_importer.dart';
import '../../../input/domain/syosetu_html_parser.dart';
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';
import '../../domain/services/book_chapter_appender.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';
import '../widgets/syosetu_import_dialog.dart' show syosetuImportDirectory;
import 'chapter_status_provider.dart';
import 'translation_state_provider.dart';

/// Where a web novel import is.
enum WebNovelImportStage {
  /// Reading the table of contents and fetching episodes.
  downloading,

  /// Downloaded; the book is being translated, so its new chapters wait
  /// for the run to finish.
  waitingForRun,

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
    this.stage = WebNovelImportStage.downloading,
    this.progress,
    this.result,
    this.appended,
    this.error,
    this.bookId,
    this.otherProject,
  });

  final int id;

  /// The link or file it was started from, until the novel's title is
  /// known.
  final String label;
  final WebNovelImportStage stage;
  final SyosetuImportProgress? progress;
  final SyosetuImportResult? result;

  /// What adding new episodes did to a book that was imported before.
  final AppendChaptersOutcome? appended;
  final String? error;

  /// The book it made or extended, once added.
  final String? bookId;

  /// The project the book already belonged to, when that is not the one
  /// the import was started in.
  final String? otherProject;

  String get title => result?.title ?? label;

  bool get running =>
      stage == WebNovelImportStage.downloading ||
      stage == WebNovelImportStage.waitingForRun;

  WebNovelImport copyWith({
    WebNovelImportStage? stage,
    SyosetuImportProgress? progress,
    SyosetuImportResult? result,
    AppendChaptersOutcome? appended,
    String? error,
    String? bookId,
    String? otherProject,
  }) => WebNovelImport(
    id: id,
    label: label,
    stage: stage ?? this.stage,
    progress: progress ?? this.progress,
    result: result ?? this.result,
    appended: appended ?? this.appended,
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
  var _nextId = 1;

  WebNovelImport? byId(int id) =>
      state.where((job) => job.id == id).firstOrNull;

  /// Starts an import into the open project and returns its id.
  int start(String label, WebNovelImportStart run) {
    final id = _nextId++;
    final cancel = SyosetuCancelToken();
    _cancels[id] = cancel;
    state = [...state, WebNovelImport(id: id, label: label)];
    unawaited(_run(id, cancel, run));
    return id;
  }

  /// Stops a download. Episodes fetched so far are kept for the next try.
  void cancel(int id) => _cancels[id]?.cancel();

  /// Removes a finished import from the list.
  void dismiss(int id) {
    final job = byId(id);
    if (job == null || job.running) return;
    state = [
      for (final j in state)
        if (j.id != id) j,
    ];
  }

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
      job?.stage == WebNovelImportStage.waitingForRun
          ? 'Web novel downloaded, waiting for the translation'
          : fraction == null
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
  ) async {
    // The book goes to the project that was open when the import started.
    final projectId = _ref.read(currentProjectIdProvider);
    _holdBackgroundWork(id);
    try {
      final importer = await _ref.read(syosetuImporterFactoryProvider)();
      final result = await run(importer, cancel, (progress) {
        _update(id, (j) => j.copyWith(progress: progress));
        _holdBackgroundWork(id);
      });
      _update(id, (j) => j.copyWith(result: result));

      // Chapters can't change under a run translating the book, so the
      // new ones wait for it.
      final bookId = bookIdForPath(result.outputPath);
      if (_ref.read(activeRunProvider)?.bookId == bookId) {
        _update(id, (j) => j.copyWith(stage: WebNovelImportStage.waitingForRun));
        _holdBackgroundWork(id);
        await _runLeaves(bookId);
      }

      final appended = await _extendBook(result.outputPath);
      final controller = _ref.read(projectControllerProvider);
      String? otherProject;
      try {
        await controller.addFileTo(
          projectId ??
              await _ref.read(databaseProvider).projectsDao.ensureProject(),
          result.outputPath,
          inputStyle: 'syosetu_html',
        );
      } on BookInOtherProjectException catch (e) {
        otherProject = e.projectName;
      }
      await _recordDetails(bookId, result);
      if (appended is ChaptersAppended && appended.added > 0) {
        _ref.read(bookStructureRevisionProvider.notifier).state++;
      }
      _update(
        id,
        (j) => j.copyWith(
          stage: WebNovelImportStage.done,
          appended: appended,
          bookId: bookId,
          otherProject: otherProject,
        ),
      );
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
      _update(
        id,
        (j) => j.copyWith(
          stage: WebNovelImportStage.stopped,
          error:
              'Import stopped. Downloaded chapters are kept, so running it '
              'again picks up where it left off.',
        ),
      );
    } catch (e, st) {
      AppLogger().w('Syosetu import failed', error: e, stackTrace: st);
      _update(
        id,
        (j) => j.copyWith(stage: WebNovelImportStage.failed, error: '$e'),
      );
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
      _cancels.remove(id);
      BackgroundWork.instance.release(_workKey(id));
      _workKeys.remove(id);
    }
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
      details.refresh(bookId).then<void>(
        (_) {},
        onError: (Object e) =>
            AppLogger().w('Could not look up the novel\'s details: $e'),
      ),
    );
  }

  /// Waits until no run is translating [bookId].
  Future<void> _runLeaves(String bookId) async {
    final left = Completer<void>();
    final sub = _ref.listen<ActiveRun?>(activeRunProvider, (_, run) {
      if (run?.bookId != bookId && !left.isCompleted) left.complete();
    });
    try {
      await left.future;
    } finally {
      sub.close();
    }
  }

  /// Adds chapters that the file now has after the ones a loaded book
  /// already has, keeping its translation.
  Future<AppendChaptersOutcome?> _extendBook(String path) async {
    try {
      final parsed = await SyosetuHtmlParser().parse(path);
      return await appendNewChapters(
        repository: _ref.read(translationRepositoryProvider),
        bookId: bookIdForPath(path),
        parsed: parsed,
        maxBatchChars: BatchSizing.batchChars(
          _ref.read(translationContextSettingsProvider).contextLength,
        ),
      );
    } catch (e, st) {
      AppLogger().w(
        'Could not add the new chapters to the book',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }
}
