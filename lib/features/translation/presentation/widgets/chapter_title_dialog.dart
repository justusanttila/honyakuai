import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';
import '../providers/chapter_status_provider.dart';

/// Lets the person set the English title of chapter [chapterIndex] of
/// [bookId] by hand, like "Edit title…" does for books. Leaving it empty
/// shows the original title again, and translating the book's titles fills
/// it in. A title the model suggested is offered, and saving either way
/// settles it.
Future<void> editChapterTitle(
  BuildContext context, {
  required String bookId,
  required int chapterIndex,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final chapter = await container
      .read(databaseProvider)
      .chaptersDao
      .getChapterByBookAndIndex(bookId, chapterIndex);
  if (chapter == null || !context.mounted) return;
  final result = await showDialog<String>(
    context: context,
    builder: (context) => _ChapterTitleEditor(chapter: chapter),
  );
  if (result == null) return;
  if (chapter.suggestedTitle == null &&
      result.trim() == chapter.translatedTitle.trim()) {
    return;
  }
  await saveChapterTitle(container, chapter.id, result);
}

/// Shows the title the model suggested for chapter [chapterIndex] of
/// [bookId] beside the one it has, to use it, keep the old one or write
/// another.
Future<void> showSuggestedTitle(
  BuildContext context, {
  required String bookId,
  required int chapterIndex,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final chapter = await container
      .read(databaseProvider)
      .chaptersDao
      .getChapterByBookAndIndex(bookId, chapterIndex);
  final suggested = chapter?.suggestedTitle;
  if (chapter == null || suggested == null || !context.mounted) return;
  final choice = await showDialog<_TitleChoice>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Suggested title'),
      content: SingleChildScrollView(
        child: TitleComparison(
          title: chapter.title,
          translatedTitle: chapter.translatedTitle,
          suggested: suggested,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(_TitleChoice.edit),
          child: const Text('Edit…'),
        ),
        TextButton(
          key: const Key('suggested-title-keep'),
          onPressed: () => Navigator.of(context).pop(_TitleChoice.keep),
          child: const Text('Keep old'),
        ),
        FilledButton(
          key: const Key('suggested-title-use'),
          onPressed: () => Navigator.of(context).pop(_TitleChoice.use),
          child: const Text('Use it'),
        ),
      ],
    ),
  );
  switch (choice) {
    case _TitleChoice.use:
      await saveChapterTitle(container, chapter.id, suggested);
    case _TitleChoice.keep:
      await saveChapterTitle(container, chapter.id, chapter.translatedTitle);
    case _TitleChoice.edit:
      if (!context.mounted) return;
      await editChapterTitle(
        context,
        bookId: bookId,
        chapterIndex: chapterIndex,
      );
    case null:
  }
}

enum _TitleChoice { use, keep, edit }

/// The title a chapter has, the one suggested for it, and the original when
/// that isn't the one it has, one under the other.
class TitleComparison extends StatelessWidget {
  const TitleComparison({
    super.key,
    required this.title,
    required this.translatedTitle,
    required this.suggested,
  });

  /// The original title.
  final String title;

  /// The translated one; empty while the original is shown.
  final String translatedTitle;
  final String suggested;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final translated = translatedTitle.trim();
    final label = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget row(String name, String text, {TextStyle? style}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$name: ', style: label),
            TextSpan(text: text, style: style),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        row('Now', translated.isEmpty ? title.trim() : translated),
        row(
          'Suggested',
          suggested,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if (translated.isNotEmpty && title.trim().isNotEmpty)
          row('Original', title.trim(), style: label),
      ],
    );
  }
}

/// Stores a hand-written chapter title and has the chapter list and the
/// reader show it.
Future<void> saveChapterTitle(
  ProviderContainer container,
  int chapterId,
  String title,
) async {
  await container
      .read(databaseProvider)
      .chaptersDao
      .setTranslatedTitleByHand(chapterId, title);
  container.read(bookStructureRevisionProvider.notifier).state++;
}

/// The title editor. It owns its text controller, so the controller lives
/// until the dialog has finished closing.
class _ChapterTitleEditor extends StatefulWidget {
  const _ChapterTitleEditor({required this.chapter});

  final Chapter chapter;

  @override
  State<_ChapterTitleEditor> createState() => _ChapterTitleEditorState();
}

class _ChapterTitleEditorState extends State<_ChapterTitleEditor> {
  late final _controller = TextEditingController(
    text: widget.chapter.translatedTitle,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit chapter title'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('chapter-title-field'),
              controller: _controller,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Title',
                helperText: 'Leave empty to show the original title.',
              ),
            ),
            if (widget.chapter.suggestedTitle case final suggested?) ...[
              const SizedBox(height: 12),
              Text(
                'Suggested after translating the chapter:',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              TextButton(
                key: const Key('use-suggested-title'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => _controller.text = suggested,
                child: Text(suggested),
              ),
            ],
            const SizedBox(height: 12),
            SelectableText(
              widget.chapter.title,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
