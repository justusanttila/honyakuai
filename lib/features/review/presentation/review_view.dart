import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../reader/domain/reader_flags.dart';
import '../domain/editor_tools.dart';
import '../domain/review_repository.dart';
import 'review_providers.dart';
import 'widgets/chapter_list_panel.dart';
import 'widgets/chapter_review_view.dart';
import 'widgets/editor_chat_panel.dart';
import 'widgets/passage_fix_dialog.dart';
import 'widgets/review_status.dart';
import '../../../core/presentation/app_snack_bar.dart';

/// Review and edit the open book: chapters on the left, the chosen chapter
/// beside them. On narrow windows the chapter list becomes a dropdown. The
/// editing assistant has a tab of its own.
class ReviewView extends ConsumerWidget {
  const ReviewView({super.key, required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chaptersAsync = ref.watch(reviewChaptersProvider(bookId));
    final selected = ref.watch(selectedReviewChapterProvider(bookId));

    return chaptersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load the chapters: $e')),
      data: (chapters) {
        if (chapters.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nothing to review yet. Translate some chapters first.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final current =
            chapters.where((c) => c.chapterIndex == selected).firstOrNull ??
            chapters.where(needsAttention).firstOrNull ??
            chapters.first;

        final flags = readingFlags(chapters);
        final body = LayoutBuilder(
          builder: (context, constraints) {
            final medium = constraints.maxWidth >= 760;
            void select(int? v) =>
                ref.read(selectedReviewChapterProvider(bookId).notifier).state =
                    v;
            final open = ref
                .watch(
                  openChapterProvider((
                    bookId: bookId,
                    chapterIndex: current.chapterIndex,
                  )),
                )
                .value;
            // Its text comes a moment after the list.
            final Widget review = open == null
                ? const SizedBox()
                : ChapterReviewView(
                    key: ValueKey(current.chapterIndex),
                    bookId: bookId,
                    chapter: open,
                    picker: medium
                        ? null
                        : _ChapterPicker(
                            chapters: chapters,
                            current: current,
                            onChanged: select,
                          ),
                  );

            if (!medium) return review;

            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 280,
                  child: ChapterListPanel(bookId: bookId, chapters: chapters),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: review),
              ],
            );
          },
        );
        if (flags.isEmpty) return body;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _FlagsBanner(
              flags: flags,
              onShow: () => _showFlags(context, ref),
              onRecheck: () => _recheckFlags(context, ref, flags),
              onRetranslate: () => translatePassagesAgain(
                context,
                ref,
                bookId,
                kinds: {readerFlagCode},
              ),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  /// Lists the passages flagged while reading.
  void _showFlags(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.7,
        child: _FlagsSheet(
          bookId: bookId,
          onOpen: (flag) {
            Navigator.pop(sheetContext);
            ref.read(selectedReviewChapterProvider(bookId).notifier).state =
                flag.chapterIndex;
            ref.read(reviewFocusProvider(bookId).notifier).state = [flag.alias];
          },
        ),
      ),
    );
  }

  /// Asks the assistant to look at every flagged passage again.
  void _recheckFlags(
    BuildContext context,
    WidgetRef ref,
    List<ReadingFlag> flags,
  ) {
    final chat = ref.read(editorChatProvider(bookId));
    if (chat == null) {
      Snacks.of(
        context,
      ).warning('Choose a model that supports tool calls in Settings first.');
      return;
    }
    chat.setMode(EditorMode.edit);
    chat.send(recheckRequest(flags));
    showAssistant(context, ref);
  }
}

/// One slim line over Review about the passages flagged while reading.
/// On phones the actions are icons, so the line never wraps.
class _FlagsBanner extends StatelessWidget {
  const _FlagsBanner({
    required this.flags,
    required this.onShow,
    required this.onRecheck,
    required this.onRetranslate,
  });

