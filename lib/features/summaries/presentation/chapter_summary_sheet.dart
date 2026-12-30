import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../dictation/presentation/dictate_button.dart';
import '../../../core/database/daos/summaries_dao.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../paragraphs/domain/chapter_text.dart';
import '../../review/presentation/review_providers.dart';

final _summaryProvider = StreamProvider.autoDispose
    .family<List<SummaryLine>, int>(
      (ref, chapterId) =>
          ref.watch(reviewRepositoryProvider).watchSummary(chapterId),
    );

/// Shows the summary of [chapter]. Returns the paragraph (`c12.3`) of the
/// line the user tapped, to go there.
Future<String?> showChapterSummary(
  BuildContext context, {
  required String bookId,
  required ChapterText chapter,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 720),
  builder: (_) => ChapterSummarySheet(bookId: bookId, chapter: chapter),
);

/// What happens in a chapter, line by line. Each line can be put right or
/// taken away: the assistant finds earlier events by them.
class ChapterSummarySheet extends ConsumerWidget {
  const ChapterSummarySheet({
    super.key,
    required this.bookId,
    required this.chapter,
  });

  final String bookId;
  final ChapterText chapter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final lines = ref.watch(_summaryProvider(chapter.chapterId)).value;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Summary of chapter ${chapter.number}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (lines != null && lines.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'This chapter has no summary. It gets one when it is '
                  'translated, and Book settings makes the missing ones.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            for (final line in lines ?? const <SummaryLine>[])
              ListTile(
                key: ValueKey('summary-${line.rowId}'),
                title: Text(line.text),
                subtitle: Text(
                  line.outdated
                      ? '${line.alias} · May be outdated: the text near it was '
                            'edited'
                      : line.alias,
                ),
                onTap: () => Navigator.pop(context, line.alias),
                trailing: IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _edit(context, ref, line),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    SummaryLine line,
  ) async {
    final repository = ref.read(reviewRepositoryProvider);
    final snacks = Snacks.of(context);
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _EditLineDialog(line: line),
    );
    if (text == null) return;
    try {
      await repository.setSummary(
        bookId: bookId,
        chapterIndex: line.chapterIndex,
        number: line.number,
        text: text,
      );
    } catch (e) {
      snacks.error('$e');
    }
  }
}

/// Answers the new line, or an empty one to delete it.
class _EditLineDialog extends StatefulWidget {
  const _EditLineDialog({required this.line});

  final SummaryLine line;

  @override
  State<_EditLineDialog> createState() => _EditLineDialogState();
}

class _EditLineDialogState extends State<_EditLineDialog> {
  late final _text = TextEditingController(text: widget.line.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Summary at ${widget.line.alias}'),
    content: SizedBox(
      width: 480,
      child: WithDictation(
        controller: _text,
        builder: (context, microphone) => TextField(
          key: const ValueKey('summary-field'),
          controller: _text,
          autofocus: true,
          minLines: 1,
          maxLines: 6,
          decoration: InputDecoration(
            suffixIcon: microphone,
            labelText: 'What happens here',
            border: OutlineInputBorder(),
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, ''),
        child: const Text('Delete'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _text.text),
        child: const Text('Save'),
      ),
    ],
  );
}
