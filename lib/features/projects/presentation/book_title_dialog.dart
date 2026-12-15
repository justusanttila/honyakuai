import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import 'project_controller.dart';

/// Shows a book's whole title, which the app bar has to cut short. The
/// original shows only when editing it.
Future<void> showBookTitleDialog(
  BuildContext context,
  WidgetRef ref,
  Book book,
) {
  final theme = Theme.of(context);
  final translated = book.translatedTitle ?? '';
  final title = translated.isNotEmpty ? translated : book.title;
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Title'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(title, style: theme.textTheme.titleMedium),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(dialogContext).pop();
            editBookTitle(context, ref, book);
          },
          child: const Text('Edit'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Lets the person set the book's English title. Leaving it empty shows
/// the original title again.
Future<void> editBookTitle(
  BuildContext context,
  WidgetRef ref,
  Book book,
) async {
  final result = await showDialog<String>(
    context: context,
    builder: (_) => _EditTitleDialog(book: book),
  );
  if (result == null) return;
  await ref.read(projectControllerProvider).setBookTitle(book, result);
}

/// Owns its text controller, so it is not disposed while the dialog is
/// still closing.
class _EditTitleDialog extends StatefulWidget {
  const _EditTitleDialog({required this.book});

  final Book book;

  @override
  State<_EditTitleDialog> createState() => _EditTitleDialogState();
}

class _EditTitleDialogState extends State<_EditTitleDialog> {
  late final _controller = TextEditingController(
    text: widget.book.translatedTitle ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit title'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('book-title-field'),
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
              widget.book.title,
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
