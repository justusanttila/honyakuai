import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../domain/services/book_chapter_appender.dart';
import '../providers/web_novel_imports.dart';
import 'syosetu_import_dialog.dart';
import 'web_novel_imports_list.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// A thin bar over a book's screens while web novels download, so their
/// progress stays in sight after the import dialog is hidden. Tapping it
/// opens the import again. When one finishes, a message says what it did.
class WebNovelImportBar extends ConsumerWidget {
  const WebNovelImportBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<List<WebNovelImport>>(webNovelImportsProvider, (before, now) {
      // Only the screen on top says so, not the ones under it.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      for (final job in now) {
        final was = before?.where((j) => j.id == job.id).firstOrNull;
        if (was != null && was.running && !job.running) {
          _announce(context, job);
        }
      }
    });

    final running = [
      for (final job in ref.watch(webNovelImportsProvider))
        if (job.running) job,
    ];
    if (running.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    final job = running.length == 1 ? running.single : null;
    final verb = job?.loadsMore ?? false ? 'Loading chapters of' : 'Importing';
    final text = job != null
        ? '$verb ${job.title} · ${job.shortProgress}'
        : 'Importing ${running.length} web novels';
    final fraction = job?.stage == WebNovelImportStage.downloading
        ? job?.progress?.fraction
        : null;

    void open() => job != null
        ? showWebNovelImport(context, job)
        : showWebNovelImports(context);

    return Material(
      key: const Key('web-novel-import-bar'),
      color: theme.colorScheme.tertiaryContainer,
      child: InkWell(
        onTap: open,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
              child: Row(
                children: [
                  Icon(
                    Icons.downloading,
                    size: 20,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                  TextButton(
                    // Low, so the bar takes little room from the screen
                    // under it; the whole bar opens the import anyway.
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: open,
                    child: const Text('Show'),
                  ),
                ],
              ),
            ),
            LinearProgressIndicator(value: fraction, minHeight: 2),
          ],
        ),
      ),
    );
  }

  static void _announce(BuildContext context, WebNovelImport job) {
    final result = job.result;
    final appended = job.appended;
    final String message;
    var kind = SnackKind.success;
    switch (job.stage) {
      case WebNovelImportStage.done:
        if (appended is ChaptersDoNotMatch) {
          message = '${job.title}: the new chapters could not be added.';
          kind = SnackKind.error;
        } else if (result != null && result.keptEpisodes > 0) {
          message = result.addedEpisodes == 0
              ? '${job.title}: no new chapters.'
              : '${job.title}: ${result.addedEpisodes} chapters added.';
        } else {
          message =
              '${job.title}: ${result?.episodeCount ?? 0} chapters imported.';
        }
      case WebNovelImportStage.stopped:
        message = '${job.title}: import stopped.';
        kind = SnackKind.info;
      default:
        message = '${job.title}: import failed.';
        kind = SnackKind.error;
    }
    Snacks.of(context).show(
      message,
      kind: kind,
      actionLabel: 'Details',
      onAction: () {
        if (context.mounted) showWebNovelImport(context, job);
      },
    );
  }
}

/// Lists every web novel import of this session in a sheet.
Future<void> showWebNovelImports(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 0, 8, 16),
          child: WebNovelImportsList(),
        ),
      ),
    );
