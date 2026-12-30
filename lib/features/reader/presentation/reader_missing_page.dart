part of 'reader_view.dart';

/// "Chapter 12", or "Chapters 12 to 14" for several in a row.
String _missingLabel(List<MissingChapter> missing, int offset) {
  final first = missing.first.number + offset;
  final last = missing.last.number + offset;
  return missing.length == 1 ? 'Chapter $first' : 'Chapters $first to $last';
}

/// Puts [chapters] in the translation queue. Returns whether they will be
/// translated without more to do; a paused queue stays paused, as other
/// books may be waiting in it, and a message offers to resume it.
Future<bool> _queueMissing(
  BuildContext context,
  WidgetRef ref,
  String bookId,
  List<MissingChapter> chapters,
) async {
  final snacks = Snacks.of(context);
  final queue = ref.read(translationQueueProvider.notifier);
  await queue.add(
    bookId: bookId,
    chapterIndices: [for (final c in chapters) c.chapterIndex],
  );
  if (!context.mounted) return false;
  if (!ref.read(translationQueueProvider).paused) return true;
  snacks.info(
    'Queued, but the translation queue is paused.',
    actionLabel: 'Resume',
    onAction: queue.resume,
  );
  return false;
}

/// The page in the place of a chapter still on its way from the cloud. While
/// it is open that chapter comes before the others, and shows here.
class _DownloadingPage extends ConsumerStatefulWidget {
  const _DownloadingPage({
    super.key,
    required this.bookId,
    required this.chapter,
    required this.colors,
  });

  final String bookId;
  final MissingChapter chapter;
  final ReaderColors colors;

  @override
  ConsumerState<_DownloadingPage> createState() => _DownloadingPageState();
}

class _DownloadingPageState extends ConsumerState<_DownloadingPage> {
  LibrarySync? _sync;

  @override
  void initState() {
    super.initState();
    _sync = ref.read(librarySyncProvider).value
      ?..waitFor(widget.bookId, widget.chapter.chapterIndex);
  }

