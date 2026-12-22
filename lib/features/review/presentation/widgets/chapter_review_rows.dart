part of 'chapter_review_view.dart';

/// Swiping a paragraph either way adds it to the assistant's next message
/// (or takes it out). The row only slides a short way, with growing
/// resistance, and springs back on release; past [_trigger] the icon fills
/// in and a tick of haptics says letting go will count. The book screen's
/// tabs don't swipe, so the gesture is free here.
class _AddSwipe extends StatefulWidget {
  const _AddSwipe({
    super.key,
    required this.added,
    required this.onSwiped,
    required this.child,
  });

  final bool added;
  final VoidCallback onSwiped;
  final Widget child;

  @override
  State<_AddSwipe> createState() => _AddSwipeState();
}

/// How far the row can slide at most.
const double _maxSlide = 72;

/// How far it has to slide for the swipe to count.
const double _trigger = 48;

class _AddSwipeState extends State<_AddSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _back =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 220),
      )..addListener(
        () => setState(() => _offset = _backTween.transform(_back.value)),
      );

  /// The finger's travel since the drag started.
  double _drag = 0;

  /// Where the row is drawn: [_drag] eased toward [_maxSlide].
  double _offset = 0;
  Tween<double> _backTween = Tween(begin: 0, end: 0);
  bool _armed = false;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  static double _eased(double drag) {
    final sign = drag.sign;
    final d = drag.abs();
    // Follows the finger at first, then flattens out at _maxSlide.
    return sign * _maxSlide * (1 - math.exp(-d / _maxSlide));
  }

  void _start(DragStartDetails _) {
    _back.stop();
    _drag = _offset == 0
        ? 0
        : -_maxSlide *
              math.log(1 - (_offset.abs() / _maxSlide).clamp(0, 0.99)) *
              _offset.sign;
    _armed = false;
  }

  void _update(DragUpdateDetails details) {
    _drag += details.primaryDelta ?? 0;
    final offset = _eased(_drag);
    final armed = offset.abs() >= _trigger;
    if (armed && !_armed) HapticFeedback.lightImpact();
    setState(() {
      _offset = offset;
      _armed = armed;
    });
  }

  void _end(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    // A quick flick counts too, if it went the same way.
    final flicked =
        velocity.abs() > 700 &&
        velocity.sign == _offset.sign &&
        _offset.abs() > 16;
    if (_armed || flicked) widget.onSwiped();
    _springBack();
  }

  void _springBack() {
    _armed = false;
    _drag = 0;
    if (_offset == 0) return;
    _backTween = Tween(begin: _offset, end: 0);
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final added = widget.added;
    final background = added
        ? colors.surfaceContainerHighest
        : colors.secondaryContainer;
    final foreground = added
        ? colors.onSurfaceVariant
        : colors.onSecondaryContainer;
    final reveal = (_offset.abs() / _trigger).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _start,
      onHorizontalDragUpdate: _update,
      onHorizontalDragEnd: _end,
      onHorizontalDragCancel: _springBack,
      child: Stack(
        children: [
          if (_offset != 0)
            Positioned.fill(
              child: ColoredBox(
                color: background,
                child: Align(
                  alignment: _offset > 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: SizedBox(
                    width: _offset.abs(),
                    child: Center(
                      child: Opacity(
                        opacity: reveal,
                        child: Transform.scale(
                          scale: _armed ? 1.15 : 0.6 + 0.4 * reveal,
                          child: Icon(
                            added
                                ? (_armed
                                      ? Icons.remove_circle
                                      : Icons.remove_circle_outline)
                                : (_armed
                                      ? Icons.add_comment
                                      : Icons.add_comment_outlined),
                            color: foreground,
                            semanticLabel: added
                                ? 'Remove from assistant'
                                : 'Add to assistant',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(offset: Offset(_offset, 0), child: widget.child),
        ],
      ),
    );
  }
}

class _ParagraphRow extends StatelessWidget {
  const _ParagraphRow({
    this.highlighted = false,
    this.added = false,
    required this.paragraph,
    required this.showSource,
    required this.issues,
    required this.editing,
    required this.controller,
    required this.enabled,
    required this.onEdit,
    required this.onCancel,
    required this.onSave,
    required this.onApplySuggestion,
    required this.onDismiss,
    required this.onIgnore,
    required this.onRetranslate,
    required this.onNote,
    required this.onAsk,
    required this.onAskSource,
    required this.onToggleAdded,
    this.onJoin,
    this.onSplit,
    this.onShift,
  });

  /// Adds the paragraph to the assistant's next message, or takes it out.
  final VoidCallback onToggleAdded;

  /// Opened from the reader, or worked on last.
  final bool highlighted;

  /// Goes with the assistant's next message.
  final bool added;
  final ChapterParagraph paragraph;
  final bool showSource;
  final List<TranslationIssue> issues;
  final bool editing;
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onEdit;
  final VoidCallback onCancel;
  final ValueChanged<String> onSave;
  final ValueChanged<TranslationIssue> onApplySuggestion;
  final ValueChanged<TranslationIssue> onDismiss;
  final ValueChanged<TranslationIssue> onIgnore;
  final VoidCallback onRetranslate;

  /// Adds or edits the paragraph's note.
  final VoidCallback onNote;

  /// Asks the model to explain the selected words of the paragraph being
  /// edited (or all of it).
  final VoidCallback onAsk;

  /// Asks the model to explain the given words selected in the Japanese.
  final ValueChanged<String> onAskSource;

  /// Joins the paragraph to the one before it; null for a chapter's
  /// first.
  final VoidCallback? onJoin;

  /// Splits the paragraph into the original's lines again; null unless it
  /// was joined.
  final VoidCallback? onSplit;

  /// Moves the translations from here on along the paragraphs; null where
  /// there is nothing to move.
  final VoidCallback? onShift;

  /// What a right click on the translation offers: the row's actions that
  /// otherwise sit behind a tap, a swipe or the editor's buttons.
  Future<void> _menu(BuildContext context, Offset at) async {
    final hasNote = issues.any((i) => i.code == readerFlagCode);
    final fixes = _lineFixes(
      onJoin: onJoin,
      onSplit: onSplit,
      onShift: onShift,
    );
    final actions = <String, VoidCallback>{
      'Edit': onEdit,
      if (paragraph.source.trim().isNotEmpty)
        'Ask about the Japanese': () => onAskSource(paragraph.source.trim()),
      'Translate again': onRetranslate,
      hasNote ? 'Edit note…' : 'Add note…': onNote,
      added
              ? 'Take out of the assistant message'
              : 'Add to the assistant '
                    'message':
          onToggleAdded,
      if (fixes.isNotEmpty)
        'Fix lines…': () async {
          final fix = await showMenuAt<VoidCallback>(context, at, fixes);
          fix?.call();
        },
    };
    final labels = actions.keys.toList();
    final chosen = await showMenuAt<int>(context, at, [
      for (var i = 0; i < labels.length; i++)
        PopupMenuItem(value: i, child: Text(labels[i])),
    ]);
    if (chosen != null) actions[labels[chosen]]!();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final worst = issues.isEmpty
        ? null
        : issues
              .map((i) => i.severity)
              .reduce((a, b) => a.index < b.index ? a : b);
    final english = paragraph.translation;
    final source = _SelectableSource(
      key: ValueKey(('review-source', paragraph.alias)),
      text: paragraph.source,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      onAsk: onAskSource,
    );
    final Widget target = editing
        ? _Editor(
            controller: controller,
            onSave: onSave,
            onCancel: onCancel,
            onJoin: onJoin,
            onSplit: onSplit,
            onShift: onShift,
            onNote: onNote,
            onRetranslate: onRetranslate,
            onAsk: onAsk,
            savedText: paragraph.translation ?? '',
            hasNote: issues.any((i) => i.code == readerFlagCode),
          )
        : InkWell(
            onTap: enabled ? onEdit : null,
            onSecondaryTapUp: enabled
                ? (details) => _menu(context, details.globalPosition)
                : null,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                english ?? 'Not translated',
                style: english == null
                    ? theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                        fontStyle: FontStyle.italic,
                      )
                    : theme.textTheme.bodyMedium,
              ),
            ),
          );

    return Container(
      decoration: BoxDecoration(
        color: highlighted ? theme.colorScheme.primaryContainer : null,
        border: Border(
          left: BorderSide(
            color: worst != null
                ? issueColor(context, worst)
                : highlighted
                ? theme.colorScheme.primary
                : Colors.transparent,
            width: 3,
          ),
          bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final alias = SizedBox(
                width: 56,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      paragraph.alias,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    if (added)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Tooltip(
                          message: 'Goes with the next assistant message',
                          child: Icon(
                            Icons.add_comment,
                            size: 16,
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ),
                  ],
                ),
              );
              if (!showSource) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    alias,
                    Expanded(child: target),
                  ],
                );
              }
              if (constraints.maxWidth < 640) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    alias,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [source, const SizedBox(height: 4), target],
                      ),
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  alias,
                  Expanded(child: source),
                  const SizedBox(width: 16),
                  Expanded(child: target),
                ],
              );
            },
          ),
          for (final issue in issues)
            Padding(
              padding: const EdgeInsets.only(left: 56, top: 4),
              child: _IssueTile(
                issue: issue,
                onApply: issue.suggestion != null && enabled
                    ? () => onApplySuggestion(issue)
                    : null,
                onRetranslate:
                    enabled && PassageFlagKind.all.contains(issue.code)
                    ? onRetranslate
                    : null,
                onDismiss: () => onDismiss(issue),
                onIgnore:
                    enabled &&
                        issue.origin == IssueOrigin.check &&
                        issue.severity != IssueSeverity.error
                    ? () => onIgnore(issue)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

/// The Japanese of a paragraph, selectable to copy or explain.
///
/// With a mouse it is a [SelectionArea] at all times: drag to select. On a
/// touch screen a selection area would take the finger's sideways swipe
/// that adds the row to the assistant message, so the text turns
/// selectable only on a long-press, which selects the whole paragraph
/// with handles to narrow it; it goes back to plain text once the
/// selection is cleared.
class _SelectableSource extends StatefulWidget {
  const _SelectableSource({
    super.key,
    required this.text,
    required this.style,
    required this.onAsk,
  });

  final String text;
  final TextStyle? style;

  /// Opens Ask on the selected words.
  final ValueChanged<String> onAsk;

  @override
  State<_SelectableSource> createState() => _SelectableSourceState();
}

class _SelectableSourceState extends State<_SelectableSource> {
  final _textKey = GlobalKey();
  String _selected = '';

  /// A long-press turned the text selectable (touch screens).
  bool _selecting = false;

  static bool get _touchFirst => switch (defaultTargetPlatform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => true,
    _ => false,
  };

  void _startSelecting() {
    HapticFeedback.selectionClick();
    setState(() => _selecting = true);
    SelectableRegionState? region() => mounted
        ? _textKey.currentContext
              ?.findAncestorStateOfType<SelectableRegionState>()
        : null;
    // The region can show its handles and menu only once the selection
    // has been laid out, so select once to lay it out, then again a frame
    // later with handles and menu.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      region()?.selectAll();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        region()?.selectAll(SelectionChangedCause.toolbar);
      });
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  void _selectionChanged(SelectedContent? content) {
    final text = (content?.plainText ?? '').trim();
    final had = _selected.isNotEmpty;
    _selected = text;
    // Cleared after having had a selection: back to plain text.
    if (_touchFirst && _selecting && had && text.isEmpty && mounted) {
      setState(() => _selecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.text, key: _textKey, style: widget.style);
    if (_touchFirst && !_selecting) {
      return GestureDetector(onLongPress: _startSelecting, child: text);
    }
    return SelectionArea(
      onSelectionChanged: _selectionChanged,
      contextMenuBuilder: (context, state) {
        final selected = _selected;
        return AdaptiveTextSelectionToolbar.buttonItems(
          anchors: state.contextMenuAnchors,
          buttonItems: [
            if (selected.isNotEmpty)
              ContextMenuButtonItem(
                label: 'Ask',
                onPressed: () {
                  state.hideToolbar();
                  widget.onAsk(selected);
                },
              ),
            ...state.contextMenuButtonItems,
          ],
        );
      },
      child: text,
    );
  }
}

/// What Fix lines… offers, for where the translation and the original don't
/// line up.
List<PopupMenuEntry<VoidCallback>> _lineFixes({
  VoidCallback? onJoin,
  VoidCallback? onSplit,
  VoidCallback? onShift,
}) => [
  if (onJoin != null)
    PopupMenuItem(
      key: const ValueKey('review-join-previous'),
      value: onJoin,
      child: const Text('Join with previous'),
    ),
  if (onSplit != null)
    PopupMenuItem(
      key: const ValueKey('review-split'),
      value: onSplit,
      child: const Text('Split joined lines'),
    ),
  if (onShift != null)
    PopupMenuItem(
      key: const ValueKey('review-shift'),
      value: onShift,
      child: const Text('Move translations up or down…'),
    ),
];

class _Editor extends StatelessWidget {
  const _Editor({
    required this.controller,
    required this.onSave,
    required this.onCancel,
    required this.onNote,
    required this.onAsk,
    required this.onRetranslate,
    required this.savedText,
    required this.hasNote,
    this.onJoin,
    this.onSplit,
    this.onShift,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSave;
  final VoidCallback onCancel;

  /// Adds a note to the paragraph, or edits the one it has.
  final VoidCallback onNote;
  final bool hasNote;

  /// Opens Ask on the selected words, or the whole paragraph.
  final VoidCallback onAsk;

  /// Translates the paragraph again.
  final VoidCallback onRetranslate;

  /// The translation as it is stored.
  final String savedText;

  /// Joins the paragraph to the one before it.
  final VoidCallback? onJoin;

  /// Splits a joined paragraph again.
  final VoidCallback? onSplit;

  /// Moves the translations from here on along the paragraphs.
  final VoidCallback? onShift;

  void _save() {
    final text = ReviewRepository.tidied(controller.text);
    if (text.isNotEmpty) onSave(text);
  }

  @override
  Widget build(BuildContext context) {
    final fixes = _lineFixes(
      onJoin: onJoin,
      onSplit: onSplit,
      onShift: onShift,
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter): _save,
        const SingleActivator(LogicalKeyboardKey.escape): onCancel,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          TextField(
            controller: controller,
            autofocus: true,
            maxLines: null,
            contextMenuBuilder: (context, state) {
              final selection = state.textEditingValue.selection;
              return AdaptiveTextSelectionToolbar.buttonItems(
                anchors: state.contextMenuAnchors,
                buttonItems: [
                  if (selection.isValid && !selection.isCollapsed)
                    ContextMenuButtonItem(
                      label: 'Ask',
                      onPressed: () {
                        state.hideToolbar();
                        onAsk();
                      },
                    ),
                  ...state.contextMenuButtonItems,
                ],
              );
            },
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                key: const ValueKey('review-ask'),
                onPressed: onAsk,
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: const Text('Ask'),
              ),
              // It would replace typing that isn't saved.
              ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, value, _) => TextButton.icon(
                  key: const ValueKey('review-retranslate'),
                  onPressed: value.text.trim() == savedText.trim()
                      ? onRetranslate
                      : null,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Translate again'),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('review-note'),
                onPressed: onNote,
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: Text(hasNote ? 'Edit note' : 'Add note'),
              ),
              if (fixes.isNotEmpty)
                Builder(
                  builder: (context) => TextButton.icon(
                    key: const ValueKey('review-fix-lines'),
                    onPressed: () async {
                      final button = context.findRenderObject()! as RenderBox;
                      final fix = await showMenuAt<VoidCallback>(
                        context,
                        button.localToGlobal(Offset.zero),
                        fixes,
                      );
                      fix?.call();
                    },
                    icon: const Icon(Icons.format_line_spacing, size: 18),
                    label: const Text('Fix lines…'),
                  ),
                ),
              TextButton(onPressed: onCancel, child: const Text('Cancel')),
              const SizedBox(width: 4),
              FilledButton(onPressed: _save, child: const Text('Save')),
            ],
          ),
        ],
      ),
    );
  }
}

