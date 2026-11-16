import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/providers/database_provider.dart';
import '../providers/chapter_status_provider.dart';

/// Lets the person set a chapter's English title by hand, like "Edit
/// title…" does for books. Leaving it empty shows the original title again,
/// and translating the book's titles fills it in. Returns whether a title
/// was saved.
Future<bool> editChapterTitle(BuildContext context, Chapter chapter) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => _ChapterTitleEditor(chapter: chapter),
  );
  if (result == null || result.trim() == chapter.translatedTitle.trim()) {
    return false;
  }
  await saveChapterTitle(container, chapter.id, result);
  return true;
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

/// Edits the title of the chapter with database id [chapterId].
Future<bool> editChapterTitleById(BuildContext context, int chapterId) async {
  final db = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(databaseProvider);
  final chapter = await db.chaptersDao.getChapter(chapterId);
  if (chapter == null || !context.mounted) return false;
  return editChapterTitle(context, chapter);
}

/// Edits the title of chapter [chapterIndex] of [bookId], as the chapter
/// list numbers them. When [chapterIndices] names several chapters (a
/// batch holding more than one), lists them first so one can be picked.
Future<void> editChapterTitles(
  BuildContext context, {
  required String bookId,
  required List<int> chapterIndices,
}) async {
  final db = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(databaseProvider);
  if (chapterIndices.length == 1) {
    final chapter = await db.chaptersDao.getChapterByBookAndIndex(
      bookId,
      chapterIndices.first,
    );
    if (chapter == null || !context.mounted) return;
    await editChapterTitle(context, chapter);
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (context) => _ChapterTitlesDialog(
      bookId: bookId,
      chapterIndices: chapterIndices.toSet(),
    ),
  );
}

/// The chapters of one batch, each opening the title editor.
class _ChapterTitlesDialog extends ConsumerStatefulWidget {
  const _ChapterTitlesDialog({
    required this.bookId,
    required this.chapterIndices,
  });

  final String bookId;
  final Set<int> chapterIndices;

  @override
  ConsumerState<_ChapterTitlesDialog> createState() =>
      _ChapterTitlesDialogState();
}

class _ChapterTitlesDialogState extends ConsumerState<_ChapterTitlesDialog> {
  late Future<List<Chapter>> _chapters = _load();

  Future<List<Chapter>> _load() async {
    final rows = await ref
        .read(databaseProvider)
        .chaptersDao
        .getChaptersByBook(widget.bookId);
    return [
      for (final c in rows)
        if (widget.chapterIndices.contains(c.chapterIndex)) c,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Chapter titles'),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(
        width: 480,
        child: FutureBuilder<List<Chapter>>(
          future: _chapters,
          builder: (context, snapshot) {
            final chapters = snapshot.data;
            if (chapters == null) {
              return const SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return ListView(
              shrinkWrap: true,
              children: [
                for (final chapter in chapters)
                  ListTile(
                    title: Text(
                      chapter.translatedTitle.trim().isNotEmpty
                          ? chapter.translatedTitle
                          : chapter.title,
                    ),
                    subtitle: chapter.translatedTitle.trim().isNotEmpty
                        ? Text(chapter.title, style: theme.textTheme.bodySmall)
                        : null,
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: () async {
                      final saved = await editChapterTitle(context, chapter);
                      if (saved && mounted) {
                        setState(() {
                          _chapters = _load();
                        });
                      }
                    },
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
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
