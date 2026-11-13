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
import '../../../projects/domain/project_library.dart';
import '../../../projects/presentation/project_controller.dart';

/// Folder holding downloaded episodes and the combined input files.
Future<Directory> syosetuImportDirectory() async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'HonyakuAI', 'syosetu'));
  await dir.create(recursive: true);
  return dir;
}

/// Asks for a Syosetu link (or a saved page), downloads every episode and
/// adds the result to the open project as a book.
Future<void> showSyosetuImportDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const SyosetuImportDialog(),
  );
}

class SyosetuImportDialog extends ConsumerStatefulWidget {
  const SyosetuImportDialog({super.key});

  @override
  ConsumerState<SyosetuImportDialog> createState() =>
      _SyosetuImportDialogState();
}

class _SyosetuImportDialogState extends ConsumerState<SyosetuImportDialog> {
  final _controller = TextEditingController();
  SyosetuCancelToken? _cancel;
  SyosetuImportProgress? _progress;
  String? _error;
  SyosetuImportResult? _result;

  /// Chapter count of an earlier import of the same novel, when it differs
  /// from what was just downloaded.
  int? _staleChapterCount;

  bool get _running => _cancel != null;

  /// Names this import to [BackgroundWork], which keeps it going with the
  /// app in the background.
  final _workKey = Object();

  @override
  void dispose() {
    _cancel?.cancel();
    _controller.dispose();
    super.dispose();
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
      _staleChapterCount = null;
      _progress = null;
    });
    BackgroundWork.instance.hold(_workKey, 'Importing from Syosetu');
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
          message: '${result.episodeCount} episodes imported from Syosetu.',
        ),
      );
      if (!mounted) return;
      int? stale;
      try {
        final existing = await ref
            .read(translationRepositoryProvider)
            .getChaptersByBook(bookIdForPath(result.outputPath));
        if (existing.isNotEmpty && existing.length != result.episodeCount) {
          stale = existing.length;
        }
      } catch (e) {
        AppLogger().w('Could not compare with an earlier import', error: e);
      }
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
      if (!mounted) return;
      setState(() {
        _result = result;
        _staleChapterCount = stale;
      });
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
          title: 'Syosetu import stopped',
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
          ? 'Importing from Syosetu'
          : 'Importing from Syosetu: ${(fraction * 100).round()}%',
    );
    if (mounted) setState(() => _progress = progress);
  }

  void _importLink() {
    final input = _controller.text;
    _run(
      (importer, token) => importer.importFromInput(
        input,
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
        cancel: token,
        onProgress: _onProgress,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result;

    return AlertDialog(
      title: const Text('Import from Syosetu'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste the link to any page of the novel (the table of '
                'contents or an episode), or just its code. Every episode is '
                'downloaded and turned into one translation job.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                enabled: !_running,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Syosetu link or code',
                  hintText: 'https://ncode.syosetu.com/n1234ab/',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _running ? null : _importLink(),
              ),
              const SizedBox(height: 8),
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
                  '${result.episodeCount} episodes ready to translate'
                  '${result.cachedEpisodes > 0 ? ' (${result.cachedEpisodes} from earlier downloads)' : ''}.',
                ),
                if (result.missingEpisodes.isNotEmpty)
                  Text(
                    'Could not download ${result.missingEpisodes.length} '
                    'episode(s): ${_describe(result.missingEpisodes)}. '
                    'Import again later to retry them.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                if (_staleChapterCount != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'This novel was imported before with $_staleChapterCount '
                    'chapters, and the existing job still uses that list. To '
                    'pick up the new episodes, delete the book data (the bin '
                    'icon next to the input file) and load it again. That '
                    'resets translation progress for this novel.',
                    style: theme.textTheme.bodySmall,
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
            FilledButton(onPressed: _importLink, child: const Text('Import')),
        ],
      ],
    );
  }

  static String _describe(List<int> numbers) {
    final shown = numbers.take(10).join(', ');
    return numbers.length > 10 ? '$shown, …' : shown;
  }
}
