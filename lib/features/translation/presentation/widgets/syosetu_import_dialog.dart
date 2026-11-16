import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../../core/providers/settings_provider.dart';
import '../../../../core/providers/translation_providers.dart';
import '../../../../core/utils/book_id.dart';
import '../../../../core/utils/platform_files.dart';
import '../../../../services/background_work.dart';
import '../../../../services/work_notices.dart';
import '../../../../services/app_logger.dart';
import '../../../input/domain/syosetu/syosetu_importer.dart';
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../../../input/domain/syosetu_html_parser.dart';
import '../../domain/services/book_chapter_appender.dart';
import '../../domain/session/batch_sizing.dart';
import '../../domain/session/translation_context_settings.dart';
import '../providers/chapter_status_provider.dart';
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';

/// Folder holding downloaded episodes and the combined input files.
Future<Directory> syosetuImportDirectory() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'HonyakuAI', 'syosetu'));
  await dir.create(recursive: true);
  return dir;
}

/// How many episodes a sample import takes, and how many "load more" adds.
const defaultSyosetuEpisodeBatch = 10;

/// Asks for a Syosetu or Kakuyomu link (or a saved page), downloads the first episodes
/// (or all of them) and adds the result to the open project as a book.
/// With [initialInput] (a novel imported before) it loads more episodes
/// into that book.
Future<void> showSyosetuImportDialog(
  BuildContext context, {
  String? initialInput,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => SyosetuImportDialog(initialInput: initialInput),
  );
}

/// The novel a book made by a Syosetu import comes from, read from its
/// file; `null` for any other book.
Future<SyosetuNovelRef?> syosetuNovelOfFile(String? path) async {
  if (path == null || !path.toLowerCase().endsWith('.html')) return null;
  final file = File(path);
  try {
    if (!await file.exists()) return null;
    final html = await file.readAsString();
    if (!html.contains(listedEpisodesMeta) && !html.contains('data-episode=')) {
      return null;
    }
    return SyosetuNovelRef.fromHtml(html);
  } catch (_) {
    return null;
  }
}

class SyosetuImportDialog extends ConsumerStatefulWidget {
  const SyosetuImportDialog({super.key, this.initialInput});

  final String? initialInput;

  @override
  ConsumerState<SyosetuImportDialog> createState() =>
      _SyosetuImportDialogState();
}

class _SyosetuImportDialogState extends ConsumerState<SyosetuImportDialog> {
  late final _controller = TextEditingController(text: widget.initialInput);
  final _countController = TextEditingController(
    text: '$defaultSyosetuEpisodeBatch',
  );

  /// Whether to stop after the first (or next) few episodes.
  bool _limited = true;

  /// The earlier import of the novel typed in, if there is one.
  SyosetuCombinedFile? _previous;
  String? _previousFor;

  /// What adding the new episodes did to the book.
  AppendChaptersOutcome? _appended;

  SyosetuCancelToken? _cancel;
  SyosetuImportProgress? _progress;
  String? _error;
  SyosetuImportResult? _result;

  bool get _running => _cancel != null;

