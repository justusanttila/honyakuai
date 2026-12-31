import 'dart:async';
import 'dart:math' as math;

import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../dictation/presentation/dictate_button.dart';
import '../../../core/presentation/app_snack_bar.dart';
import '../../../core/providers/ai_service_provider.dart';
import '../../../services/app_logger.dart';
import '../../ai/presentation/chat_composer_style.dart';
import '../../review/domain/selected_place.dart';
import '../../review/presentation/review_providers.dart';
import '../../review/presentation/widgets/ask_panel.dart';
import '../domain/reader_document.dart';
import '../domain/reader_flags.dart';
import 'page_turn.dart';

/// The text selected in the reader, as the panel works on it.
class PanelSelection {
  const PanelSelection({
    required this.text,
    required this.passages,
    this.place,
    this.flagged = const {},
    this.original = false,
    this.untranslated = false,
    this.spoken,
  });

  /// The selected words, as shown.
  final String text;

  /// The paragraphs they are in; never empty.
  final List<SelectedPassage> passages;

  /// Which words of the paragraph they are, when it has the same ones
  /// elsewhere too.
  final SelectedPlace? place;

  /// Those of the paragraphs that are flagged already.
  final Set<ParagraphRef> flagged;

  /// The book is read as is: there is no translation to work on.
  final bool original;

  /// The words are original text that has no translation yet.
  final bool untranslated;

  /// What the reader asked aloud while listening. The words are then where
  /// the voice was, and the question is about the page, from its [first] to
  /// its [last] paragraph.
  final ({String question, int first, int last})? spoken;
}

/// What the panel shows over its bottom edge.
enum _View { small, ask, flag }

/// The panel at the bottom of the reader while text is selected.
///
/// It comes up small: a field to ask about the words in, and buttons that
/// explain, edit or open them in Review. Nothing goes to the AI until one is
/// tapped or a question is sent. The same panel then grows with the answer or
/// the paragraphs to type in, over a page that
/// can be scrolled but keeps its place. A question that was asked aloud is
/// answered at once. Flag is under the
/// paragraphs, for a fix left for later.
class SelectionPanel extends ConsumerStatefulWidget {
  const SelectionPanel({
    super.key,
    required this.bookId,
    required this.selection,
    required this.focusNode,
    required this.onHold,
    required this.onExpanded,
    required this.onScrollPage,
    required this.onPageLetGo,
    required this.onClosing,
    required this.onClosed,
    required this.onTranslate,
    required this.onReview,
    required this.openAssistant,
    this.boxKey,
  });

  final String bookId;
  final PanelSelection selection;

  /// Has the focus while anything in the panel does.
  final FocusNode focusNode;

  /// The page's own selection is about to go: the reader keeps the words
  /// marked itself.
  final VoidCallback onHold;

  /// Told when the panel grows over the page and when it is small again.
  final ValueChanged<bool> onExpanded;

  /// Told how far to scroll the page beside the grown panel, and how fast a
  /// finger left it.
  final ValueChanged<double> onScrollPage;
  final ValueChanged<double> onPageLetGo;

  /// Told when the panel starts to slide away, and when it is gone.
  final VoidCallback onClosing;
  final VoidCallback onClosed;
  final VoidCallback onTranslate;
  final VoidCallback onReview;

  /// Brings the Assistant tab into view.
  final VoidCallback openAssistant;

  /// Goes on the room the panel takes, so the reader can keep the selection
  /// clear of it.
  final Key? boxKey;

  @override
  ConsumerState<SelectionPanel> createState() => SelectionPanelState();
}

