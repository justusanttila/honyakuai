import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

import '../../../../core/presentation/context_menu.dart';
import '../../../../core/providers/ai_service_provider.dart';
import '../../../../core/providers/database_provider.dart';
import '../../../../core/providers/project_provider.dart';
import '../../../glossary/data/models/glossary.dart';
import '../../../reader/domain/reader_document.dart' show ParagraphRef;
import '../../../reader/domain/reader_flags.dart';
import '../../../translation/domain/session/translation_context_settings.dart';
import '../../../translation/presentation/providers/translation_state_provider.dart'
    show activeRunProvider;
import '../../domain/added_paragraphs.dart';
import '../../domain/batch_document.dart';
import '../../domain/editor_tools.dart';
import '../../domain/note_navigation.dart';
import '../../domain/passage_retranslator.dart';
import '../../domain/review_position.dart';
import '../../domain/review_repository.dart';
import '../../domain/translation_issue.dart';
import '../review_providers.dart';
import 'editor_chat_panel.dart';
import 'explain_sheet.dart';
import 'passage_fix_dialog.dart';
import 'review_status.dart';
import '../../../../core/presentation/app_snack_bar.dart';

/// One batch side by side: Japanese and English per paragraph, the issues
/// found, and editing by hand.
class BatchReviewView extends ConsumerStatefulWidget {
  const BatchReviewView({
    super.key,
    required this.bookId,
    required this.batch,
    this.picker,
  });

  final String bookId;
  final ReviewBatch batch;

  /// The batch picker of narrow windows. Given, the header is one bar:
  /// the picker, the note arrows and the batch's buttons, with no title
  /// of its own (the picker already names the batch).
  final Widget? picker;

  @override
  ConsumerState<BatchReviewView> createState() => _BatchReviewViewState();
}

class _BatchReviewViewState extends ConsumerState<BatchReviewView> {
  int? _editing;
  final _editController = TextEditingController();
  final _scroll = ScrollController();
  final _list = ListController();