class _IssueTile extends StatelessWidget {
  const _IssueTile({
    required this.issue,
    this.onApply,
    this.onDismiss,
    this.onIgnore,
    this.onRetranslate,
  });

  final TranslationIssue issue;
  final VoidCallback? onApply;
  final VoidCallback? onDismiss;

  /// Hides a check issue for good (for false alarms).
  final VoidCallback? onIgnore;

  /// Translates the paragraph again.
  final VoidCallback? onRetranslate;

  /// A flag shows just its note.
  String get _message {
    if (issue.code != readerFlagCode) return issue.message;
    final note = ReadingFlag(0, issue).note;
    return note.isEmpty ? 'Flagged' : note;
  }

  @override
  Widget build(BuildContext context) {
    final color = issueColor(context, issue.severity);
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              issue.code == readerFlagCode
                  ? Icons.flag_outlined
                  : issue.origin == IssueOrigin.check
                  ? Icons.rule
                  : Icons.rate_review_outlined,
              size: 16,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_message, style: theme.textTheme.bodySmall),
                if (issue.suggestion != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Suggestion: ${issue.suggestion}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (onApply != null)
            TextButton(onPressed: onApply, child: const Text('Apply')),
          if (onRetranslate != null)
            IconButton(
              tooltip: 'Translate this paragraph again',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              icon: const Icon(Icons.refresh),
              onPressed: onRetranslate,
            ),
          if (onIgnore != null)
            IconButton(
              tooltip: 'Ignore: not a real problem',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              icon: const Icon(Icons.visibility_off_outlined),
              onPressed: onIgnore,
            ),
          if (onDismiss != null && issue.origin != IssueOrigin.check)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              iconSize: 16,
              icon: const Icon(Icons.close),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