  final List<ReadingFlag> flags;
  final VoidCallback onShow;
  final VoidCallback onRecheck;
  final VoidCallback onRetranslate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = flags.length;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Material(
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
      child: InkWell(
        onTap: onShow,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
          child: SizedBox(
            height: 40,
            child: Row(
              children: [
                const Icon(Icons.flag_outlined, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    wide
                        ? (count == 1
                              ? '1 passage flagged while reading'
                              : '$count passages flagged while reading')
                        : (count == 1 ? '1 flagged' : '$count flagged'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                if (wide) ...[
                  TextButton(onPressed: onShow, child: const Text('Show')),
                  TextButton.icon(
                    onPressed: onRetranslate,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Translate again'),
                  ),
                  TextButton.icon(
                    onPressed: onRecheck,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: const Text('Recheck with the assistant'),
                  ),
                ] else ...[
                  IconButton(
                    tooltip: 'Translate flagged passages again',
                    visualDensity: VisualDensity.compact,
                    iconSize: 20,
                    icon: const Icon(Icons.refresh),
                    onPressed: onRetranslate,
                  ),
                  IconButton(
                    tooltip: 'Recheck with the assistant',
                    visualDensity: VisualDensity.compact,
                    iconSize: 20,
                    icon: const Icon(Icons.auto_awesome),
                    onPressed: onRecheck,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The chapter dropdown of narrow windows, in the review header bar. The
/// chosen chapter shows its status as a coloured icon.
class _ChapterPicker extends StatelessWidget {
  const _ChapterPicker({
    required this.chapters,
    required this.current,
    required this.onChanged,
  });

  final List<ReviewChapter> chapters;
  final ReviewChapter current;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        isExpanded: true,
        value: current.chapterIndex,
        style: theme.textTheme.titleSmall,
        selectedItemBuilder: (context) => [
          for (final c in chapters)
            Builder(
              builder: (context) {
                final status = reviewStatusStyle(context, c);
                return Row(
                  children: [
                    Tooltip(
                      message: status.label,
                      child: Icon(status.icon, size: 16, color: status.color),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        c.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
        items: [
          for (final c in chapters)
            DropdownMenuItem(
              value: c.chapterIndex,
              child: Text(
                '${needsAttention(c) ? '● ' : ''}${c.label}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _FlagsSheet extends ConsumerWidget {
  const _FlagsSheet({required this.bookId, required this.onOpen});

  final String bookId;
  final ValueChanged<ReadingFlag> onOpen;

  Future<void> _editNote(
    BuildContext context,
    WidgetRef ref,
    ReadingFlag flag,
  ) async {
    final repository = ref.read(reviewRepositoryProvider);
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _FlagNoteDialog(flag: flag),
    );
    if (note == null) return;
    await editFlagNote(repository, bookId, flag, note);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chapters =
        ref.watch(reviewChaptersProvider(bookId)).value ?? const [];
    final flags = readingFlags(chapters);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(
            'Flagged while reading',
            style: theme.textTheme.titleMedium,
          ),
        ),
        Expanded(
          child: flags.isEmpty
              ? const Center(child: Text('No flags left.'))
              : ListView.builder(
                  itemCount: flags.length,
                  itemBuilder: (context, i) {
                    final flag = flags[i];
                    final quote = flag.issue.quote;
                    return ListTile(
                      leading: Text(
                        flag.alias,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      title: Text(
                        quote == null ? 'Whole paragraph' : '“$quote”',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: flag.note.isEmpty ? null : Text(flag.note),
                      onTap: () => onOpen(flag),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit note',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _editNote(context, ref, flag),
                          ),
                          IconButton(
                            tooltip: 'Remove flag',
                            icon: const Icon(Icons.close),
                            onPressed: () => ref
                                .read(reviewRepositoryProvider)
                                .dismissIssues(
                                  bookId,
                                  flag.chapterIndex,
                                  (issue) =>
                                      issue.code == readerFlagCode &&
                                      issue.alias == flag.issue.alias &&
                                      issue.message == flag.issue.message &&
                                      issue.quote == flag.issue.quote,
                                ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FlagNoteDialog extends StatefulWidget {
  const _FlagNoteDialog({required this.flag});

  final ReadingFlag flag;

  @override
  State<_FlagNoteDialog> createState() => _FlagNoteDialogState();
}

class _FlagNoteDialogState extends State<_FlagNoteDialog> {
  late final _note = TextEditingController(text: widget.flag.note);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, _note.text);

  @override
  Widget build(BuildContext context) {
    final quote = widget.flag.issue.quote;
    return AlertDialog(
      title: Text('Edit flag ${widget.flag.alias}'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (quote != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '“$quote”',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
            TextField(
              controller: _note,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(
                labelText: 'What seems off? (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