class SelectionPanelState extends ConsumerState<SelectionPanel>
    with TickerProviderStateMixin {
  final _question = SpokenTextController();
  final _field = FocusNode(debugLabel: 'reader selection question');
  final _note = TextEditingController();
  final _askKey = GlobalKey<AskPanelState>();
  final _contentKey = GlobalKey();

  /// 0 while the panel is below the screen, 1 once it is in place.
  late final _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: pageTurnDuration,
  )..forward();

  /// Leaves the way the page beside it comes down.
  late final _slideCurve = CurvedAnimation(
    parent: _slide,
    curve: Curves.easeOut,
    reverseCurve: pageTurnCurve.flipped,
  );

  /// How far a finger has pulled the panel down.
  late final _pull = AnimationController.unbounded(vsync: this);

  _View _view = _View.small;
  AskPanel? _ask;

  /// The selection the note is for: the page can change under it.
  PanelSelection? _flagging;

  /// Something is being read before the panel grows.
  bool _opening = false;
  bool _savingFlag = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _field.addListener(_fieldFocusChanged);
    if (widget.selection.spoken case final spoken?) {
      // It stays in the field if it can't be asked.
      _question.text = spoken.question;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openAsk(question: spoken.question));
      });
    }
  }

  @override
  void dispose() {
    _slideCurve.dispose();
    _slide.dispose();
    _pull.dispose();
    _question.dispose();
    _field.dispose();
    _note.dispose();
    super.dispose();
  }

  /// How high the panel is once it has grown or shrunk to what it shows, and
  /// the keyboard is gone if nothing here is typed in anymore. Null before
  /// it is laid out.
  double? get restingHeight {
    final content = _contentKey.currentContext?.findRenderObject();
    if (content is! RenderBox || !content.hasSize) return null;
    final media = MediaQuery.of(context);
    return content.size.height +
        (widget.focusNode.hasFocus
            ? media.viewInsets.bottom
            // The keyboard gives the room of the navigation bar back.
            : media.viewPadding.bottom - media.padding.bottom);
  }

  /// Typed text in the panel that isn't saved.
  bool get hasDraft => _askKey.currentState?.hasDraft ?? false;

  /// Asks [question], spoken, in the conversation that is open. False without
  /// one, or while it is still at work.
  bool followUp(String question) =>
      _view == _View.ask &&
      !_closing &&
      (_askKey.currentState?.followUp(question) ?? false);

  /// What is written in the field for a question, if there is one now.
  String? get question => switch (_view) {
    _View.small => _question.text,
    _View.ask => _askKey.currentState?.question,
    _View.flag => null,
  };

  /// Sends that question, as the button in the field does.
  bool sendQuestion() {
    if (_closing || _opening) return false;
    if (_view != _View.small) {
      return _view == _View.ask &&
          (_askKey.currentState?.sendQuestion() ?? false);
    }
    final text = _question.text.trim();
    if (text.isEmpty || ref.read(aiServiceProvider) == null) return false;
    unawaited(_openAsk(question: text));
    return true;
  }

  void _fieldFocusChanged() {
    if (_field.hasFocus) widget.onHold();
  }

  void _show(_View view) {
    setState(() => _view = view);
    widget.onExpanded(view != _View.small);
  }

  /// Back, a tap beside the panel or pulling it down: from the flag to the
  /// paragraphs, from those to the small panel, from anything else out of it.
  Future<void> back() async {
    switch (_view) {
      case _View.small:
        await _close();
      case _View.ask:
        await _askKey.currentState?.leave();
      case _View.flag:
        _toFields();
    }
  }

  void _toSmall() {
    FocusScope.of(context).unfocus();
    _show(_View.small);
    _ask = null;
    _flagging = null;
  }

  /// From the flag back to the paragraphs it was opened from, with what was
  /// typed in them.
  void _toFields() {
    FocusScope.of(context).unfocus();
    _show(_View.ask);
    _flagging = null;
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    widget.onClosing();
    FocusScope.of(context).unfocus();
    await _slide.reverse().orCancel.catchError((_) {});
    if (mounted) widget.onClosed();
  }

  /// Grows into the Ask panel: with an explanation, the answer to
  /// [question], or with [edit] the paragraphs ready to type in.
  Future<void> _openAsk({String? question, bool edit = false}) async {
    if (_opening || _closing) return;
    if (!edit && ref.read(aiServiceProvider) == null) {
      Snacks.of(context).warning('Choose a model in Settings first.');
      return;
    }
    final selection = widget.selection;
    // A selection over two chapters is about the first.
    final chapterIndex = selection.passages.first.ref.chapterIndex;
    final numbers = [
      for (final p in selection.passages)
        if (p.ref.chapterIndex == chapterIndex) p.ref.number,
    ];
    _opening = true;
    widget.onHold();
    final AskPanel? panel;
    try {
      panel = await loadAskPanel(
        context,
        ref,
        key: _askKey,
        bookId: widget.bookId,
        chapterIndex: chapterIndex,
        first: numbers.reduce(math.min),
        last: numbers.reduce(math.max),
        selection: selection.text,
        place: selection.place,
        question: question,
        readsAnswer:
            question != null &&
            (selection.spoken != null || _question.hasSpoken),
        // The original shows where there is no translation.
        inSource: selection.untranslated,
        original: selection.original,
        startEditing: edit,
        heardOn: switch (selection.spoken) {
          final spoken? => (first: spoken.first, last: spoken.last),
          null => null,
        },
        onFlag: _openFlag,
        flagged: _allFlagged(selection),
        openAssistant: widget.openAssistant,
        onBack: _toSmall,
        onClosed: () => unawaited(_close()),
      );
    } finally {
      _opening = false;
    }
    if (panel == null || !mounted || _closing) return;
    if (question != null) _question.clear();
    _ask = panel;
    _show(_View.ask);
  }

  bool _allFlagged(PanelSelection selection) =>
      selection.passages.every((p) => selection.flagged.contains(p.ref));

  Future<void> _openFlag() async {
    if (_opening || _closing) return;
    final selection = widget.selection;
    _opening = true;
    // Flagging a flagged passage again edits its flag: start from its note.
    String? note;
    for (final passage in selection.passages) {
      if (!selection.flagged.contains(passage.ref)) continue;
      try {
        note = await flagNoteOf(
          ref.read(reviewRepositoryProvider),
          widget.bookId,
          passage.ref,
        );
      } catch (e) {
        // The flag still opens, with an empty note to write over.
        AppLogger().w('Could not read the note of a flagged passage', error: e);
      }
      if (note != null || !mounted) break;
    }
    _opening = false;
    if (!mounted || _closing) return;
    _note.text = note ?? '';
    _flagging = selection;
    FocusScope.of(context).unfocus();
    _show(_View.flag);
  }

  Future<void> _saveFlag({bool remove = false}) async {
    final selection = _flagging;
    if (selection == null || _savingFlag) return;
    final snacks = Snacks.of(context);
    final repository = ref.read(reviewRepositoryProvider);
    final passages = selection.passages;
    setState(() => _savingFlag = true);
    try {
      if (remove) {
        await clearFlags(repository, widget.bookId, passages.map((p) => p.ref));
      } else {
        await flagPassages(
          repository,
          widget.bookId,
          passages,
          note: _note.text,
        );
      }
      snacks.success(
        remove
            ? 'Flag removed.'
            : _allFlagged(selection)
            ? 'Flag updated.'
            : passages.length == 1
            ? 'Flagged ${passages.first.ref.alias}. It is listed on the Review tab.'
            : 'Flagged ${passages.length} paragraphs. They are listed on the Review tab.',
      );
      if (!mounted) return;
      if (_askKey.currentState?.hasDraft ?? false) {
        // Typed text that isn't saved yet stays open.
        setState(() => _savingFlag = false);
        _toFields();
      } else {
        await _close();
      }
    } catch (e) {
      snacks.error('Could not save the flag: $e');
      if (mounted) setState(() => _savingFlag = false);
    }
  }

  void _pulled(DragUpdateDetails details) =>
      _pull.value = math.max(0, _pull.value + details.delta.dy);

  Future<void> _letGo(double speed) async {
    final box = context.findRenderObject() as RenderBox?;
    final far = _pull.value > math.min(120, (box?.size.height ?? 600) / 6);
    if (speed > 700 || (far && speed > -200)) await back();
    // Still there when it went to the small panel, or when typed text is
    // kept.
    if (mounted && !_closing) {
      unawaited(
        _pull
            .animateTo(
              0,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
            )
            .orCancel
            .catchError((_) {}),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final expanded = _view != _View.small;
    final panel = Material(
      color: colors.surfaceContainerLow,
      elevation: 6,
      shadowColor: Colors.black,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: GestureDetector(
        // Also keeps taps on the panel from reaching the page.
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        onVerticalDragUpdate: _pulled,
        onVerticalDragEnd: (details) =>
            unawaited(_letGo(details.primaryVelocity ?? 0)),
        onVerticalDragCancel: () => unawaited(_letGo(0)),
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              key: _contentKey,
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Handle(slim: !expanded),
                  if (_view == _View.small)
                    Flexible(
                      child: _small(keyboard > 0 && widget.focusNode.hasFocus),
                    )
                  else ...[
                    // Kept under the flag, with what was typed.
                    Flexible(
                      flex: _view == _View.ask ? 1 : 0,
                      child: Offstage(
                        offstage: _view != _View.ask,
                        child: _ask!,
                      ),
                    ),
                    if (_view == _View.flag) Flexible(child: _flag(context)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Stack(
      children: [
        // Beside a grown panel a tap closes it. The page can be scrolled to
        // read around the words, but not turned.
        if (expanded && !_closing)
          Positioned.fill(
            child: Listener(
              onPointerSignal: (event) => GestureBinding
                  .instance
                  .pointerSignalResolver
                  .register(event, (event) {
                    if (event is PointerScrollEvent) {
                      widget.onScrollPage(event.scrollDelta.dy);
                    }
                  }),
              child: GestureDetector(
                key: const ValueKey('selection-panel-beside'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => unawaited(back()),
                onVerticalDragUpdate: (details) =>
                    widget.onScrollPage(-details.delta.dy),
                onVerticalDragEnd: (details) =>
                    widget.onPageLetGo(details.velocity.pixelsPerSecond.dy),
                onHorizontalDragStart: (_) {},
              ),
            ),
          ),
        Positioned.fill(
          top: MediaQuery.paddingOf(context).top,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: SizeChangedLayoutNotifier(
                child: KeyedSubtree(
                  key: widget.boxKey,
                  child: Focus(
                    focusNode: widget.focusNode,
                    canRequestFocus: false,
                    skipTraversal: true,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([_slideCurve, _pull]),
                      builder: (context, child) => Transform.translate(
                        offset: Offset(0, _pull.value),
                        child: FractionalTranslation(
                          translation: Offset(0, 1 - _slideCurve.value),
                          child: child,
                        ),
                      ),
                      child: panel,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The buttons over the field, which keeps its place when the panel
  /// grows. They go while the keyboard is up, to leave more of the page.
  Widget _small(bool typing) {
    final selection = widget.selection;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!typing)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                _Action(
                  icon: Icons.lightbulb_outline,
                  label: 'Explain',
                  onTap: _openAsk,
                ),
                if (!selection.original) ...[
                  if (selection.untranslated)
                    _Action(
                      icon: Icons.translate,
                      label: 'Translate',
                      onTap: widget.onTranslate,
                    )
                  else
                    _Action(
                      icon: Icons.edit_outlined,
                      label: 'Edit',
                      onTap: () => _openAsk(edit: true),
                    ),
                  _Action(
                    icon: Icons.rate_review_outlined,
                    label: 'Review',
                    tooltip: 'Open in Review',
                    onTap: widget.onReview,
                  ),
                ],
              ],
            ),
          ),
        Flexible(
          child: SafeArea(
            top: false,
            child: ConversationComposer(
              controller: _question,
              focusNode: _field,
              hintText: 'Ask about this…',
              submitInsideField: true,
              decoration: ChatComposerStyle.decoration(context),
              actionBuilder: ChatComposerStyle.actionFor(_question),
              submitOnEnter: true,
              onSubmit: (text) => _openAsk(question: text),
            ),
          ),
        ),
      ],
    );
  }

  Widget _flag(BuildContext context) {
    final theme = Theme.of(context);
    final selection = _flagging!;
    final flagged = _allFlagged(selection);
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
                for (final passage in selection.passages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '“${passage.quote}”',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.enter): _saveFlag,
                  },
                  child: WithDictation(
                    controller: _note,
                    builder: (context, microphone) => TextField(
                      key: const ValueKey('flag-note'),
                      controller: _note,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        suffixIcon: microphone,
                        isDense: true,
                        hintText: 'Add a note (optional)',
                        // Dim, so it never reads as typed text.
                        hintStyle: TextStyle(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.4,
                          ),
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                if (flagged)
                  TextButton(
                    key: const ValueKey('flag-remove'),
                    onPressed: _savingFlag
                        ? null
                        : () => _saveFlag(remove: true),
                    child: const Text('Remove flag'),
                  ),
                TextButton(
                  key: const ValueKey('flag-back'),
                  onPressed: _toFields,
                  child: const Text('Back'),
                ),
                FilledButton(
                  key: const ValueKey('flag-save'),
                  onPressed: _savingFlag ? null : _saveFlag,
                  child: Text(flagged ? 'Save' : 'Flag'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One of the small panel's buttons. They share the width, and a long word
/// or large text shrinks rather than being cut off.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final button = InkWell(
      key: ValueKey('selection-${label.toLowerCase()}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 44,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.onSurface),
              const SizedBox(width: 6),
              Text(label, style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
    return Expanded(
      child: Semantics(
        button: true,
        child: tooltip == null
            ? button
            : Tooltip(message: tooltip, child: button),
      ),
    );
  }
}

/// The bar to pull the panel down by.
class _Handle extends StatelessWidget {
  const _Handle({required this.slim});

  final bool slim;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 32,
      height: 4,
      margin: slim
          ? const EdgeInsets.only(top: 10, bottom: 4)
          : const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}
