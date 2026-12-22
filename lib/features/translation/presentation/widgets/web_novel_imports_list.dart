import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../books/presentation/book_navigation.dart';
import '../../domain/services/book_chapter_appender.dart';
import '../providers/web_novel_imports.dart';
import 'syosetu_import_dialog.dart';

/// The web novel imports of this session: progress while they download,
/// and what they added once done. Shown under "Add book".
class WebNovelImportsList extends ConsumerWidget {
  const WebNovelImportsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(webNovelImportsProvider);
    if (jobs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // One is closed by its own X; from two on they go together.
          if (jobs.where((job) => !job.running).length > 1)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: const Key('imports-clear-finished'),
                onPressed: ref
                    .read(webNovelImportsProvider.notifier)
                    .clearFinished,
                child: const Text('Clear finished'),
              ),
            ),
          for (final job in jobs.reversed) _ImportTile(job: job),
        ],
      ),
    );
  }
}

class _ImportTile extends ConsumerWidget {
  const _ImportTile({required this.job});

  final WebNovelImport job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final imports = ref.read(webNovelImportsProvider.notifier);
    final result = job.result;
    final appended = job.appended;

    final String status;
    switch (job.stage) {
      case WebNovelImportStage.downloading:
        status = job.progress?.message ?? 'Starting…';
      case WebNovelImportStage.done:
        if (job.otherProject != null) {
          status = 'Already in the series "${job.otherProject}".';
        } else if (appended is ChaptersDoNotMatch) {
          status =
              'Downloaded, but the stored chapters differ from chapter '
              '${appended.firstDifference} on, so nothing was added.';
        } else if (result != null && result.keptEpisodes > 0) {
          status = result.addedEpisodes == 0
              ? 'No new chapters.'
              : 'Added ${result.addedEpisodes} chapters; '
                    '${result.episodeCount} in all.';
        } else {
          status = '${result?.episodeCount ?? 0} chapters imported.';
        }
      case WebNovelImportStage.stopped:
      case WebNovelImportStage.failed:
        status = job.error ?? 'Import stopped.';
    }
    final failed =
        job.stage == WebNovelImportStage.failed ||
        appended is ChaptersDoNotMatch;

    final Widget leading = switch (job.stage) {
      WebNovelImportStage.downloading => const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      WebNovelImportStage.done when !failed => Icon(
        Icons.check_circle,
        color: theme.colorScheme.primary,
      ),
      _ => Icon(Icons.error_outline, color: theme.colorScheme.error),
    };

    return InkWell(
      key: Key('web-novel-import-${job.id}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => showWebNovelImport(context, job),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 12),
              child: leading,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (job.stage == WebNovelImportStage.downloading) ...[
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: job.progress?.fraction),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    status,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: failed
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (job.stage == WebNovelImportStage.downloading)
              TextButton(
                onPressed: () => imports.cancel(job.id),
                child: const Text('Stop'),
              ),
            if (job.stage == WebNovelImportStage.done && job.bookId != null)
              TextButton(
                onPressed: () => BookRoutes.openPage(context, job.bookId!),
                child: const Text('Open'),
              ),
            if (!job.running)
              IconButton(
                tooltip: 'Remove from the list',
                icon: const Icon(Icons.close),
                visualDensity: VisualDensity.compact,
                onPressed: () => imports.dismiss(job.id),
              ),
          ],
        ),
      ),
    );
  }
}
