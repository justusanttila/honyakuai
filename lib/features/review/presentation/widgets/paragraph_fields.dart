import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../dictation/presentation/dictate_button.dart';
import '../../../ai/presentation/chat_text.dart';
import '../../../paragraphs/domain/chapter_text.dart';
import '../../domain/review_repository.dart';
import '../../domain/selected_place.dart';
import 'searchable_source.dart';

/// Reads and saves the paragraphs [ParagraphFields] edits.
class ParagraphEditor {
  const ParagraphEditor({required this.load, required this.save});

  /// The paragraphs as they are now.
  final Future<List<ChapterParagraph>> Function() load;

  /// Saves the changed translations, by paragraph number, unless one of the
  /// paragraphs no longer reads as in `before`.
  final Future<TranslationEdit> Function(
    Map<int, String> lines,
    Map<int, String?> before,
  )
  save;
}

/// Paragraphs ready to type in, each under its original: Edit in the
/// reader, for a fix that needs no model.
class ParagraphFields extends StatefulWidget {
  const ParagraphFields({
    super.key,
    required this.editor,
    required this.shown,
    required this.selection,
    this.place,
    required this.onDraft,
    required this.onSaved,
    required this.onBack,
    this.onFlag,
    this.flagged = false,
  });

  final ParagraphEditor editor;

  /// Whether the fields are on screen. They read the text when they come
  /// up, and again later unless something typed isn't saved yet.
  final bool shown;

  /// The words that were selected; the cursor starts at them.
  final String selection;

  /// Which of them, when they come up more than once.
  final SelectedPlace? place;

  /// Told whether there is typed text that isn't saved.
  final ValueChanged<bool> onDraft;

  /// Told the saved edit; null when nothing had changed.
  final ValueChanged<TranslationEdit?> onSaved;

  final VoidCallback onBack;

  /// Marks the paragraphs to look at later instead of fixing them now.
  final VoidCallback? onFlag;

  /// They are marked already, so Flag shows its note.
  final bool flagged;

  @override
  State<ParagraphFields> createState() => _ParagraphFieldsState();
}

class _ParagraphFieldsState extends State<ParagraphFields> {
  List<ChapterParagraph> _paragraphs = const [];
  final _controllers = <int, TextEditingController>{};
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.shown) _load();
  }

  @override
  void didUpdateWidget(ParagraphFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown && !oldWidget.shown && _changed().isEmpty) _load();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final List<ChapterParagraph> read;
    try {
      read = await widget.editor.load();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read the text: $e');
      return;
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _paragraphs = [
        for (final p in read)
          if (!p.isPicture) p,
      ];
      for (final p in _paragraphs) {
        final text = p.translation ?? '';
        (_controllers[p.number] ??= TextEditingController()
              ..addListener(_typed))
            .value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: _cursorIn(text)),
        );
      }
    });
  }

  /// Where the selected words start in [text], or its end.
  int _cursorIn(String text) {
    final at =
        widget.place?.indexIn(text, widget.selection) ??
        text.indexOf(widget.selection);
    return at < 0 ? text.length : at;
  }

  void _typed() {
    widget.onDraft(_changed().isNotEmpty);
  }

  /// The translations that read differently now, by paragraph number.
  Map<int, String> _changed() => {
    for (final p in _paragraphs)
      if (ReviewRepository.tidied(_controllers[p.number]!.text) case final text
          when text != ReviewRepository.tidied(p.translation ?? ''))
        p.number: text,
  };

  Future<void> _save() async {
    if (_saving || _paragraphs.isEmpty) return;
    final lines = _changed();
    if (lines.isEmpty) return widget.onSaved(null);
    if (lines.values.any((line) => line.isEmpty)) {
      setState(() => _error = 'A paragraph cannot be empty.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final edit = await widget.editor.save(lines, {
        for (final p in _paragraphs)
          if (lines.containsKey(p.number)) p.number: p.translation,
      });
      if (mounted) widget.onSaved(edit);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, p) in _paragraphs.indexed) ...[
                  if (i > 0) const SizedBox(height: 16),
                  SearchableSource(
                    child: Text(
                      p.source.trim(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.enter): _save,
                    },
                    child: WithDictation(
                      controller: _controllers[p.number]!,
                      builder: (context, microphone) => TextField(
                        key: ValueKey('ask-field-${p.alias}'),
                        controller: _controllers[p.number],
                        autofocus: i == 0,
                        maxLines: null,
                        style: ChatText.of(context),
                        decoration: InputDecoration(
                          suffixIcon: microphone,
                          isDense: true,
                          border: const OutlineInputBorder(),
                          hintText: p.isTranslated
                              ? null
                              : 'Not translated yet',
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        // Above the phone's own buttons once the keyboard is gone.
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Row(
              children: [
                if (widget.onFlag != null)
                  TextButton.icon(
                    key: const ValueKey('ask-flag'),
                    onPressed: _saving ? null : widget.onFlag,
                    icon: Icon(
                      widget.flagged ? Icons.flag : Icons.flag_outlined,
                      size: 18,
                    ),
                    label: Text(widget.flagged ? 'Edit flag' : 'Flag'),
                  ),
                Expanded(
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    overflowAlignment: OverflowBarAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        key: const ValueKey('ask-back'),
                        onPressed: widget.onBack,
                        child: const Text('Back'),
                      ),
                      FilledButton(
                        key: const ValueKey('ask-save'),
                        onPressed: _saving ? null : _save,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
