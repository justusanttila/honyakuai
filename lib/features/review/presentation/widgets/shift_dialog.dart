part of 'chapter_review_view.dart';

/// Which way the translations go, and up to which paragraph (the chapter's
/// last when [to] is null).
class ShiftChoice {
  const ShiftChoice({required this.down, this.to});

  final bool down;
  final int? to;
}

/// Asks how to move the translations from a paragraph on, when a skipped or
/// split one has put them all one off, and shows how the first lines read
/// after it.
class ShiftTranslationsDialog extends StatefulWidget {
  const ShiftTranslationsDialog({
    super.key,
    required this.text,
    required this.from,
    this.suggested,
  });

  final ChapterText text;
  final ChapterParagraph from;

  /// The move the checks suggest, filled in to begin with.
  final Misalignment? suggested;

  @override
  State<ShiftTranslationsDialog> createState() =>
      _ShiftTranslationsDialogState();
}

class _ShiftTranslationsDialogState extends State<ShiftTranslationsDialog> {
  /// How many paragraphs the preview shows.
  static const _shown = 4;

  late bool _down = widget.suggested?.down ?? _can(down: true);
  late final _to = TextEditingController(
    text: switch (widget.suggested?.to) {
      final to? => ChapterText.aliasFor(widget.text.chapterIndex, to),
      null => '',
    },
  );

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  bool _can({required bool down}) {
    try {
      shiftTranslations(widget.text, from: widget.from.number, down: down);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  /// The last paragraph as typed, `c12.40` or just `40`; null for the
  /// chapter's end.
  int? get _last {
    final typed = _to.text.trim();
    if (typed.isEmpty) return null;
    return ChapterText.parseAlias(typed)?.number ?? int.tryParse(typed) ?? -1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ShiftedText? shifted;
    String? error;
    try {
      shifted = shiftTranslations(
        widget.text,
        from: widget.from.number,
        to: _last,
        down: _down,
      );
    } on ArgumentError {
      error = _last == null
          ? 'There is nothing to move that way.'
          : 'Not a paragraph after ${widget.from.alias}.';
    }
    final start = widget.text.indexOf(widget.from.number);
    final first = _down || start == 0 ? start : start - 1;

    return AlertDialog(
      title: Text('Move translations from ${widget.from.alias}'),
      scrollable: true,
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  enabled: _can(down: true),
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  label: const Text('Down'),
                ),
                ButtonSegment(
                  value: false,
                  enabled: _can(down: false),
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  label: const Text('Up'),
                ),
              ],
              selected: {_down},
              onSelectionChanged: (value) =>
                  setState(() => _down = value.single),
            ),
            const SizedBox(height: 8),
            Text(
              _down
                  ? 'For a paragraph the translation skipped. '
                        '${widget.from.alias} is left empty and each '
                        'translation goes one paragraph down.'
                  : 'For a paragraph the translation split in two. The text '
                        'of ${widget.from.alias} joins the paragraph above '
                        'and the rest goes one paragraph up.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('shift-to'),
              controller: _to,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Up to paragraph (empty: the end of the chapter)',
                hintText: widget.text.paragraphs.last.alias,
                errorText: error,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (shifted != null) ...[
              const SizedBox(height: 12),
              Text('After the move', style: theme.textTheme.titleSmall),
              for (final p
                  in shifted.text.paragraphs.skip(first).take(_shown)) ...[
                const Divider(height: 12),
                Text(
                  '${p.alias}  ${p.source}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  p.translation ?? 'Not translated',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: p.isTranslated
                      ? null
                      : TextStyle(
                          color: theme.colorScheme.error,
                          fontStyle: FontStyle.italic,
                        ),
                ),
              ],
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: shifted == null
              ? null
              : () =>
                    Navigator.pop(context, ShiftChoice(down: _down, to: _last)),
          child: const Text('Move'),
        ),
      ],
    );
  }
}