  /// The paragraph opened from the reader, marked until another is.
  String? _highlight;
  bool _working = false;
  bool _showSource = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_reportAfterLayout);
    // Fires when the rows on screen change, after the list lays out.
    _list.addListener(_reportAfterLayout);
  }

  bool _reportScheduled = false;

  /// Reads the visible rows once the frame is laid out; on a scroll the
  /// list has not placed the new rows yet.
  void _reportAfterLayout() {
    if (_reportScheduled) return;
    _reportScheduled = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _reportScheduled = false;
        _reportPosition();
      })
      ..ensureVisualUpdate();
  }

  /// Tells the assistant which batch and paragraphs are on screen. Runs
  /// after layout, on scroll and when the marked or edited paragraph
  /// changes; the provider only changes when the position does.
  void _reportPosition() {
    if (!mounted) return;
    final batch = widget.batch;
    final paragraphs = batch.document.paragraphs;
    String? first;
    String? last;
    if (batch.hasText && _list.isAttached) {
      final range = _list.unobstructedVisibleRange ?? _list.visibleRange;
      if (range != null && paragraphs.isNotEmpty) {
        first = paragraphs[range.$1.clamp(0, paragraphs.length - 1)].alias;
        last = paragraphs[range.$2.clamp(0, paragraphs.length - 1)].alias;
      }
    }
    final editing = _editing == null
        ? null
        : paragraphs.where((p) => p.number == _editing).firstOrNull?.alias;
    final position = ReviewPosition(
      batchIndex: batch.batchIndex,
      label: batch.label,
      paragraphCount: batch.hasText ? paragraphs.length : 0,
      firstVisible: first,
      lastVisible: last,
      selected: editing ?? _highlight,
    );
    final notifier = ref.read(reviewPositionProvider(widget.bookId).notifier);
    if (notifier.state != position) notifier.state = position;
  }

  @override
  void didUpdateWidget(covariant BatchReviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.batch.batchIndex != widget.batch.batchIndex) _editing = null;
  }

  final _keys = FocusNode(debugLabel: 'review notes keys');

  /// Whether a text field has the keyboard, so letters are typing.
  bool get _typing =>
      FocusManager.instance.primaryFocus?.context?.widget is EditableText;

  @override
  void dispose() {
    _keys.dispose();
    _editController.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  /// Scrolls to [alias] (asked for by the reader or a note arrow) and
  /// marks it. The list knows where each row is, even rows it has not
  /// built yet, so this lands on the row itself.
  void _focus(String alias, int index) {
    if (!mounted) return;
    setState(() => _highlight = alias);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.isAttached || _highlight != alias) return;
      if (index < 0 || index >= _list.numberOfItems) return;
      _list.jumpToItem(
        index: index,
        scrollController: _scroll,
        alignment: _focusAlignment,
      );
    });
  }

  static const _focusAlignment = 0.1;

  /// Moves to the next (or previous) paragraph with notes, going on to the
  /// following (or earlier) batches once this one has no more.
  void _goToNote({required bool forward}) {
    final batches =
        ref.read(reviewBatchesProvider(widget.bookId)).valueOrNull ??
        [widget.batch];
    final stop = nextNote(
      batches,
      widget.batch.batchIndex,
      _highlight,
      forward: forward,
    );
    if (stop == null) {
      Snacks.of(context).info(
        forward ? 'No more notes after this one.' : 'No notes before this one.',
        duration: const Duration(seconds: 2),
      );
      return;
    }
    if (stop.batchIndex == widget.batch.batchIndex) {
      final index = widget.batch.document.paragraphs.indexWhere(
        (p) => p.alias == stop.alias,
      );
      _focus(stop.alias, index);
      return;
    }
    ref.read(selectedReviewBatchProvider(widget.bookId).notifier).state =
        stop.batchIndex;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = stop.alias;
  }

  ReviewRepository get _repo => ref.read(reviewRepositoryProvider);

  Future<List<GlossaryEntry>> _glossary() => loadGlossary(
    ref.read(databaseProvider),
    ref.read(currentProjectIdProvider),
  );

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        Snacks.of(context).error('$e');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _replace(int number, String line, {String? description}) =>
      _run(() async {
        final edit = await _repo.replaceParagraphs(
          bookId: widget.bookId,
          batchIndex: widget.batch.batchIndex,
          from: number,
          to: number,
          lines: [line],
          glossary: await _glossary(),
          expectedBefore: {
            number: widget.batch.document.paragraphs
                .where((p) => p.number == number)
                .firstOrNull
                ?.translation,
          },
          description: description,
        );
        final edits = ref.read(manualEditsProvider(widget.bookId).notifier);
        edits.state = [...edits.state, edit];
        setState(() => _editing = null);
      });

  /// Joins paragraph [number] with the next one (that one's Join with
  /// previous), then offers to translate
  /// the joined paragraph again, since its English is still two halves.
  Future<void> _join(int number) => _run(() async {
    final alias = await _repo.joinParagraphs(
      bookId: widget.bookId,
      batchIndex: widget.batch.batchIndex,
      number: number,
      glossary: await _glossary(),
    );
    // Earlier edits of this batch name paragraphs by their old numbers.
    final edits = ref.read(manualEditsProvider(widget.bookId).notifier);
    edits.state = [
      for (final e in edits.state)
        if (e.batchIndex != widget.batch.batchIndex) e,
    ];
    if (!mounted) return;
    setState(() {
      _editing = null;
      _highlight = alias;
    });
    Snacks.of(context).success(
      'Joined into $alias. Translate it again so the translation reads '
      'as one sentence.',
      duration: const Duration(seconds: 10),
      actionLabel: 'Translate again',
      onAction: () {
        if (!mounted) return;
        translatePassagesAgain(context, ref, widget.bookId, aliases: {alias});
      },
    );
  });

  Future<void> _undo(TranslationEdit edit) => _run(() async {
    await _repo.undo(widget.bookId, edit, await _glossary());
    final edits = ref.read(manualEditsProvider(widget.bookId).notifier);
    edits.state = [...edits.state]..remove(edit);
  });

  /// Asks the model to explain the words selected in [p]'s editor, or the
  /// whole paragraph when nothing is selected. Unsaved edits are what the
  /// model sees.
  void _explain(BatchParagraph p) {
    final value = _editController.value;
    final text = value.text.trim();
    final selection = value.selection;
    final selected = selection.isValid && !selection.isCollapsed
        ? selection.textInside(value.text).trim()
        : '';
    explainSelection(
      context,
      ref,
      bookId: widget.bookId,
      batchIndex: widget.batch.batchIndex,
      first: p.number,
      selection: selected.isEmpty ? text : selected,
      englishOverride: text.isNotEmpty && text != (p.translation ?? '').trim()
          ? text
          : null,
    );
  }

  /// Asks the model to explain [words] selected in [p]'s Japanese. An
  /// open editor's unsaved English is what the model sees.
  void _explainSource(BatchParagraph p, String words) {
    final text = _editing == p.number ? _editController.text.trim() : '';
    explainSelection(
      context,
      ref,
      bookId: widget.bookId,
      batchIndex: widget.batch.batchIndex,
      first: p.number,
      selection: words,
      inSource: true,
      englishOverride: text.isNotEmpty && text != (p.translation ?? '').trim()
          ? text
          : null,
    );
  }

  /// Adds a note to paragraph [p] (a flag, as when flagging while
  /// reading), or edits or removes the one it has.
  Future<void> _note(BatchParagraph p) async {
    final existing = readingFlags([
      widget.batch,
    ]).where((f) => f.alias == p.alias).firstOrNull;
    final result = await showDialog<ParagraphNoteResult>(
      context: context,
      builder: (_) =>
          ParagraphNoteDialog(alias: p.alias, initialNote: existing?.note),
    );
    if (result == null || !mounted) return;
    final repo = _repo;
    final ref0 = ParagraphRef(widget.batch.batchIndex, p.number);
    await _run(() async {
      if (result.remove) {
        await clearFlags(repo, widget.bookId, [ref0]);
      } else if (existing != null) {
        await editFlagNote(repo, widget.bookId, existing, result.note);
      } else {
        await flagPassages(repo, widget.bookId, [
          SelectedPassage(ref0, ''),
        ], note: result.note);
      }
    });
    if (!mounted) return;
    setState(() {
      _editing = null;
      _highlight = p.alias;
    });
  }

  void _askAssistant(String message, EditorMode mode) {
    final chat = ref.read(editorChatProvider(widget.bookId));
    if (chat == null) {
      Snacks.of(
        context,
      ).warning('Choose a model that supports tool calls in Settings first.');
      return;
    }
    showAssistant(context, ref);
    chat.setMode(mode);
    chat.send(message);
  }

  Future<void> _retranslate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Translate batch ${widget.batch.batchIndex} again?'),
        content: const Text(
          'This replaces the current translation of the whole batch, including any edits.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Translate again'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final ai = ref.read(aiServiceProvider);
    if (ai == null) return;
    await _run(() async {
      await _repo.retranslate(
        bookId: widget.bookId,
        batchIndex: widget.batch.batchIndex,
        aiService: ai,
        glossary: await _glossary(),
        settings: ref.read(translationContextSettingsProvider),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the assistant alive while this batch is open, so a request
    // sent from the actions menu finishes even when its panel is closed.
    ref.listen(editorChatProvider(widget.bookId), (_, _) {});
    _reportAfterLayout();
    final batch = widget.batch;
    final theme = Theme.of(context);
    final edits = ref
        .watch(manualEditsProvider(widget.bookId))
        .where((e) => e.batchIndex == batch.batchIndex)
        .toList();
    final byAlias = <String, List<TranslationIssue>>{};
    final general = <TranslationIssue>[];
    for (final issue in batch.issues) {
      if (issue.alias != null) {
        byAlias.putIfAbsent(issue.alias!, () => []).add(issue);
      } else {
        general.add(issue);
      }
    }
    final hasFlagged = batch.issues.any(
      (i) => i.alias != null && PassageFlagKind.all.contains(i.code),
    );
    // A batch the running translation has still to do can't be changed
    // until the run has translated it.
    final busy =
        ref.watch(activeRunProvider)?.locks(widget.bookId, batch.batchIndex) ??
        false;
    final paragraphs = batch.document.paragraphs;
    final noted = notedAliases(batch);
    final bookHasNotes =
        noted.isNotEmpty ||
        (ref
                .watch(reviewBatchesProvider(widget.bookId))
                .valueOrNull
                ?.any((b) => notedAliases(b).isNotEmpty) ??
            false);

    final added = ref.watch(addedParagraphsProvider(widget.bookId));
    final focus = ref.watch(reviewFocusProvider(widget.bookId));
    final focusIndex = focus == null
        ? -1
        : paragraphs.indexWhere((p) => p.alias == focus);
    if (focus != null && focusIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(reviewFocusProvider(widget.bookId).notifier).state = null;
        _focus(focus, focusIndex);
      });
    }

    final compact = widget.picker != null;
    final density = compact ? VisualDensity.compact : null;
    final noteNavigator = bookHasNotes
        ? _NoteNavigator(
            noted: noted,
            current: _highlight,
            compact: compact,
            onPrevious: () => _goToNote(forward: false),
            onNext: () => _goToNote(forward: true),
          )
        : null;
    final actions = <Widget>[
      if (_working)
        const Padding(
          padding: EdgeInsets.all(12),
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (edits.isNotEmpty)
        IconButton(
          tooltip: 'Undo: ${edits.last.description}',
          visualDensity: density,
          icon: const Icon(Icons.undo),
          onPressed: _working || busy ? null : () => _undo(edits.last),
        ),
      IconButton(
        visualDensity: density,
        tooltip: _showSource ? 'Hide original' : 'Show original',
        icon: Icon(_showSource ? Icons.translate : Icons.subject),
        onPressed: () => setState(() => _showSource = !_showSource),
      ),
      PopupMenuButton<String>(
        tooltip: 'Batch actions',
        enabled: !_working && !busy,
        onSelected: (value) async {
          switch (value) {
            case 'checks':
              await _run(() async {
                await _repo.recheck(
                  widget.bookId,
                  batch.batchIndex,
                  await _glossary(),
                );
              });
            case 'review':
              _askAssistant(
                'Review batch ${batch.batchIndex} against the original: '
                'look for mistranslations, omissions, wrong names or terms, '
                'and breaks in tone. Flag each real problem with a suggested '
                'fix. Do not edit.',
                EditorMode.discuss,
              );
            case 'passages':
              await translatePassagesAgain(
                context,
                ref,
                widget.bookId,
                onlyBatch: batch.batchIndex,
              );
            case 'book_passages':
              await translatePassagesAgain(context, ref, widget.bookId);
            case 'retranslate':
              await _retranslate();
          }
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'checks', child: Text('Run checks again')),
          if (batch.hasText)
            const PopupMenuItem(
              value: 'review',
              child: Text('Ask the assistant to review'),
            ),
          if (hasFlagged)
            const PopupMenuItem(
              value: 'passages',
              child: Text('Translate flagged passages again'),
            ),
          const PopupMenuItem(
            value: 'book_passages',
            child: Text('Translate flagged passages in the whole book'),
          ),
          const PopupMenuItem(
            value: 'retranslate',
            child: Text('Translate this batch again'),
          ),
        ],
      ),
    ];

    final header = compact
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
            child: Row(
              children: [
                Expanded(child: widget.picker!),
                ?noteNavigator,
                ...actions,
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(batch.label, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(batch: batch),
                          if (batch.hasText)
                            Text(
                              '${paragraphs.length} paragraphs',
                              style: theme.textTheme.bodySmall,
                            ),
                          ?noteNavigator,
                        ],
                      ),
                    ],
                  ),
                ),
                ...actions,
              ],
            ),
          );

    // J and K step to the next and previous note, as the arrows do, while
    // the keyboard is on the review rather than in a text field.
    return Listener(
      onPointerDown: (_) {
        if (!_typing) _keys.requestFocus();
      },
      child: Focus(
        focusNode: _keys,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent || _typing) return KeyEventResult.ignored;
          if (HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed ||
              HardwareKeyboard.instance.isAltPressed) {
            return KeyEventResult.ignored;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyJ) {
            _goToNote(forward: true);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.keyK) {
            _goToNote(forward: false);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (busy)
              Container(
                color: theme.colorScheme.secondaryContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.hourglass_top,
                      size: 18,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This batch is being translated right now. It can be '
                        'edited once the run has translated it.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (general.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final issue in general)
                      _IssueTile(
                        issue: issue,
                        onDismiss: () => _dismiss(issue),
                        onIgnore:
                            !_working &&
                                !busy &&
                                issue.origin == IssueOrigin.check &&
                                issue.severity != IssueSeverity.error
                            ? () => _ignore(issue)
                            : null,
                      ),
                  ],
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: !batch.hasText
                  ? _EmptyBatch(batch: batch, onTranslate: _retranslate)
                  : SuperListView.builder(
                      controller: _scroll,
                      listController: _list,
                      padding: const EdgeInsets.only(bottom: 48),
                      itemCount: paragraphs.length,
                      itemBuilder: (context, i) {
                        final p = paragraphs[i];
                        // A paragraph that goes on with the sentence before it
                        // joins that one; a chapter's first paragraph cannot.
                        final joinable =
                            i > 0 &&
                            paragraphs[i - 1].page == p.page &&
                            p.source.trim().isNotEmpty;
                        final row = _ParagraphRow(
                          highlighted: p.alias == _highlight,
                          added: added.any((a) => a.alias == p.alias),
                          paragraph: p,
                          showSource: _showSource,
                          issues: byAlias[p.alias] ?? const [],
                          editing: _editing == p.number,
                          controller: _editController,
                          enabled: !_working && !busy,
                          onEdit: () => setState(() {
                            _editing = p.number;
                            _editController.text = p.translation ?? '';
                          }),
                          onCancel: () => setState(() => _editing = null),
                          onSave: (text) => _replace(p.number, text),
                          onApplySuggestion: (issue) => _replace(
                            p.number,
                            issue.suggestion!,
                            description:
                                'Applied the suggestion for ${p.alias}',
                          ),
                          onDismiss: _dismiss,
                          onIgnore: _ignore,
                          onJoin: joinable ? () => _join(p.number - 1) : null,
                          onNote: () => _note(p),
                          onExplain: () => _explain(p),
                          onExplainSource: (words) => _explainSource(p, words),
                          onRetranslate: () => translatePassagesAgain(
                            context,
                            ref,
                            widget.bookId,
                            aliases: {p.alias},
                          ),
                          onToggleAdded: () => _toggleAdded(p),
                        );
                        if (_editing == p.number) return row;
                        return _AddSwipe(
                          key: ValueKey(('add-swipe', p.alias)),
                          added: added.any((a) => a.alias == p.alias),
                          onSwiped: () => _toggleAdded(p),
                          child: row,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Adds [p] to the assistant's next message, or takes it out again.
  void _toggleAdded(BatchParagraph p) {
    HapticFeedback.selectionClick();
    final notifier = ref.read(addedParagraphsProvider(widget.bookId).notifier);
    final paragraph = AddedParagraph(
      batchIndex: widget.batch.batchIndex,
      number: p.number,
      preview: previewOf(p.translation, p.source),
    );
    final wasAdded = notifier.state.contains(paragraph);
    notifier.state = toggleAdded(notifier.state, paragraph);
    final count = notifier.state.length;
    // The chip shows up beside the list; no need to say so.
    if (assistantInSidePane(context, ref)) return;
    Snacks.of(context).info(
      wasAdded
          ? 'Took ${p.alias} out of the assistant message.'
          : count == 1
          ? 'Added ${p.alias} to the assistant message.'
          : 'Added ${p.alias}. $count paragraphs go with the next message.',
      // Goes by itself, even with its Open button.
      duration: const Duration(seconds: 2),
      actionLabel: wasAdded ? null : 'Open',
      onAction: wasAdded ? null : () => showAssistant(context, ref),
    );
  }

  Future<void> _ignore(TranslationIssue issue) => _run(
    () => _repo.ignoreIssue(widget.bookId, widget.batch.batchIndex, issue),
  );

  Future<void> _dismiss(TranslationIssue issue) => _run(
    () => _repo.dismissIssues(
      widget.bookId,
      widget.batch.batchIndex,
      (i) =>
          i.code == issue.code &&
          i.alias == issue.alias &&
          i.message == issue.message,
    ),
  );
}

/// Previous / next arrows that step through the paragraphs with notes.
class _NoteNavigator extends StatelessWidget {
  const _NoteNavigator({
    required this.noted,
    required this.current,
    required this.onPrevious,
    required this.onNext,
    this.compact = false,
  });

  final List<String> noted;
  final String? current;

  /// Short label ("2/5") for the one-bar header of phones.
  final bool compact;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = current == null ? -1 : noted.indexOf(current!);
    final label = compact
        ? noted.isEmpty
              ? '0'
              : at >= 0
              ? '${at + 1}/${noted.length}'
              : '${noted.length}'
        : noted.isEmpty
        ? 'No notes here'
        : at >= 0
        ? 'Note ${at + 1} of ${noted.length}'
        : noted.length == 1
        ? '1 note'
        : '${noted.length} notes';
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Previous note',
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.keyboard_arrow_up),
            onPressed: onPrevious,
          ),
          Tooltip(
            message: noted.isEmpty
                ? 'No notes in this batch'
                : noted.length == 1
                ? '1 note in this batch'
                : '${noted.length} notes in this batch',
            child: Text(label, style: theme.textTheme.labelMedium),
          ),
          IconButton(
            tooltip: 'Next note',
            visualDensity: VisualDensity.compact,
            iconSize: 20,
            icon: const Icon(Icons.keyboard_arrow_down),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _EmptyBatch extends StatelessWidget {
  const _EmptyBatch({required this.batch, required this.onTranslate});
  final ReviewBatch batch;
  final VoidCallback onTranslate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.article_outlined,
              size: 40,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              batch.isLegacy
                  ? 'This batch was translated by an older version of the app, '
                        'so its paragraphs cannot be shown side by side. Translate '
                        'it again to review and edit it here.'
                  : 'This batch is not translated yet.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onTranslate,
              child: const Text('Translate this batch'),
            ),
          ],
        ),
      ),
    );
  }
}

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
    required this.onExplain,
    required this.onExplainSource,
    required this.onToggleAdded,
    this.onJoin,
  });

  /// Adds the paragraph to the assistant's next message, or takes it out.
  final VoidCallback onToggleAdded;

  /// Opened from the reader.
  final bool highlighted;

  /// Goes with the assistant's next message.
  final bool added;
  final BatchParagraph paragraph;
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
  final VoidCallback onExplain;

  /// Asks the model to explain the given words selected in the Japanese.
  final ValueChanged<String> onExplainSource;

  /// Joins the paragraph to the one before it; null for a chapter's
  /// first.
  final VoidCallback? onJoin;

  /// What a right click on the translation offers: the row's actions that
  /// otherwise sit behind a tap, a swipe or the editor's buttons.
  Future<void> _menu(BuildContext context, Offset at) async {
    final hasNote = issues.any((i) => i.code == readerFlagCode);
    final actions = <String, VoidCallback>{
      'Edit': onEdit,
      hasNote ? 'Edit note…' : 'Add note…': onNote,
      added ? 'Take out of the assistant message' : 'Add to the assistant '
          'message': onToggleAdded,
      if (paragraph.source.trim().isNotEmpty)
        'Explain the Japanese': () => onExplainSource(paragraph.source.trim()),
      'Translate again': onRetranslate,
      'Join with previous': ?onJoin,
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
      onExplain: onExplainSource,
    );
    final Widget target = editing
        ? _Editor(
            controller: controller,
            onSave: onSave,
            onCancel: onCancel,
            onJoin: onJoin,
            onNote: onNote,
            onExplain: onExplain,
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
                english ?? 'Missing',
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
        color: highlighted
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
            : null,
        border: Border(
          left: BorderSide(
            color: worst == null
                ? Colors.transparent
                : issueColor(context, worst),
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
    required this.onExplain,
  });

  final String text;
  final TextStyle? style;

  /// Explains the selected words.
  final ValueChanged<String> onExplain;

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
                label: 'Explain',
                onPressed: () {
                  state.hideToolbar();
                  widget.onExplain(selected);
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

class _Editor extends StatelessWidget {
  const _Editor({
    required this.controller,
    required this.onSave,
    required this.onCancel,
    required this.onNote,
    required this.onExplain,
    required this.hasNote,
    this.onJoin,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSave;
  final VoidCallback onCancel;

  /// Adds a note to the paragraph, or edits the one it has.
  final VoidCallback onNote;
  final bool hasNote;

  /// Explains the selected words, or the whole paragraph.
  final VoidCallback onExplain;

  /// Joins the paragraph to the one before it.
  final VoidCallback? onJoin;

  void _save() {
    final text = controller.text.replaceAll('\n', ' ').trim();
    if (text.isNotEmpty) onSave(text);
  }

  @override
  Widget build(BuildContext context) {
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
                      label: 'Explain',
                      onPressed: () {
                        state.hideToolbar();
                        onExplain();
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
              if (onJoin != null)
                TextButton.icon(
                  key: const ValueKey('review-join-previous'),
                  onPressed: onJoin,
                  icon: const Icon(Icons.merge, size: 18),
                  label: const Text('Join with previous'),
                ),
              TextButton.icon(
                key: const ValueKey('review-explain'),
                onPressed: onExplain,
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: const Text('Explain'),
              ),
              TextButton.icon(
                key: const ValueKey('review-note'),
                onPressed: onNote,
                icon: const Icon(Icons.flag_outlined, size: 18),
                label: Text(hasNote ? 'Edit note' : 'Add note'),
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
        child: TextField(
          key: const ValueKey('review-note-field'),
          controller: _note,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'What seems off? (optional)',
            hintText: 'Wrong name, unclear, sounds unnatural…',
            hintStyle: TextStyle(color: hint.withValues(alpha: 0.55)),
            border: const OutlineInputBorder(),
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
