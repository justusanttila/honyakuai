part of 'reader_view.dart';

class _FlagResult {
  const _FlagResult({this.note = '', this.remove = false});
  final String note;
  final bool remove;
}

class _FlagDialog extends StatefulWidget {
  const _FlagDialog({
    required this.passages,
    required this.alreadyFlagged,
    this.initialNote = '',
  });

  final List<SelectedPassage> passages;
  final bool alreadyFlagged;

  /// The note of the flag being edited.
  final String initialNote;

  @override
  State<_FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<_FlagDialog> {
  late final _note = TextEditingController(text: widget.initialNote);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _FlagResult(note: _note.text));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
        widget.alreadyFlagged ? 'Edit flag' : 'Flag for retranslation',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final passage in widget.passages)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${passage.ref.alias}  ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                        TextSpan(
                          text: '“${passage.quote}”',
                          style: const TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ],
                    ),
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                autofocus: true,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'What seems off? (optional)',
                  hintText: 'Wrong name, unclear, sounds unnatural…',
                  // Dim, so the example never reads as typed text.
                  hintStyle: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.55,
                    ),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.alreadyFlagged)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const _FlagResult(remove: true)),
            child: const Text('Remove flag'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.alreadyFlagged ? 'Save' : 'Flag'),
        ),
      ],
    );
  }
}