  @override
  void dispose() {
    _sync?.stopWaiting(widget.bookId, widget.chapter.chapterIndex);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offset = ref.watch(chapterNumberOffsetProvider(widget.bookId));
    final colors = widget.colors;
    return Center(
      child: Column(
        key: const Key('reader-downloading'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${_missingLabel([widget.chapter], offset)} is still downloading.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.text, fontSize: 18, height: 1.4),
          ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: Listenable.merge([_sync]),
            builder: (context, _) => Text(
              _sync?.status == LibrarySyncStatus.offline
                  ? 'It comes once the cloud can be reached.'
                  : 'It shows here in a moment.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

/// The page after the last chapter of a web novel. It loads the next one from
/// the novel's site and has it translated, says how that goes, and gives way
/// to the chapter once it is here.
class _AwaitedPage extends ConsumerWidget {
  const _AwaitedPage({
    required this.bookId,
    required this.chapter,
    required this.original,
    required this.colors,
  });

  final String bookId;
  final MissingChapter chapter;

  /// Whether the book is read as is, so nothing is translated.
  final bool original;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offset = ref.watch(chapterNumberOffsetProvider(bookId));
    final awaited = ref.watch(
      nextChaptersProvider.select((chapters) => chapters[bookId]),
    );
    final mayBeNone =
        ref.watch(chapterOnSiteProvider(bookId)).value ==
        ChapterOnSite.possible;
    final label = _missingLabel([chapter], offset);
    final error = awaited?.error;
    final (String text, String? button) = switch (awaited) {
      AwaitedChapter(error: _?) => ('$label could not be loaded.', 'Try again'),
      AwaitedChapter(isThereNone: true) => (
        'There is no new chapter yet.',
        'Look again',
      ),
      AwaitedChapter() => (
        mayBeNone
            ? 'Looking for the next chapter…'
            : 'Loading ${label.toLowerCase()}…',
        null,
      ),
      null when mayBeNone => (
        'This was the last chapter loaded.',
        'Look for the next one',
      ),
      null => (
        '$label is not loaded yet.',
        original ? 'Load' : 'Load and translate',
      ),
    };
    return Center(
      child: SingleChildScrollView(
        key: const Key('reader-awaited'),
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.text, fontSize: 18, height: 1.4),
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              _Why(error, colors),
            ] else if (awaited == null && mayBeNone) ...[
              const SizedBox(height: 8),
              Text(
                original
                    ? 'If the site has a new one, it is loaded.'
                    : 'If the site has a new one, it is loaded and translated.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.muted),
              ),
            ],
            if (button != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('reader-load-next'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.text,
                  foregroundColor: colors.background,
                ),
                onPressed: () => ref
                    .read(nextChaptersProvider.notifier)
                    .request(bookId, after: chapter.chapterIndex - 1),
                child: Text(button),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Why something failed, in as many lines as fit a small page.
class _Why extends StatelessWidget {
  const _Why(this.text, this.colors);

  final String text;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 5,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: TextStyle(color: colors.muted),
  );
}

/// The page in the place of chapters with no translation yet. Without it
/// the story jumped from one chapter to a later one with nothing to say so.
/// In a book with nothing translated it is where reading starts.
/// Its buttons put the chapters in the translation queue; each one shows
/// here in its place as soon as it is translated.
class _MissingPage extends ConsumerWidget {
  const _MissingPage({
    required this.bookId,
    required this.missing,
    required this.colors,
    this.wholeBook = false,
  });

  final String bookId;
  final List<MissingChapter> missing;
  final ReaderColors colors;

  /// Whether nothing in the book is translated.
  final bool wholeBook;

  /// Why the last try at [chapter] failed, or null when none did.
  static String? _failure(
    WidgetRef ref,
    String bookId,
    MissingChapter chapter,
  ) {
    final state = ref.watch(translationStateProvider);
    final stats = ref.watch(lastTranslationRunStatsProvider);
    final failed = ref.watch(failedChaptersProvider(bookId));
    if (ref.watch(lastRunBookIdProvider) != bookId) return null;
    if (failed.contains(chapter.chapterIndex)) {
      return stats?.haltReason ??
          stats?.failures
              .where(
                (f) => f.batch.chapterIndices.contains(chapter.chapterIndex),
              )
              .firstOrNull
              ?.message ??
          'The last try failed.';
    }
    // The run never got to the chapters.
    return state.maybeWhen(error: (message, _) => message, orElse: () => null);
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
    // A run started by hand, or by itself, isn't in the queue.
    final run = ref.watch(activeRunProvider);
    for (final c in missing) {
      if (run?.pendingChapters == null || !run!.locks(bookId, c.chapterIndex)) {
        continue;
      }
      queued.add(c.chapterIndex);
      running = true;
    }
    final percent = running
        ? ref.watch(
            translationStateProvider.select(
              (state) => state.maybeWhen(
                translating: (_, _, _, percent, _) => percent.round(),
                orElse: () => null,
              ),
            ),
          )
        : null;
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
              wholeBook && several
                  ? 'Nothing in this book is translated yet.'
                  : '${_missingLabel(missing, offset)} '
                        '${several ? 'are' : 'is'} not translated.',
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
                          ? percent == null
                                ? 'Translating…'
                                : 'Translating… $percent%'
                          : 'Waiting in the translation queue',
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                ],
              ),
            if (queued.isEmpty)
              if (_failure(ref, bookId, first) case final why?) ...[
                _Why(why, colors),
                const SizedBox(height: 16),
              ],
            if (open.isNotEmpty) ...[
              if (queued.isNotEmpty) const SizedBox(height: 16),
              FilledButton(
                key: const Key('reader-translate-missing'),
                style: style,
                onPressed: () =>
                    _queueMissing(context, ref, bookId, [open.first]),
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
                  onPressed: () => _queueMissing(context, ref, bookId, open),
                  child: Text('Translate all ${open.length}'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
