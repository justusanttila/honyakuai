part of 'chapter_review_view.dart';

/// What [ParagraphNoteDialog] answers: the note, or that the note should
/// go.
class ParagraphNoteResult {
  const ParagraphNoteResult({this.note = '', this.remove = false});

  final String note;
  final bool remove;
}

/// Adds a note to one paragraph in Review, or edits or removes the one it
/// has. Notes are the same flags as those made while reading.
class ParagraphNoteDialog extends StatefulWidget {
  const ParagraphNoteDialog({super.key, required this.alias, this.initialNote});

  final String alias;

  /// The paragraph's note when it has one already (may be empty).
  final String? initialNote;

  @override
  State<ParagraphNoteDialog> createState() => _ParagraphNoteDialogState();
}

class _ParagraphNoteDialogState extends State<ParagraphNoteDialog> {
  late final _note = TextEditingController(text: widget.initialNote ?? '');

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() => Navigator.pop(context, ParagraphNoteResult(note: _note.text));

  @override
  Widget build(BuildContext context) {
    final editing = widget.initialNote != null;
    final hint = Theme.of(context).colorScheme.onSurfaceVariant;
    return AlertDialog(
      title: Text(
        editing
            ? 'Edit note on ${widget.alias}'
            : 'Add note to ${widget.alias}',
      ),
      content: SizedBox(
        width: 480,
        child: WithDictation(
          controller: _note,
          builder: (context, microphone) => TextField(
            key: const ValueKey('review-note-field'),
            controller: _note,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            decoration: InputDecoration(
              suffixIcon: microphone,
              labelText: 'What seems off? (optional)',
              hintText: 'Wrong name, unclear, sounds unnatural…',
              hintStyle: TextStyle(color: hint.withValues(alpha: 0.55)),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ),
      actions: [
        if (editing)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const ParagraphNoteResult(remove: true)),
            child: const Text('Remove note'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: Text(editing ? 'Save' : 'Add')),
      ],
    );
  }
}
