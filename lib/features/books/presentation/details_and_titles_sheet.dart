import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/translation_providers.dart';
import '../../projects/presentation/book_title_dialog.dart';
import '../../translation/data/models/translation_batch.dart';
import '../../translation/domain/services/translation_orchestrator.dart'
    show BookDetailsPart;
import '../../translation/presentation/providers/chapter_status_provider.dart';
import '../domain/book_details_service.dart';
import 'book_details_jobs.dart';
import 'book_providers.dart';

/// Opens [DetailsAndTitlesSheet]. It turns while a part is translated, and
/// with [showsNote] it says under it what is going on or went wrong.
class DetailsAndTitlesButton extends ConsumerWidget {
  const DetailsAndTitlesButton({
    super.key,
    required this.bookId,
    this.style,
    this.showsNote = false,
  });

  final String bookId;
  final ButtonStyle? style;
  final bool showsNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(bookDetailsJobProvider(bookId));
    final busy = job?.busy ?? false;
    final theme = Theme.of(context);
    final button = FilledButton.tonalIcon(
      key: const Key('details-and-titles'),
      style: style,
      onPressed: () => showDetailsAndTitles(context, bookId),
      icon: busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.title, size: 18),
      label: const Text('Details and titles'),
    );
    if (!showsNote || job == null) {
      return showsNote
          ? Align(alignment: Alignment.centerLeft, child: button)
          : button;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        button,
        const SizedBox(height: 6),
        Text(
          busy
              ? 'Translating: ${job.activity}'
              : 'Not translated: ${job.error}',
          key: const Key('details-and-titles-note'),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: busy
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.error,
          ),
        ),
      ],
    );
  }
}

Future<void> showDetailsAndTitles(BuildContext context, String bookId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => DetailsAndTitlesSheet(bookId: bookId),
    );

/// What a book has besides its text, in three parts that are translated and
/// reset on their own: the title and author, the synopsis and tags, and the
/// chapter titles. Each says how far it is and what went wrong with it, so
/// one that fails doesn't hide the others.
class DetailsAndTitlesSheet extends ConsumerWidget {
  const DetailsAndTitlesSheet({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final book = ref.watch(bookProvider(bookId)).value;
    final progress = ref.watch(bookDetailsProgressProvider(bookId));
    if (book == null || progress == null) {
      return const SizedBox(
        height: 160,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final jobs = {
      for (final job in ref.watch(bookDetailsJobsProvider))
        if (job.bookId == bookId) job.part: job,
    };
    final run = ref.watch(activeRunProvider);
    final running = run?.bookId == bookId;
    // The run does the titles itself.
    final runDoesThem =
        running && (run!.pendingChapters?.contains(bookDetailsIndex) ?? true);
    final open = {
      for (final part in progress.missing)
        if (!(jobs[part]?.busy ?? false)) part,
    };

    void translate(Set<BookDetailsPart> parts) => ref
        .read(bookDetailsJobsProvider.notifier)
        .start(bookId, title: book.shownTitle, parts: parts);

    Widget part(
      BookDetailsPart part, {
      required String name,
      required String shows,
      required String translateLabel,
      required String resetQuestion,
      List<Widget> actions = const [],
    }) {
      final job = jobs[part];
      final busy = job?.busy ?? false;
      return Padding(
        key: Key('details-part-${part.name}'),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              shows,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: progress.started.contains(part)
                    ? null
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (job != null) ...[
              const SizedBox(height: 6),
              if (busy) const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 4),
              Text(
                busy ? job.activity : 'Not translated: ${job.error}',
                key: Key('details-note-${part.name}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: busy
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.error,
                ),
              ),
            ],
            Wrap(
              spacing: 4,
              children: [
                if (progress.missing.contains(part))
                  TextButton(
                    key: Key('details-translate-${part.name}'),
                    onPressed: busy || runDoesThem
                        ? null
                        : () => translate({part}),
                    child: Text(translateLabel),
                  ),
                ...actions,
                if (progress.started.contains(part))
                  TextButton(
                    key: Key('details-reset-${part.name}'),
                    onPressed: busy || running
                        ? null
                        : () => _reset(context, ref, part, resetQuestion),
                    child: const Text('Reset'),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    final author = (book.translatedAuthor ?? '').trim();
    final synopsis = (book.translatedSynopsis ?? '').trim();
    final hasAbout =
        (book.synopsis ?? '').trim().isNotEmpty || book.tagList.isNotEmpty;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Details and titles', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('details-translate-all'),
              onPressed: open.isEmpty || runDoesThem
                  ? null
                  : () => translate(open),
              child: Text(
                progress.missing.isEmpty
                    ? 'Everything is translated'
                    : 'Translate all missing',
              ),
            ),
            if (runDoesThem) ...[
              const SizedBox(height: 6),
              Text(
                'The running translation does the missing titles.',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            part(
              BookDetailsPart.title,
              name: 'Title and author',
              shows: progress.started.contains(BookDetailsPart.title)
                  ? [book.shownTitle, if (author.isNotEmpty) author].join('\n')
                  : 'Not translated: ${book.title}',
              translateLabel: 'Translate',
              resetQuestion:
                  'Delete the translated title and author? The original shows '
                  'again.',
              actions: [
                TextButton(
                  key: const Key('details-edit-title'),
                  onPressed: () => editBookTitle(context, ref, book),
                  child: const Text('Edit'),
                ),
              ],
            ),
            const Divider(height: 1),
            if (hasAbout) ...[
              part(
                BookDetailsPart.about,
                name: 'Synopsis and tags',
                shows: progress.started.contains(BookDetailsPart.about)
                    ? [
                        if (synopsis.isNotEmpty) synopsis,
                        if (book.translatedTagList.isNotEmpty)
                          book.translatedTagList.join(', '),
                      ].join('\n')
                    : 'Not translated',
                translateLabel: 'Translate',
                resetQuestion: 'Delete the translated synopsis and tags?',
              ),
              const Divider(height: 1),
            ],
            if (progress.titles > 0)
              part(
                BookDetailsPart.chapterTitles,
                name: 'Chapter titles',
                shows:
                    '${progress.translatedTitles} of ${progress.titles} '
                    'translated',
                translateLabel: progress.translatedTitles == 0
                    ? 'Translate'
                    : 'Translate the rest',
                resetQuestion:
                    'Delete every translated chapter title, also those '
                    'written by hand? The chapters\' text stays.',
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    BookDetailsPart part,
    String question,
  ) async {
    final snacks = Snacks.of(context);
    final notifier = ref.read(translationStateProvider.notifier);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset'),
        content: Text('$question This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('details-reset-confirm'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await notifier.resetBookDetails(bookId, part);
    } catch (e) {
      snacks.error('Could not reset it: $e');
    }
  }
}