  /// Names this import to [BackgroundWork], which keeps it going with the
  /// app in the background.
  final _workKey = Object();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_lookUpPrevious);
    _lookUpPrevious();
  }

  @override
  void dispose() {
    _cancel?.cancel();
    _controller.dispose();
    _countController.dispose();
    super.dispose();
  }

  /// Finds whether the novel typed in was imported before, so the dialog
  /// can offer to add the next episodes instead of the first ones.
  Future<void> _lookUpPrevious() async {
    final ncode = SyosetuNovelRef.fromUserInput(_controller.text)?.fileKey;
    if (ncode == _previousFor) return;
    _previousFor = ncode;
    SyosetuCombinedFile? previous;
    if (ncode != null) {
      try {
        final dir = await syosetuImportDirectory();
        previous = await SyosetuCombinedFile.read(
          File(p.join(dir.path, '$ncode.html')),
        );
      } catch (e) {
        AppLogger().w('Could not read an earlier Syosetu import', error: e);
      }
    }
    if (!mounted || _previousFor != ncode) return;
    setState(() => _previous = previous);
  }

  int? get _maxNewEpisodes {
    if (!_limited) return null;
    final n = int.tryParse(_countController.text.trim());
    return n == null || n < 1 ? defaultSyosetuEpisodeBatch : n;
  }

  /// Adds chapters that the file now has after the ones a loaded book
  /// already has, keeping its translation.
  Future<AppendChaptersOutcome?> _extendBook(String path) async {
    try {
      final parsed = await SyosetuHtmlParser().parse(path);
      return await appendNewChapters(
        repository: ref.read(translationRepositoryProvider),
        bookId: bookIdForPath(path),
        parsed: parsed,
        maxBatchChars: BatchSizing.batchChars(
          ref.read(translationContextSettingsProvider).contextLength,
        ),
      );
    } catch (e, st) {
      AppLogger().w(
        'Could not add the new episodes to the book',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  Future<void> _run(
    Future<SyosetuImportResult> Function(SyosetuImporter, SyosetuCancelToken)
    start,
  ) async {
    final token = SyosetuCancelToken();
    setState(() {
      _cancel = token;
      _error = null;
      _result = null;
      _appended = null;
      _progress = null;
    });
    BackgroundWork.instance.hold(_workKey, 'Importing a web novel');
    try {
      final importer = SyosetuImporter(
        fetch: dioSyosetuFetch(),
        workDir: await syosetuImportDirectory(),
      );
      final result = await start(importer, token);
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.syosetuImport,
          title: result.title,
          message: result.keptEpisodes > 0
              ? '${result.addedEpisodes} more episodes loaded from '
                    '${result.novel.siteName}.'
              : '${result.episodeCount} episodes imported from '
                    '${result.novel.siteName}.',
        ),
      );
      if (!mounted) return;
      if (ref.read(activeRunProvider)?.bookId ==
          bookIdForPath(result.outputPath)) {
        // Its chapters can't change under the run translating it.
        setState(
          () => _error =
              'This novel is being translated right now. The new episodes '
              'are downloaded; run the import again after the translation '
              'to add them to the book.',
        );
        return;
      }
      final appended = await _extendBook(result.outputPath);
      if (!mounted) return;
      ref.read(inputStyleIdProvider.notifier).state = 'syosetu_html';
      // The novel becomes a book of the open project (or opens in the
      // project it already belongs to).
      final projects = ref.read(projectControllerProvider);
      try {
        await projects.addFile(result.outputPath);
      } on BookInOtherProjectException catch (e) {
        await projects.select(e.book.projectId!);
        await projects.openBook(e.book);
      }
      if (appended is ChaptersAppended && appended.added > 0) {
        ref.read(bookStructureRevisionProvider.notifier).state++;
      }
      if (!mounted) return;
      setState(() {
        _result = result;
        _appended = appended;
        _previousFor = null;
      });
      unawaited(_lookUpPrevious());
    } on SyosetuImportCancelled {
      if (mounted) {
        setState(
          () => _error =
              'Import stopped. Downloaded episodes are '
              'kept, so running it again picks up where it left off.',
        );
      }
    } catch (e, st) {
      AppLogger().w('Syosetu import failed', error: e, stackTrace: st);
      unawaited(
        WorkNotices.instance.show(
          id: WorkNotices.syosetuImport,
          title: 'Import stopped',
          message:
              'Open HonyakuAI to run it again. Downloaded episodes '
              'are kept.',
        ),
      );
      if (mounted) setState(() => _error = '$e');
    } finally {
      BackgroundWork.instance.release(_workKey);
      if (mounted) setState(() => _cancel = null);
    }
  }

  void _onProgress(SyosetuImportProgress progress) {
    final fraction = progress.fraction;
    BackgroundWork.instance.hold(
      _workKey,
      fraction == null
          ? 'Importing a web novel'
          : 'Importing a web novel: ${(fraction * 100).round()}%',
    );
    if (mounted) setState(() => _progress = progress);
  }

  void _importLink() {
    final input = _controller.text;
    _run(
      (importer, token) => importer.importFromInput(
        input,
        maxNewEpisodes: _maxNewEpisodes,
        cancel: token,
        onProgress: _onProgress,
      ),
    );
  }

  Future<void> _importSavedPage() async {
    final String? path;
    try {
      path = await pickFileWithExtensions(const ['html', 'htm']);
    } on WrongFileTypeException catch (e) {
      if (mounted) setState(() => _error = '$e');
      return;
    }
    if (path == null) return;
    final html = await File(path).readAsString();
    _run(
      (importer, token) => importer.importFromSavedHtml(
        html,
        maxNewEpisodes: _maxNewEpisodes,
        cancel: token,
        onProgress: _onProgress,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;
    final previous = result == null ? _previous : null;
    final appended = _appended;

    return AlertDialog(
      title: Text(
        previous != null ? 'Load more episodes' : 'Import a web novel',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the link to any page of the novel (the table of '
                'contents or an episode), or just its code. Works for '
                'Narou, Nocturne, Moonlight, Midnight and Kakuyomu. The '
                'episodes are downloaded and turned into one book of this '
                'project.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                enabled: !_running,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Novel link or code',
                  hintText: 'https://ncode.syosetu.com/n1234ab/',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _running ? null : _importLink(),
              ),
              if (previous != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Already imported: ${previous.episodes.length} episodes'
                  '${previous.listedEpisodes == null ? '' : ' of ${previous.listedEpisodes} listed at the last import'}'
                  '. New episodes are added after them, and the '
                  'translation so far stays.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              _EpisodeLimit(
                enabled: !_running,
                limited: _limited,
                next: previous != null,
                countController: _countController,
                onLimitedChanged: (v) => setState(() => _limited = v),
              ),
              TextButton.icon(
                onPressed: _running ? null : _importSavedPage,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Or use a saved page (.html)'),
              ),
              if (_running || _progress != null && result == null) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: _progress?.fraction),
                const SizedBox(height: 6),
                Text(
                  _progress?.message ?? 'Starting…',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (_running)
                  Text(
                    'Episodes are fetched one at a time with a short pause, '
                    'so long novels take a while.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
              if (result != null) ...[
                const SizedBox(height: 12),
                Text(
                  '${result.title}'
                  '${result.author == null ? '' : ' by ${result.author}'}',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  result.keptEpisodes > 0
                      ? (result.addedEpisodes == 0
                            ? 'No new episodes to add. The book has all '
                                  '${result.episodeCount}.'
                            : 'Added ${result.addedEpisodes} episodes; the '
                                  'book now has ${result.episodeCount}.')
                      : '${result.episodeCount} episodes ready to translate'
                            '${result.cachedEpisodes > 0 ? ' (${result.cachedEpisodes} from earlier downloads)' : ''}.',
                ),
                if (result.remainingEpisodes > 0)
                  Text(
                    '${result.remainingEpisodes} more episodes are listed. '
                    'Load them any time with "Load more episodes" in the '
                    "book's menu, or by importing this novel again.",
                    style: theme.textTheme.bodySmall,
                  ),
                if (result.missingEpisodes.isNotEmpty)
                  Text(
                    'Could not download ${result.missingEpisodes.length} '
                    'episode(s): ${_describe(result.missingEpisodes)}. '
                    'They are left out of the book.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (appended is ChaptersAppended && appended.added > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'The new chapters are in the chapter list, after the '
                      'ones you have. Their titles are translated with '
                      '"Book metadata".',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (appended is ChaptersDoNotMatch) ...[
                  const SizedBox(height: 8),
                  Text(
                    "The book's stored chapters differ from the downloaded "
                    'ones from chapter ${appended.firstDifference} on, so the '
                    'new episodes were not added to it. To use them, delete '
                    "the book data (book menu) and open it again. That resets "
                    "this book's translation.",
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (_running)
          TextButton(
            onPressed: () => _cancel?.cancel(),
            child: const Text('Stop'),
          )
        else ...[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(result == null ? 'Cancel' : 'Done'),
          ),
          if (result == null)
            FilledButton(
              onPressed: _importLink,
              child: Text(previous != null ? 'Load' : 'Import'),
            ),
        ],
      ],
    );
  }

  static String _describe(List<int> numbers) {
    final shown = numbers.take(10).join(', ');
    return numbers.length > 10 ? '$shown, …' : shown;
  }
}

/// "Only the first [10] episodes" (or "next" for a novel imported before).
class _EpisodeLimit extends StatelessWidget {
  const _EpisodeLimit({
    required this.enabled,
    required this.limited,
    required this.next,
    required this.countController,
    required this.onLimitedChanged,
  });

  final bool enabled;
  final bool limited;
  final bool next;
  final TextEditingController countController;
  final ValueChanged<bool> onLimitedChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Checkbox(
              key: const Key('syosetu-limit'),
              value: limited,
              onChanged: enabled ? (v) => onLimitedChanged(v ?? false) : null,
            ),
            GestureDetector(
              onTap: enabled ? () => onLimitedChanged(!limited) : null,
              child: Text(next ? 'Only the next' : 'Only the first'),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 64,
              child: TextField(
                key: const Key('syosetu-limit-count'),
                controller: countController,
                enabled: enabled && limited,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Text('episodes'),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            limited
                ? (next
                      ? 'Load the rest later the same way.'
                      : 'A sample to check the story; load more later from '
                            "the book's menu.")
                : (next
                      ? 'Every remaining episode is downloaded.'
                      : 'Every episode is downloaded.'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      ],
    );
  }
}
