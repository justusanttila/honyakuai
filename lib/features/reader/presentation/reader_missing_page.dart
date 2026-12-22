part of 'reader_view.dart';

/// "Chapter 12", or "Chapters 12 to 14" for several in a row.
String _missingLabel(List<MissingChapter> missing, int offset) {
  final first = missing.first.number + offset;
  final last = missing.last.number + offset;
  return missing.length == 1 ? 'Chapter $first' : 'Chapters $first to $last';
}

/// The page in the place of chapters with no translation yet. Without it
/// the story jumped from one chapter to a later one with nothing to say so.
/// Its buttons put the chapters in the translation queue; each one shows
/// here in its place as soon as it is translated.
class _MissingPage extends ConsumerWidget {
  const _MissingPage({
    required this.bookId,
    required this.missing,
    required this.colors,
  });

  final String bookId;
  final List<MissingChapter> missing;
  final ReaderColors colors;

  Future<void> _translate(
    BuildContext context,
    WidgetRef ref,
    List<MissingChapter> chapters,
  ) async {
    final snacks = Snacks.of(context);
    final queue = ref.read(translationQueueProvider.notifier);
    await queue.add(
      bookId: bookId,
      chapterIndices: [for (final c in chapters) c.chapterIndex],
    );
    if (!context.mounted) return;
    // A paused queue stays paused: other books may be waiting in it.
    if (ref.read(translationQueueProvider).paused) {
      snacks.info(
        'Queued, but the translation queue is paused.',
        actionLabel: 'Resume',
        onAction: queue.resume,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offset = ref.watch(chapterNumberOffsetProvider(bookId));
    final queued = <int>{};
    var running = false;
    for (final item in ref.watch(translationQueueProvider).items) {
      if (item.bookId != bookId || item.isFinished) continue;
      final its = item.chapterIndices?.toSet();
      final here = [
        for (final c in missing)
          if (its == null || its.contains(c.chapterIndex)) c.chapterIndex,
      ];
      queued.addAll(here);
      if (item.isRunning && here.isNotEmpty) running = true;
    }
    final open = [
      for (final c in missing)
        if (!queued.contains(c.chapterIndex)) c,
    ];
    final first = missing.first;
    final several = missing.length > 1;
    final style = FilledButton.styleFrom(
      backgroundColor: colors.text,
      foregroundColor: colors.background,
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_missingLabel(missing, offset)} ${several ? 'are' : 'is'} '
              'not translated.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.text, fontSize: 18, height: 1.4),
            ),
            if (!several && first.title.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                first.title,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.muted),
              ),
            ],
            const SizedBox(height: 20),
            if (queued.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    running ? Icons.translate : Icons.schedule,
                    size: 18,
                    color: colors.muted,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      running
                          ? 'Translating…'
                          : 'Waiting in the translation queue',
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                ],
              ),
            if (open.isNotEmpty) ...[
              if (queued.isNotEmpty) const SizedBox(height: 16),
              FilledButton(
                key: const Key('reader-translate-missing'),
                style: style,
                onPressed: () => _translate(context, ref, [open.first]),
                child: Text(
                  several
                      ? 'Translate chapter ${open.first.number + offset}'
                      : 'Translate',
                ),
              ),
              if (open.length > 1)
                TextButton(
                  key: const Key('reader-translate-all-missing'),
                  style: TextButton.styleFrom(foregroundColor: colors.text),
                  onPressed: () => _translate(context, ref, open),
                  child: Text('Translate all ${open.length}'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
