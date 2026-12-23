import 'package:material_ui/material_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../books/domain/book_details_service.dart';
import '../../../books/presentation/book_providers.dart';
import '../../../input/domain/syosetu/syosetu_pages.dart';
import '../providers/web_novel_imports.dart';
import 'chapter_count_picker.dart';

/// Asks how many more chapters of the web novel [bookId] to load from
/// [novel], the page it came from. It closes once they are loading: the
/// chapter list and the bar over the book show how far they are.
Future<void> showLoadChaptersDialog(
  BuildContext context, {
  required String bookId,
  required SyosetuNovelRef novel,
}) => showDialog<void>(
  context: context,
  builder: (_) => LoadChaptersDialog(bookId: bookId, novel: novel),
);

class LoadChaptersDialog extends ConsumerStatefulWidget {
  const LoadChaptersDialog({
    super.key,
    required this.bookId,
    required this.novel,
  });

  final String bookId;
  final SyosetuNovelRef novel;

  @override
  ConsumerState<LoadChaptersDialog> createState() => _LoadChaptersDialogState();
}

class _LoadChaptersDialogState extends ConsumerState<LoadChaptersDialog> {
  /// How many new chapters the site had when last asked; null when none,
  /// as there may be some by now.
  late final int? _available = switch (ref.read(
    newChaptersOnSiteProvider(widget.bookId),
  )) {
    > 0 && final more => more,
    _ => null,
  };

  late ChapterCount _count = ChapterCountPicker.initial(available: _available);

  void _load() {
    if (!_count.isValid) return;
    final link = widget.novel.toString();
    final limit = _count.limit;
    ref
        .read(webNovelImportsProvider.notifier)
        .start(
          link,
          (importer, cancel, onProgress) => importer.importFromInput(
            link,
            maxNewEpisodes: limit,
            cancel: cancel,
            onProgress: onProgress,
          ),
          name: ref.read(bookProvider(widget.bookId)).value?.shownTitle,
          loadsMore: true,
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Load more chapters'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'From ${widget.novel}',
              key: const Key('load-chapters-link'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            const Text('How many chapters?'),
            const SizedBox(height: 8),
            ChapterCountPicker(
              available: _available,
              onChanged: (count) => setState(() => _count = count),
              onSubmitted: _load,
            ),
            if (_available == null) ...[
              const SizedBox(height: 8),
              Text(
                'None were new when the site was last checked.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('load-chapters'),
          onPressed: _count.isValid ? _load : null,
          child: const Text('Load'),
        ),
      ],
    );
  }
}

/// How loading more chapters of a book goes, or what it did: opened from
/// the bar over the book, the chapter list and the list of imports.
class LoadChaptersProgressDialog extends ConsumerWidget {
  const LoadChaptersProgressDialog({super.key, required this.job});

  /// The download as it was when this opened; it is shown as it is now.
  final WebNovelImport job;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now =
        ref.watch(
          webNovelImportsProvider.select(
            (jobs) => jobs.where((j) => j.id == job.id).firstOrNull,
          ),
        ) ??
        job;
    final result = now.stage == WebNovelImportStage.done ? now.result : null;
    final error = now.error;
    final bookId = now.targetBookId;
    final novel = SyosetuNovelRef.fromUserInput(now.label);
    final failed =
        now.stage == WebNovelImportStage.failed ||
        now.stage == WebNovelImportStage.stopped;
    return AlertDialog(
      title: const Text('Load more chapters'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(now.title, style: theme.textTheme.titleSmall),
              const SizedBox(height: 12),
              if (now.running) ...[
                LinearProgressIndicator(value: now.progress?.fraction),
                const SizedBox(height: 6),
                Text(
                  now.progress?.message ?? 'Starting…',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (error != null)
                Text(error, style: TextStyle(color: theme.colorScheme.error)),
              if (result != null) ...[
                Text(
                  result.addedEpisodes == 0
                      ? 'No new chapters to add. The book has all '
                            '${result.episodeCount}.'
                      : 'Added ${result.addedEpisodes} chapters at the end; '
                            'the book now has ${result.episodeCount}.',
                ),
                if (result.remainingEpisodes > 0)
                  Text(
                    '${result.remainingEpisodes} more are on the site.',
                    style: theme.textTheme.bodySmall,
                  ),
                if (result.missingEpisodes.isNotEmpty)
                  Text(
                    'Could not download ${result.missingEpisodes.length} '
                    'chapter(s): ${describeChapters(result.missingEpisodes)}. '
                    'They are left out of the book.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (now.running)
          TextButton(
            onPressed: () =>
                ref.read(webNovelImportsProvider.notifier).cancel(now.id),
            child: const Text('Stop'),
          ),
        if (failed && bookId != null && novel != null)
          TextButton(
            key: const Key('load-chapters-again'),
            onPressed: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              showLoadChaptersDialog(
                navigator.context,
                bookId: bookId,
                novel: novel,
              );
            },
            child: const Text('Try again'),
          ),
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(now.running ? 'Hide' : 'Done'),
        ),
      ],
    );
  }
}

/// The first few of [numbers], for a message: "3, 4, 7".
String describeChapters(List<int> numbers) {
  final shown = numbers.take(10).join(', ');
  return numbers.length > 10 ? '$shown, …' : shown;
}
