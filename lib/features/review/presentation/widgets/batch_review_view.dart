import 'dart:math' as math;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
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
import '../../domain/paragraph_join.dart';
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

part 'batch_review_rows.dart';
part 'paragraph_note_dialog.dart';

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

  /// The paragraphs opened from the reader (all that were selected there),
  /// or the one last worked on, marked until others are.
  List<String> _marked = const [];

  /// The first of them, where the note arrows go on from.
  String? get _highlight => _marked.firstOrNull;

  /// The paragraph joined last and what it was joined from.
  (String, JoinedHalves)? _lastJoin;

  /// The batch's joined paragraphs, worked out once for each version of it.
  (int, int, Set<int>)? _joinedCache;

  Set<int> get _joined {
    final batch = widget.batch;
    final cached = _joinedCache;
    if (cached != null &&
        cached.$1 == batch.row.id &&
        cached.$2 == batch.revision) {
      return cached.$3;
    }
    final joined = joinedParagraphs(
      originalText: batch.row.originalText,
      document: batch.document,
    );
    _joinedCache = (batch.row.id, batch.revision, joined);
    return joined;
  }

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
      selected: editing ?? (_marked.isEmpty ? null : _marked.join(', ')),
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

  /// Marks [aliases] (asked for by the reader or a note arrow) and scrolls
  /// to the first, row [index]. The list knows where each row is, even rows it has not
  /// built yet, so this lands on the row itself.
  void _focus(List<String> aliases, int index) {
    if (!mounted) return;
    setState(() => _marked = aliases);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.isAttached || _marked != aliases) return;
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
        ref.read(reviewBatchesProvider(widget.bookId)).value ??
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
      _focus([stop.alias], index);
      return;
    }
    ref.read(selectedReviewBatchProvider(widget.bookId).notifier).state =
        stop.batchIndex;
    ref.read(reviewFocusProvider(widget.bookId).notifier).state = [
      stop.alias,
    ];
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
    final paragraphs = widget.batch.document.paragraphs;
    final halves = JoinedHalves.of(paragraphs[number - 1], paragraphs[number]);
    final alias = await _repo.joinParagraphs(
      bookId: widget.bookId,
      batchIndex: widget.batch.batchIndex,
      number: number,
      glossary: await _glossary(),
    );
    _forgetEdits();
    if (!mounted) return;
    setState(() {
      _editing = null;
      _marked = [alias];
      _lastJoin = (alias, halves);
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

  /// Earlier edits of this batch name paragraphs by their old numbers once
  /// some were joined or split, so they can't be undone any more.
  void _forgetEdits() {
    final edits = ref.read(manualEditsProvider(widget.bookId).notifier);
    edits.state = [
      for (final e in edits.state)
        if (e.batchIndex != widget.batch.batchIndex) e,
    ];
  }

  /// Splits joined paragraph [p] into the original's lines again. Right
  /// after a join it is put back as it was; later its translation is
  /// divided by a guess, which the message says.
  Future<void> _split(BatchParagraph p) => _run(() async {
    final last = _lastJoin;
    final halves = last != null && last.$1 == p.alias && last.$2.match(p)
        ? last.$2
        : null;
    final aliases = await _repo.splitParagraph(
      bookId: widget.bookId,
      batchIndex: widget.batch.batchIndex,
      number: p.number,
      glossary: await _glossary(),
      halves: halves,
    );
    _forgetEdits();
    if (!mounted) return;
    setState(() {
      _editing = null;
      _marked = aliases;
      _lastJoin = null;
    });
    final names = '${aliases.first} to ${aliases.last}';
    if (halves != null) {
      Snacks.of(context).success('Split into $names again.');
      return;
    }
    Snacks.of(context).success(
      'Split into $names. Check where the translation is divided, or '
      'translate them again.',
      duration: const Duration(seconds: 10),
      actionLabel: 'Translate again',
      onAction: () {
        if (!mounted) return;
        translatePassagesAgain(
          context,
          ref,
          widget.bookId,
          aliases: aliases.toSet(),
        );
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
      _marked = [p.alias];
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
                .value
                ?.any((b) => notedAliases(b).isNotEmpty) ??
            false);

    final added = ref.watch(addedParagraphsProvider(widget.bookId));
    final focus = ref.watch(reviewFocusProvider(widget.bookId));
    final focusIndex = focus.isEmpty
        ? -1
        : paragraphs.indexWhere((p) => p.alias == focus.first);
    if (focusIndex >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(reviewFocusProvider(widget.bookId).notifier).state =
            const [];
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
                          highlighted: _marked.contains(p.alias),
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
                          onSplit: _joined.contains(p.number)
                              ? () => _split(p)
                              : null,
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
